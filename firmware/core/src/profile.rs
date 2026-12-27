//! Device profiles: reading, checking, and turning into USB descriptors.
use crate::{MAX_REPORT, Reader, Status};
use serde_json::Value;

const MAX_IN: usize = 4;
const MAX_ENDPOINTS: usize = 6;

/// One function of the device: USB HID, or a serial port.
#[derive(Clone, Debug, PartialEq)]
pub struct Face {
    /// A serial port (USB CDC). The other fields are unused.
    pub serial: bool,
    pub boot: u8,
    pub out_endpoint: bool,
    pub poll_ms: u8,
    pub packet: u8,
    pub descriptor: Vec<u8>,
    pub neutral: Vec<Vec<u8>>,
    uses_ids: bool,
    /// Report length by ID (0 without IDs). Zero means there is no such report.
    input_len: Vec<u8>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Profile {
    pub vid: u16,
    pub pid: u16,
    pub release: u16,
    /// Manufacturer, product, serial.
    pub text: [String; 3],
    pub faces: Vec<Face>,
}

impl Face {
    fn serial() -> Self {
        Face { serial: true, boot: 0, out_endpoint: true, poll_ms: 0, packet: 64, descriptor: vec![], neutral: vec![], uses_ids: false, input_len: vec![] }
    }

    pub fn accepts(&self, report: &[u8]) -> bool {
        if self.serial {
            return (1..=MAX_REPORT).contains(&report.len());
        }
        let id = if self.uses_ids { report.first().copied().unwrap_or(0) } else { 0 };
        !report.is_empty() && self.input_len[id as usize] as usize == report.len()
    }

    /// Reads report lengths from the descriptor. None if it is malformed.
    fn parse_layout(&mut self) -> Option<()> {
        #[derive(Clone, Copy, Default)]
        struct Globals {
            size: u32,
            count: u32,
            id: usize,
        }
        let mut bits = vec![[None::<u64>; 2]; 256]; // input, output
        let (mut g, mut stack, mut depth, mut any) = (Globals::default(), Vec::new(), 0u32, false);
        self.uses_ids = false;
        let mut r = Reader(&self.descriptor);
        while let Some(prefix) = r.u8() {
            if prefix == 0xFE {
                return None; // long items
            }
            let v = match prefix & 3 {
                0 => 0,
                1 => r.u8()? as u32,
                2 => r.u16()? as u32,
                _ => r.u32()?,
            };
            match prefix & 0xFC {
                0x74 => g.size = v,
                0x94 => g.count = v,
                0x84 => {
                    if !(1..=255).contains(&v) || (!self.uses_ids && any) {
                        return None;
                    }
                    g.id = v as usize;
                    self.uses_ids = true;
                }
                0xA4 if stack.len() < 16 => stack.push(g),
                0xA4 => return None,
                0xB4 => g = stack.pop()?,
                kind @ (0x80 | 0x90) => {
                    let total = bits[g.id][(kind == 0x90) as usize].get_or_insert(0);
                    *total += g.size as u64 * g.count as u64;
                    if *total > 8 * MAX_REPORT as u64 {
                        return None;
                    }
                    any = true;
                }
                0xA0 => depth += 1,
                0xC0 => depth = depth.checked_sub(1)?,
                _ => {}
            }
        }
        self.input_len = vec![0; 256];
        for (id, pair) in bits.iter().enumerate() {
            for (out, n) in pair.iter().enumerate().filter_map(|(o, n)| Some((o, (*n)?))) {
                let len = n as usize / 8 + self.uses_ids as usize;
                if n % 8 != 0 || len > MAX_REPORT {
                    return None;
                }
                if out == 0 {
                    if len == 0 || len > self.packet as usize {
                        return None;
                    }
                    self.input_len[id] = len as u8;
                }
            }
        }
        (depth == 0 && self.input_len.iter().any(|&n| n > 0)).then_some(())
    }

