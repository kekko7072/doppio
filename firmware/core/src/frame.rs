//! Frames, and the fragments that carry them over Bluetooth.

pub const MAX_PAYLOAD: usize = 32768;

/// Message types.
pub mod msg {
    pub const HELLO: u8 = 0x01;
    pub const PROFILE_SET: u8 = 0x02;
    pub const INPUT: u8 = 0x03;
    pub const RELEASE_ALL: u8 = 0x04;
    pub const MACRO_SET: u8 = 0x05;
    pub const MACRO_PLAY: u8 = 0x06;
    pub const MACRO_STOP: u8 = 0x07;
    pub const STATUS_GET: u8 = 0x08;
    pub const AGENT_SET: u8 = 0x09;
    pub const AGENT_GET: u8 = 0x0A;
    pub const RESPONSE: u8 = 0x80;
    pub const STATUS: u8 = 0x90;
    pub const REPORT_SENT: u8 = 0x91;
    pub const HOST_REPORT: u8 = 0x92;
    pub const ERROR: u8 = 0x93;
}

pub fn encode(kind: u8, seq: u8, payload: &[u8]) -> Vec<u8> {
    let n = (payload.len() as u16).to_le_bytes();
    [&[kind, seq, n[0], n[1]], payload].concat()
}

/// Returns type, sequence number and payload.
pub fn decode(frame: &[u8]) -> Option<(u8, u8, &[u8])> {
    let (head, payload) = frame.split_at_checked(4)?;
    let n = u16::from_le_bytes([head[2], head[3]]) as usize;
    (n == payload.len() && n <= MAX_PAYLOAD).then_some((head[0], head[1], payload))
}

/// Splits a frame into fragments of at most `size` bytes, header included.
pub fn fragments(frame: &[u8], size: usize) -> impl Iterator<Item = Vec<u8>> + '_ {
    let last = frame.len().div_ceil(size - 1) - 1;
    frame.chunks(size - 1).enumerate().map(move |(i, body)| {
        let head = if i == 0 { 0x80 } else { 0 } | if i == last { 0x40 } else { 0 } | (i & 0x3F) as u8;
        [&[head], body].concat()
    })
}

/// Rebuilds frames. Damaged ones are dropped, never half-delivered.
#[derive(Default)]
pub struct Reassembler {
    buf: Vec<u8>,
    next: u8,
    open: bool,
}

impl Reassembler {
    pub fn add(&mut self, part: &[u8]) -> Option<Vec<u8>> {
        let (&head, body) = part.split_first()?;
        if head & 0x80 != 0 {
            (self.next, self.open) = (0, true);
            self.buf.clear();
        }
        if !self.open || head & 0x3F != self.next || self.buf.len() + body.len() > MAX_PAYLOAD + 4 {
            *self = Self::default();
            return None;
        }
        self.buf.extend_from_slice(body);
        self.next = (self.next + 1) & 0x3F;
        if head & 0x40 == 0 {
            return None;
        }
        Some(std::mem::take(self).buf)
    }
}
