//! A pretend USB host, for tests and for trying the MCP server without a board.
use crate::engine::{Engine, Port};
use crate::mcp::Host;
use crate::{Usb, frame};
use std::sync::Mutex;

#[derive(Default)]
pub struct SimPort {
    pub now: i64,
    /// The host refuses reports while this is set.
    pub stuck: bool,
    /// Time, interface and bytes of every report the host received.
    pub sent: Vec<(i64, u8, Vec<u8>)>,
    /// Type and payload of every message to the app.
    pub messages: Vec<(u8, Vec<u8>)>,
    next_read: i64,
}

impl Port for SimPort {
    fn now_us(&self) -> i64 {
        self.now
    }
    fn hid_ready(&mut self, _face: u8) -> bool {
        !self.stuck && self.now >= self.next_read
    }
    fn hid_send(&mut self, face: u8, report: &[u8]) -> bool {
        self.sent.push((self.now, face, report.to_vec()));
        self.next_read = self.now + 1000;
        true
    }
    fn emit(&mut self, f: Vec<u8>) {
        let (kind, _, payload) = frame::decode(&f).unwrap();
        self.messages.push((kind, payload.to_vec()));
    }
}

pub struct Sim {
    pub engine: Engine<SimPort>,
    attach_at: Option<i64>,
}

impl Default for Sim {
    fn default() -> Self {
        Self { engine: Engine::new(SimPort::default()), attach_at: None }
    }
}

impl Sim {
    /// Runs the dongle's main loop, with a host that needs 50 ms to set up a new device.
    pub fn run_ms(&mut self, ms: u32) {
        for _ in 0..ms {
            self.engine.port.now += 1000;
            self.engine.poll();
            if self.engine.take_restart().is_some() {
                self.engine.usb_restarted();
                self.attach_at = Some(self.engine.port.now + 50_000);
            }
            if self.attach_at.is_some_and(|t| self.engine.port.now >= t) {
                self.attach_at = None;
                self.engine.on_usb(Usb::Configured);
            }
        }
    }
}

/// The simulated clock only moves while somebody waits.
#[derive(Default)]
pub struct SimHost(pub Mutex<Sim>);

impl Host<SimPort> for SimHost {
    fn with<R>(&self, f: impl FnOnce(&mut Engine<SimPort>) -> R) -> R {
        f(&mut self.0.lock().unwrap().engine)
    }
    fn sleep_ms(&self, ms: u32) {
        self.0.lock().unwrap().run_ms(ms);
    }
}