    /// Applies every rule in PROTOCOL.md.
    fn checked(mut self) -> Option<Self> {
        if self.boot > 2 || self.poll_ms == 0 || self.descriptor.len() > 1024 || ![8, 16, 32, 64].contains(&self.packet) {
            return None;
        }
        self.parse_layout()?;
        let id = |r: &Vec<u8>| if self.uses_ids { r[0] as usize } else { 0 };
        if !self.neutral.iter().all(|r| self.accepts(r)) {
            return None;
        }
        let all_covered = (0..256).all(|i| self.input_len[i] == 0 || self.neutral.iter().any(|r| id(r) == i));
        all_covered.then_some(self)
    }

    fn decode(body: &[u8]) -> Option<Self> {
        let mut r = Reader(body);
        let (boot, flags, poll_ms, packet) = (r.u8()?, r.u8()?, r.u8()?, r.u8()?);
        let n = r.u16()?;
        let descriptor = r.bytes(n as usize)?.to_vec();
        let neutral = (0..r.u8()?).map(|_| r.short().map(<[u8]>::to_vec)).collect::<Option<_>>()?;
        if !r.0.is_empty() {
            return None;
        }
        Face { serial: false, boot, out_endpoint: flags & 1 != 0, poll_ms, packet, descriptor, neutral, uses_ids: false, input_len: vec![] }
            .checked()
    }
}

impl Profile {
    fn checked(self) -> Result<Self, Status> {
        if self.faces.is_empty() || self.text.iter().any(|t| t.len() > 63) {
            return Err(Status::BadProfile);
        }
        if self.is_serial() && self.faces.len() > 1 {
            return Err(Status::BadProfile);
        }
        let outs = self.faces.iter().filter(|f| f.out_endpoint).count();
        if self.faces.len() > MAX_IN || self.faces.len() + outs > MAX_ENDPOINTS {
            return Err(Status::TooManyEndpoints);
        }
        Ok(self)
    }

    pub fn is_serial(&self) -> bool {
        self.faces.iter().any(|f| f.serial)
    }

    /// Reads the binary form the app sends.
    pub fn decode(data: &[u8]) -> Result<Self, Status> {
        let read = || {
            let mut r = Reader(data);
            if r.u8()? != 1 {
                return None;
            }
            let (vid, pid, release) = (r.u16()?, r.u16()?, r.u16()?);
            let mut text = || String::from_utf8(r.short()?.to_vec()).ok();
            let text = [text()?, text()?, text()?];
            let mut faces = Vec::new();
            for _ in 0..r.u8()? {
                let kind = r.u8()?;
                let n = r.u16()?;
                let body = r.bytes(n as usize)?;
                faces.push(match kind {
                    1 => Face::decode(body)?,
                    2 if body.is_empty() => Face::serial(),
                    _ => return None,
                });
            }
            r.0.is_empty().then_some(Profile { vid, pid, release, text, faces })
        };
        read().ok_or(Status::BadProfile)?.checked()
    }

    /// Reads the JSON form in `profiles/`.
    pub fn from_json(j: &Value) -> Result<Self, Status> {
        let read = || {
            let usb = &j["usb"];
            let word = |key: &str, default: Option<&str>| {
                let digits = usb[key].as_str().or(default)?.strip_prefix("0x")?;
                (digits.len() == 4).then(|| u16::from_str_radix(digits, 16).ok())?
            };
            let text = |key: &str| usb[key].as_str().map(String::from);
            let faces = j["interfaces"].as_array()?.iter().map(|i| {
                if i["type"] == "serial" {
                    return Some(Face::serial());
                }
                let small = |key: &str, default: u64| i.get(key).map_or(Some(default), Value::as_u64)?.try_into().ok();
                Face {
                    serial: false,
                    boot: ["none", "keyboard", "mouse"].iter().position(|b| *b == i["bootProtocol"].as_str().unwrap_or("none"))? as u8,
                    out_endpoint: i["outEndpoint"].as_bool().unwrap_or(false),
                    poll_ms: small("pollIntervalMs", 8)?,
                    packet: small("maxPacketSize", 64)?,
                    descriptor: from_hex(i["reportDescriptor"].as_str()?)?,
                    neutral: i["neutralReports"].as_array()?.iter().map(|n| from_hex(n.as_str()?)).collect::<Option<_>>()?,
                    uses_ids: false,
                    input_len: vec![],
                }
                .checked()
                .filter(|_| i["type"] == "hid")
            });
            Some(Profile {
                vid: word("vid", None)?,
                pid: word("pid", None)?,
                release: word("release", Some("0x0100"))?,
                text: [text("manufacturer")?, text("product")?, text("serial").unwrap_or_default()],
                faces: faces.collect::<Option<_>>()?,
            })
            .filter(|_| j["schema"] == 1)
        };
        read().ok_or(Status::BadProfile)?.checked()
    }

