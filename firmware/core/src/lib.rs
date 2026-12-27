//! Doppio's logic, with no hardware code, so all of it is tested on a PC.
//! The behaviour is specified in `protocol/PROTOCOL.md`.
pub mod agent;
pub mod button;
pub mod engine;
pub mod frame;
pub mod http;
pub mod mcp;
pub mod profile;
pub mod sim;

pub const PROTOCOL: u8 = 1;
/// Longest HID report, report ID included.
pub const MAX_REPORT: usize = 64;

/// Status codes on the wire. The number is the code.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Status {
    Ok,
    BadFrame,
    Unsupported,
    BadProfile,
    TooManyEndpoints,
    NoProfile,
    BadReport,
    BadMacro,
    Busy,
    UsbNotReady,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Usb {
    Detached,
    Attached,
    Configured,
    Suspended,
}

/// Reads little-endian values, and fails instead of running past the end.
pub(crate) struct Reader<'a>(pub &'a [u8]);

impl<'a> Reader<'a> {
    pub fn bytes(&mut self, n: usize) -> Option<&'a [u8]> {
        let (head, rest) = self.0.split_at_checked(n)?;
        self.0 = rest;
        Some(head)
    }
    pub fn u8(&mut self) -> Option<u8> {
        self.bytes(1).map(|b| b[0])
    }
    pub fn u16(&mut self) -> Option<u16> {
        self.bytes(2).map(|b| u16::from_le_bytes([b[0], b[1]]))
    }
    pub fn u32(&mut self) -> Option<u32> {
        self.bytes(4).map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]]))
    }
    /// A length byte, then that many bytes.
    pub fn short(&mut self) -> Option<&'a [u8]> {
        let n = self.u8()?;
        self.bytes(n as usize)
    }
}
