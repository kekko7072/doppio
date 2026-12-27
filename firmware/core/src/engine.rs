//! The dongle's state: active profile, reports on their way to the host, and macros.
use crate::frame::{self, msg};
use crate::profile::Profile;
use crate::{MAX_REPORT, PROTOCOL, Reader, Status, Usb};
use std::collections::{HashMap, VecDeque};
use std::sync::Arc;

/// Macro slots the app can use.
pub const SLOTS: u8 = 4;
/// One more slot, kept for the MCP server on the dongle.
pub const AGENT_SLOT: u8 = SLOTS;
const QUEUE: usize = 32;

/// What the engine needs from the hardware.
pub trait Port {
    fn now_us(&self) -> i64;
    fn hid_ready(&mut self, face: u8) -> bool;
    fn hid_send(&mut self, face: u8, report: &[u8]) -> bool;
    /// Sends one frame to the connected app. Must not block.
    fn emit(&mut self, frame: Vec<u8>);
    /// Starts or stops the MCP server on the dongle.
    fn agent_set(&mut self, _payload: &[u8]) -> Status {
        Status::Unsupported
    }
    fn agent_get(&mut self) -> Option<Vec<u8>> {
        None
    }
}

struct Playing {
    slot: u8,
    steps: Arc<[Step]>,
    at: usize,
    round: u16,
    repeat: u16,
    due: i64,
    /// Every step is queued; waiting for the host to take them.
    finished: bool,
}

struct Step {
    delay_us: u32,
    face: u8,
    report: Vec<u8>,
}

pub struct Engine<P: Port> {
    pub port: P,
    active: Option<Arc<Profile>>,
    usb: Usb,
    /// A new profile that USB has not been restarted with yet, and the latest time to do it.
    pending: Option<i64>,
    restarting: bool,
    queue: [VecDeque<Vec<u8>>; 4],
    macros: HashMap<u8, Arc<[Step]>>,
    playing: Option<Playing>,
    was_stopped: bool,
    host_reports: [Vec<u8>; 4],
}

impl<P: Port> Engine<P> {
    pub fn new(port: P) -> Self {
        Self {
            port,
            active: None,
            usb: Usb::Detached,
            pending: None,
            restarting: false,
            queue: Default::default(),
            macros: HashMap::new(),
            playing: None,
            was_stopped: false,
            host_reports: Default::default(),
        }
    }

    pub fn active(&self) -> Option<&Arc<Profile>> {
        self.active.as_ref()
    }
    pub fn usb(&self) -> Usb {
        if self.pending.is_some() || self.restarting { Usb::Detached } else { self.usb }
    }
    pub fn playing(&self) -> bool {
        self.playing.is_some()
    }
    /// The last macro was cut short.
    pub fn was_stopped(&self) -> bool {
        self.was_stopped
    }
    pub fn host_reports(&self) -> &[Vec<u8>; 4] {
        &self.host_reports
    }

    /// Call about every millisecond.
    pub fn poll(&mut self) {
        self.run_macro();
        if self.usb == Usb::Configured {
            for face in 0..4u8 {
                let Some(report) = self.queue[face as usize].front() else { continue };
                if self.port.hid_ready(face) && self.port.hid_send(face, report) {
                    let report = self.queue[face as usize].pop_front().unwrap();
                    self.emit_report(msg::REPORT_SENT, face, &report);
                }
            }
        }
        if self.playing.as_ref().is_some_and(|p| p.finished) && self.queues_empty() {
            self.stop_macro();
        }
    }

    // ---- Changing profile ----

    pub fn set_profile(&mut self, p: Profile) {
        self.stop_macro();
        self.release();
        self.macros.clear();
        self.host_reports = Default::default();
        self.active = Some(Arc::new(p));
        self.pending = Some(self.port.now_us() + 100_000); // time for the host to read the neutral reports
        self.emit_status(); // before the response, so the app never mistakes the old device for the new one
    }