    pub fn accepts(&self, face: u8, report: &[u8]) -> bool {
        self.faces.get(face as usize).is_some_and(|f| f.accepts(report))
    }

    pub fn device_descriptor(&self) -> Vec<u8> {
        let [v, p, r] = [self.vid, self.pid, self.release].map(u16::to_le_bytes);
        let serial = if self.text[2].is_empty() { 0 } else { 3 };
        // Class 2 lets every system use its own serial driver.
        let class = if self.is_serial() { 2 } else { 0 };
        vec![18, 1, 0, 2, class, 0, 0, 64, v[0], v[1], p[0], p[1], r[0], r[1], 1, 2, serial, 1]
    }

    pub fn config_descriptor(&self) -> Vec<u8> {
        // Bus powered, 500 mA: the radio needs short peaks far above the 100 mA default.
        let count = if self.is_serial() { 2 } else { self.faces.len() as u8 };
        let mut d = vec![9, 2, 0, 0, count, 1, 0, 0x80, 250];
        for (i, f) in (0u8..).zip(&self.faces) {
            if f.serial {
                d.extend([9, 4, 0, 0, 1, 2, 2, 0, 0]); // control interface, abstract control model
                d.extend([5, 0x24, 0, 0x20, 1]); // CDC 1.20
                d.extend([5, 0x24, 1, 0, 1]); // no call management; data on interface 1
                d.extend([4, 0x24, 2, 2]); // line coding and line state
                d.extend([5, 0x24, 6, 0, 1]); // union of interfaces 0 and 1
                d.extend([7, 5, 0x81, 3, 8, 0, 16]); // interrupt IN
                d.extend([9, 4, 1, 0, 2, 10, 0, 0, 0]); // data interface
                d.extend([7, 5, 0x02, 2, 64, 0, 0]); // bulk OUT
                d.extend([7, 5, 0x82, 2, 64, 0, 0]); // bulk IN
                continue;
            }
            let n = (f.descriptor.len() as u16).to_le_bytes();
            d.extend([9, 4, i, 0, 1 + f.out_endpoint as u8, 3, (f.boot != 0) as u8, f.boot, 0]); // interface
            d.extend([9, 0x21, 0x11, 0x01, 0, 1, 0x22, n[0], n[1]]); // HID 1.11
            d.extend([7, 5, 0x81 + i, 3, f.packet, 0, f.poll_ms]); // interrupt IN
            if f.out_endpoint {
                d.extend([7, 5, 0x01 + i, 3, 64, 0, f.poll_ms]); // interrupt OUT
            }
        }
        let n = (d.len() as u16).to_le_bytes();
        d[2..4].copy_from_slice(&n);
        d
    }
}

pub fn from_hex(text: &str) -> Option<Vec<u8>> {
    let digits: Option<Vec<u8>> = text.chars().filter(|c| !c.is_whitespace()).map(|c| Some(c.to_digit(16)? as u8)).collect();
    let digits = digits.filter(|d| d.len() % 2 == 0)?;
    Some(digits.chunks(2).map(|d| d[0] << 4 | d[1]).collect())
}

pub fn to_hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}
