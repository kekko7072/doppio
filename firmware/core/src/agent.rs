//! Settings and state of the MCP server on the dongle, as the app sends and reads them.
use crate::Reader;

/// TCP port of the MCP server.
pub const PORT: u16 = 80;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Command {
    Off,
    /// Wi-Fi name and password; none means "the ones already stored".
    On(Option<(String, String)>),
}

impl Command {
    /// Payload of AGENT_SET.
    pub fn decode(payload: &[u8]) -> Option<Self> {
        match payload {
            [0] => Some(Self::Off),
            [1] => Some(Self::On(None)),
            [1, rest @ ..] => {
                let mut r = Reader(rest);
                let mut text = |min: usize, max: usize| {
                    let s = std::str::from_utf8(r.short()?).ok()?;
                    ((min..=max).contains(&s.len()) && !s.contains('\0')).then(|| s.to_string())
                };
                let (name, password) = (text(1, 32)?, text(0, 63)?);
                // WPA needs 8 characters; an empty password means an open network.
                let ok = r.0.is_empty() && (password.is_empty() || password.len() >= 8);
                ok.then_some(Self::On(Some((name, password))))
            }
            _ => None,
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
pub enum Phase {
    #[default]
    Off,
    Connecting,
    Ready,
    Failed,
}

#[derive(Clone, Debug, Default)]
pub struct State {
    pub phase: Phase,
    pub ip: [u8; 4],
    pub key: String,
}

impl State {
    /// Response data of AGENT_GET.
    pub fn encode(&self) -> Vec<u8> {
        let port = PORT.to_le_bytes();
        [&[self.phase as u8][..], &self.ip, &port, &[self.key.len() as u8], self.key.as_bytes()].concat()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn settings_are_checked() {
        let on = |n: &str, p: &str| [&[1, n.len() as u8], n.as_bytes(), &[p.len() as u8], p.as_bytes()].concat();
        assert_eq!(Command::decode(&[0]), Some(Command::Off));
        assert_eq!(Command::decode(&[1]), Some(Command::On(None)));
        let home = Command::On(Some(("home".into(), "password".into())));
        assert_eq!(Command::decode(&on("home", "password")), Some(home));
        assert!(Command::decode(&on("open", "")).is_some());
        for bad in [vec![], vec![2], vec![0, 0], vec![1, 9, 65], on("", ""), on("x", "short"), on(&"x".repeat(33), "")] {
            assert_eq!(Command::decode(&bad), None, "{bad:?}");
        }
        let mut extra = on("home", "password");
        extra.push(0);
        assert_eq!(Command::decode(&extra), None);
    }

    #[test]
    fn state_layout() {
        let s = State { phase: Phase::Ready, ip: [192, 168, 1, 20], key: "ab".into() };
        assert_eq!(s.encode(), [2, 192, 168, 1, 20, 80, 0, 2, b'a', b'b']);
    }
}