    /// When this returns a profile, restart USB with it and then call `usb_restarted`.
    pub fn take_restart(&mut self) -> Option<Arc<Profile>> {
        let deadline = self.pending?;
        if self.usb == Usb::Configured && !self.queues_empty() && self.port.now_us() < deadline {
            return None;
        }
        self.pending = None;
        self.restarting = true;
        self.active.clone()
    }

    pub fn usb_restarted(&mut self) {
        self.restarting = false;
        self.usb = Usb::Detached;
        self.queue = Default::default();
    }

    // ---- Events ----

    pub fn on_usb(&mut self, state: Usb) {
        if state == self.usb || self.restarting {
            return;
        }
        self.usb = state;
        if state != Usb::Configured {
            self.stop_macro();
            self.queue = Default::default();
        }
        self.emit_status();
    }

    pub fn on_host_report(&mut self, face: u8, report: &[u8]) {
        if (face as usize) < 4 && report.len() <= MAX_REPORT && self.pending.is_none() && !self.restarting {
            self.host_reports[face as usize] = report.to_vec();
            self.emit_report(msg::HOST_REPORT, face, report);
        }
    }

    /// The app is gone: nothing may stay pressed.
    pub fn on_disconnect(&mut self) {
        self.release_all();
    }

    pub fn on_frame(&mut self, data: &[u8]) {
        let Some((kind, seq, p)) = frame::decode(data) else {
            return self.emit(msg::ERROR, 0, &[Status::BadFrame as u8]);
        };
        let mut out = Vec::new();
        let status = match kind {
            msg::HELLO => {
                let mut version = env!("CARGO_PKG_VERSION").split('.').map(|n| n.parse().unwrap_or(0));
                out.push(PROTOCOL);
                out.extend((0..3).map(|_| version.next().unwrap_or(0)));
                out.push(SLOTS);
                Status::Ok
            }
            msg::PROFILE_SET => match Profile::decode(p) {
                Ok(p) => {
                    self.set_profile(p);
                    Status::Ok
                }
                Err(e) => e,
            },
            msg::INPUT => {
                let status = p.split_first().map_or(Status::BadReport, |(face, report)| self.input(*face, report));
                if status != Status::Ok {
                    self.emit(msg::ERROR, 0, &[status as u8]);
                }
                return; // no response, to keep live input fast
            }
            msg::RELEASE_ALL => {
                self.release();
                Status::Ok
            }
            msg::MACRO_SET if p.first().is_some_and(|slot| *slot >= SLOTS) => Status::BadMacro,
            msg::MACRO_SET => self.macro_set(p),
            msg::MACRO_PLAY => match *p {
                [slot, a, b] if slot < SLOTS => self.macro_play(slot, u16::from_le_bytes([a, b])),
                [_, _, _] => Status::BadMacro,
                _ => Status::BadFrame,
            },
            msg::MACRO_STOP => {
                self.stop_macro();
                Status::Ok
            }
            msg::STATUS_GET => {
                out.extend(self.status_bytes());
                Status::Ok
            }
            msg::AGENT_SET => self.port.agent_set(p),
            msg::AGENT_GET => match self.port.agent_get() {
                Some(state) => {
                    out = state;
                    Status::Ok
                }
                None => Status::Unsupported,
            },
            _ => Status::Unsupported,
        };
        out.insert(0, status as u8);
        self.emit(msg::RESPONSE, seq, &out);
    }

    // ---- Reports ----

    fn input(&mut self, face: u8, report: &[u8]) -> Status {
        let Some(p) = &self.active else { return Status::NoProfile };
        if !p.accepts(face, report) {
            Status::BadReport
        } else if self.usb() != Usb::Configured {
            Status::UsbNotReady
        } else if !self.enqueue(face, report) {
            Status::Busy
        } else {
            Status::Ok
        }
    }

    fn enqueue(&mut self, face: u8, report: &[u8]) -> bool {
        let q = &mut self.queue[face as usize];
        let room = q.len() < QUEUE;
        if room {
            q.push_back(report.to_vec());
        }
        room
    }

    fn queues_empty(&self) -> bool {
        self.queue.iter().all(VecDeque::is_empty)
    }

    /// Lets go of everything. Reports still waiting are dropped: this must not wait behind them.
    fn release(&mut self) {
        self.queue = Default::default();
        if self.usb() != Usb::Configured {
            return;
        }
        for (q, face) in self.queue.iter_mut().zip(self.active.iter().flat_map(|p| &p.faces)) {
            q.extend(face.neutral.iter().cloned());
        }
    }

    pub fn release_all(&mut self) {
        self.stop_macro();
        self.release();
    }

    // ---- Macros ----

    /// `payload` is that of MACRO_SET: slot, step count, steps.
    pub fn macro_set(&mut self, payload: &[u8]) -> Status {
        let Some(profile) = &self.active else { return Status::NoProfile };
        let read = || {
            let mut r = Reader(payload);
            let (slot, count) = (r.u8()?, r.u16()?);
            let mut steps = Vec::new();
            for _ in 0..count {
                let step = Step { delay_us: r.u32()?, face: r.u8()?, report: r.short()?.to_vec() };
                steps.push(profile.accepts(step.face, &step.report).then_some(step)?);
            }
            (r.0.is_empty() && !steps.is_empty() && slot <= AGENT_SLOT).then_some((slot, steps))
        };
        let Some((slot, steps)) = read() else { return Status::BadMacro };
        if self.playing.as_ref().is_some_and(|p| p.slot == slot) {
            return Status::Busy;
        }
        self.macros.insert(slot, steps.into());
        Status::Ok
    }

    /// `repeat` 0 plays until stopped.
    pub fn macro_play(&mut self, slot: u8, repeat: u16) -> Status {
        let Some(steps) = self.macros.get(&slot).cloned() else { return Status::BadMacro };
        if self.usb() != Usb::Configured {
            return Status::UsbNotReady;
        }
        if self.playing.is_some() {
            return Status::Busy;
        }
        let due = self.port.now_us() + steps[0].delay_us as i64;
        self.was_stopped = false;
        self.playing = Some(Playing { slot, steps, at: 0, round: 1, repeat, due, finished: false });
        self.emit_status();
        Status::Ok
    }

    pub fn stop_macro(&mut self) {
        let Some(p) = self.playing.take() else { return };
        self.was_stopped = !p.finished || !self.queues_empty();
        self.release();
        self.emit_status();
    }

    fn run_macro(&mut self) {
        let Some(mut p) = self.playing.take() else { return };
        while !p.finished && self.port.now_us() >= p.due {
            let step = &p.steps[p.at];
            if !self.enqueue(step.face, &step.report) {
                break; // the host is slower than the macro
            }
            p.at += 1;
            if p.at == p.steps.len() {
                if p.repeat != 0 && p.round >= p.repeat {
                    p.finished = true;
                    break;
                }
                p.round = p.round.wrapping_add(1);
                p.at = 0;
                p.due += 1000; // so a macro without delays still leaves room for other work
            }
            p.due += p.steps[p.at].delay_us as i64; // absolute times: small delays never add up
        }
        self.playing = Some(p);
    }

    // ---- Messages to the app ----

    fn emit(&mut self, kind: u8, seq: u8, payload: &[u8]) {
        self.port.emit(frame::encode(kind, seq, payload));
    }

    fn status_bytes(&self) -> [u8; 3] {
        [self.usb() as u8, self.active.is_some() as u8, self.playing.as_ref().map_or(0xFF, |p| p.slot)]
    }

    fn emit_status(&mut self) {
        let s = self.status_bytes();
        self.emit(msg::STATUS, 0, &s);
    }

    fn emit_report(&mut self, kind: u8, face: u8, report: &[u8]) {
        let time = (self.port.now_us() as u32).to_le_bytes();
        self.emit(kind, 0, &[&time, &[face][..], report].concat());
    }
}
