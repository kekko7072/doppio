//! The MCP server: one JSON-RPC message in, at most one out.
//! The app and `mcp/` offer tools with the same names and arguments.
use crate::engine::{AGENT_SLOT, Engine, Port};
use crate::profile::{Profile, from_hex, to_hex};
use crate::{Status, Usb};
use serde_json::{Value, json};
use std::marker::PhantomData;
use std::sync::Mutex;

/// Gives the server access to the engine, which other threads use too.
pub trait Host<P: Port> {
    fn with<R>(&self, f: impl FnOnce(&mut Engine<P>) -> R) -> R;
    /// Waits while USB or a macro makes progress on another thread.
    fn sleep_ms(&self, ms: u32);
}

struct Named {
    id: String,
    name: String,
    profile: Profile,
}

pub struct Mcp<P: Port, H: Host<P>> {
    host: H,
    profiles: Mutex<Vec<Named>>,
    port: PhantomData<fn(P)>,
}

const BUILT_IN: [&str; 3] = [
    include_str!("../../../profiles/keyboard.json"),
    include_str!("../../../profiles/mouse.json"),
    include_str!("../../../profiles/gamepad.json"),
];

/// What the host sees when the dongle is plugged in, before any app connects.
pub fn default_profile() -> Profile {
    Profile::from_json(&serde_json::from_str(BUILT_IN[0]).unwrap()).unwrap()
}

const MAX_CUSTOM: usize = 4;
const MAX_STEPS: usize = 1000;
const VERSIONS: [&str; 3] = ["2025-11-25", "2025-06-18", "2025-03-26"];
const INSTRUCTIONS: &str = "Doppio is a physical USB device plugged into a host computer. These tools press real keys \
and move a real pointer on that host, and you cannot see its screen here. Switching profile unplugs and replugs the \
device. Call release_all if anything goes wrong. Only act on machines the user owns or may test, and confirm before \
anything destructive.";

const KEYS: [(&str, u8); 28] = [
    ("enter", 0x28), ("escape", 0x29), ("backspace", 0x2a), ("tab", 0x2b), ("space", 0x2c), ("capslock", 0x39),
    ("insert", 0x49), ("home", 0x4a), ("pageup", 0x4b), ("delete", 0x4c), ("end", 0x4d), ("pagedown", 0x4e),
    ("right", 0x4f), ("left", 0x50), ("down", 0x51), ("up", 0x52),
    ("f1", 0x3a), ("f2", 0x3b), ("f3", 0x3c), ("f4", 0x3d), ("f5", 0x3e), ("f6", 0x3f),
    ("f7", 0x40), ("f8", 0x41), ("f9", 0x42), ("f10", 0x43), ("f11", 0x44), ("f12", 0x45),
];
const MODIFIERS: [&str; 4] = ["ctrl", "shift", "alt", "gui"];
const BUTTONS: [&str; 3] = ["left", "right", "middle"];
const HAT: [&str; 9] = ["none", "up", "up_right", "right", "down_right", "down", "down_left", "left", "up_left"];
const AXES: [&str; 4] = ["left_x", "left_y", "right_x", "right_y"];

/// Modifier and key code for a character on a US keyboard.
pub fn key_for(c: char) -> Option<(u8, u8)> {
    const PLAIN: &str = "1234567890\n\u{1}\u{1}\t -=[]\\\u{1};'`,./";
    const SHIFTED: &str = "!@#$%^&*()\u{1}\u{1}\u{1}\u{1}\u{1}_+{}|\u{1}:\"~<>?";
    match c {
        'a'..='z' => Some((0, 4 + c as u8 - b'a')),
        'A'..='Z' => Some((2, 4 + c as u8 - b'A')),
        '\u{1}' => None,
        _ => [(0, PLAIN), (2, SHIFTED)].iter().find_map(|(m, row)| Some((*m, 0x1e + row.find(c)? as u8))),
    }
}

fn tools() -> Value {
    let num = |min: f64, max: f64, def: f64| json!({"type": "number", "minimum": min, "maximum": max, "default": def});
    let int = |min: i64, max: i64, def: i64| json!({"type": "integer", "minimum": min, "maximum": max, "default": def});
    let list = |items: Value, max: u32| json!({"type": "array", "items": items, "maxItems": max});
    let keys = KEYS.map(|k| k.0).join(", ");
    let tool = |name: &str, text: &str, props: Value, required: &[&str]| {
        let read_only = name == "get_status";
        json!({"name": name, "description": text,
            "inputSchema": {"type": "object", "properties": props, "required": required},
            "annotations": {"readOnlyHint": read_only, "destructiveHint": !read_only, "openWorldHint": !read_only}})
    };
    json!([
        tool("get_status", "USB state, active profile, last report from the host, and available profiles.", json!({}), &[]),
        tool("set_profile", "Become a different USB device. The host sees an unplug and a replug.",
            json!({"id": {"type": "string"}}), &["id"]),
        tool("load_custom_profile", "Check a custom HID profile (JSON, see https://doppio.vezz.io/profile.schema.json) \
            and keep it until power off. Then use set_profile.", json!({"profile": {"type": "object"}}), &["profile"]),
        tool("type_text", "Type text on the host as a keyboard. US layout only.",
            json!({"text": {"type": "string", "minLength": 1, "maxLength": 500}, "interval_ms": num(2., 500., 12.)}), &["text"]),
        tool("press_keys", &format!("Press a key combination and release it. Keys: single characters, or {keys}."),
            json!({"keys": list(json!({"type": "string"}), 6),
                "modifiers": list(json!({"type": "string", "enum": MODIFIERS}), 4), "hold_ms": num(1., 10_000., 40.)}), &[]),
        tool("move_mouse", "Move the pointer by a relative distance and/or scroll (positive scrolls up).",
            json!({"dx": int(-5000, 5000, 0), "dy": int(-5000, 5000, 0), "wheel": int(-100, 100, 0)}), &[]),
        tool("click_mouse", "Click a mouse button at the current pointer position.",
            json!({"button": {"type": "string", "enum": BUTTONS, "default": "left"}, "count": int(1, 3, 1)}), &[]),
        tool("gamepad", "Hold a gamepad state for a while, then release it.",
            json!({"buttons": list(json!({"type": "integer", "minimum": 1, "maximum": 16}), 16),
                "dpad": {"type": "string", "enum": HAT, "default": "none"},
                "left_x": num(-1., 1., 0.), "left_y": num(-1., 1., 0.), "right_x": num(-1., 1., 0.), "right_y": num(-1., 1., 0.),
                "hold_ms": num(1., 10_000., 100.)}), &[]),
        tool("play_reports", "Send raw HID input reports with exact timing, for any profile. Everything is released at the end.",
            json!({"steps": {"type": "array", "minItems": 1, "maxItems": MAX_STEPS, "items": {"type": "object", "properties": {
                "report": {"type": "string", "description": "Hex bytes, report ID first if the profile uses IDs"},
                "delay_ms": num(0., 60_000., 0.), "interface": int(0, 3, 0)}, "required": ["report"]}}}), &["steps"]),
        tool("release_all", "Emergency stop: ends any running sequence and releases every key and button.", json!({}), &[]),
    ])
}

type Out = Result<String, String>;

fn number(args: &Value, key: &str, min: f64, max: f64, default: f64) -> Result<f64, String> {
    args.get(key)
        .map_or(Some(default), Value::as_f64)
        .filter(|v| (min..=max).contains(v))
        .ok_or_else(|| format!("{key} must be a number from {min} to {max}"))
}

fn choice(v: Option<&Value>, names: &[&str], what: &str) -> Result<usize, String> {
    let Some(v) = v else { return Ok(0) };
    let found = v.as_str().and_then(|s| names.iter().position(|n| *n == s));
    found.ok_or_else(|| format!("{what} must be one of {}", names.join(", ")))
}

fn array<'a>(args: &'a Value, key: &str) -> Result<&'a [Value], String> {
    match args.get(key) {
        None => Ok(&[]),
        Some(v) => v.as_array().map(Vec::as_slice).ok_or_else(|| format!("{key} must be a list")),
    }
}

fn explain(s: Status) -> String {
    match s {
        Status::Busy => "Doppio is busy: a sequence started in the app is running",
        Status::UsbNotReady => "The host has not set up the USB device. Is Doppio plugged in?",
        Status::BadMacro => "A report does not match the active profile",
        Status::NoProfile => "Choose a profile first",
        Status::BadProfile => "This profile is not valid",
        Status::TooManyEndpoints => "This profile needs more USB endpoints than the chip has",
        _ => "Doppio refused the request",
    }
    .into()
}

/// A sequence of reports in the form the engine plays.
struct Steps(Vec<u8>, u16);

impl Steps {
    fn new() -> Self {
        Steps(vec![AGENT_SLOT, 0, 0], 0)
    }
    fn add(&mut self, delay_ms: f64, face: u8, report: &[u8]) {
        self.0.extend(((delay_ms * 1000.0).round() as u32).to_le_bytes());
        self.0.extend([face, report.len() as u8]);
        self.0.extend(report);
        self.1 += 1;
    }
    fn bytes(mut self) -> Vec<u8> {
        self.0[1..3].copy_from_slice(&self.1.to_le_bytes());
        self.0
    }
}

impl<P: Port, H: Host<P>> Mcp<P, H> {
    pub fn new(host: H) -> Self {
        let profiles = BUILT_IN.iter().map(|text| named(&serde_json::from_str(text).unwrap()).unwrap()).collect();
        Self { host, profiles: Mutex::new(profiles), port: PhantomData }
    }

    pub fn host(&self) -> &H {
        &self.host
    }

    fn profiles(&self) -> std::sync::MutexGuard<'_, Vec<Named>> {
        self.profiles.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Emergency calls and questions must not wait behind a running action.
    pub fn is_urgent(&self, q: &Value) -> bool {
        q["method"] != "tools/call" || q["params"]["name"] == "release_all"
    }

    pub fn handle(&self, q: &Value) -> Option<Value> {
        let id = &q["id"];
        let method = q["method"].as_str().unwrap_or("");
        if q.is_object() && !method.is_empty() && q.get("id").is_none() {
            return None; // a notification
        }
        let params = &q["params"];
        let result = match method {
            _ if !(id.is_string() || id.is_number()) || method.is_empty() => Err((-32600, "Invalid request")),
            "initialize" => {
                let asked = params["protocolVersion"].as_str().unwrap_or("");
                let version = VERSIONS.iter().find(|v| **v == asked).unwrap_or(&VERSIONS[0]);
                Ok(json!({"protocolVersion": version, "capabilities": {"tools": {}},
                    "serverInfo": {"name": "doppio", "version": env!("CARGO_PKG_VERSION")}, "instructions": INSTRUCTIONS}))
            }
            "ping" => Ok(json!({})),
            "tools/list" => Ok(json!({"tools": tools()})),
            "tools/call" => self.call(params["name"].as_str().unwrap_or(""), &params["arguments"]).ok_or((-32602, "Unknown tool")),
            _ => Err((-32601, "Method not found")),
        };
        Some(match result {
            Ok(r) => json!({"jsonrpc": "2.0", "id": id, "result": r}),
            Err((code, message)) => json!({"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": message}}),
        })
    }

    fn call(&self, name: &str, a: &Value) -> Option<Value> {
        let out = match name {
            "get_status" => self.get_status(),
            "set_profile" => self.set_profile(a),
            "load_custom_profile" => self.load_custom_profile(a),
            "type_text" => self.type_text(a),
            "press_keys" => self.press_keys(a),
            "move_mouse" => self.move_mouse(a),
            "click_mouse" => self.click_mouse(a),
            "gamepad" => self.gamepad(a),
            "play_reports" => self.play_reports(a),
            "release_all" => {
                self.host.with(Engine::release_all);
                Ok("Everything is released.".into())
            }
            _ => return None,
        };
        let failed = out.is_err();
        Some(json!({"content": [{"type": "text", "text": out.unwrap_or_else(|e| e)}], "isError": failed}))
    }

    // ---- Actions on the engine ----

    fn active_id(&self) -> Option<String> {
        let active = self.host.with(|e| e.active().cloned())?;
        let found = self.profiles().iter().find(|p| p.profile == *active).map(|p| p.id.clone());
        Some(found.unwrap_or_else(|| "custom, set by the app".into()))
    }

    /// Switches profile if needed and waits for the host. Returns its name.
    fn activate(&self, id: &str) -> Out {
        let (name, profile) = {
            let all = self.profiles();
            let ids = || all.iter().map(|p| p.id.as_str()).collect::<Vec<_>>().join(", ");
            let p = all.iter().find(|p| p.id == id).ok_or_else(|| format!("Unknown profile \"{id}\". Available: {}", ids()))?;
            (p.name.clone(), p.profile.clone())
        };
        self.host.with(|e| {
            if e.active().is_none_or(|a| **a != profile) {
                e.set_profile(profile);
            }
        });
        for _ in 0..500 {
            if self.host.with(|e| e.usb()) == Usb::Configured {
                return Ok(name);
            }
            self.host.sleep_ms(10);
        }
        Err(explain(Status::UsbNotReady))
    }

    /// Plays on the dongle's clock and waits for the end.
    fn play(&self, steps: Steps) -> Result<(), String> {
        let data = steps.bytes();
        let status = self.host.with(|e| match e.macro_set(&data) {
            Status::Ok => e.macro_play(AGENT_SLOT, 1),
            other => other,
        });
        if status != Status::Ok {
            return Err(explain(status));
        }
        while self.host.with(|e| e.playing()) {
            self.host.sleep_ms(2);
        }
        if self.host.with(|e| e.was_stopped()) {
            return Err("Stopped before the end. Everything is released.".into());
        }
        Ok(())
    }

    // ---- Tools ----

    fn get_status(&self) -> Out {
        let (usb, reports) = self.host.with(|e| (e.usb(), e.host_reports().clone()));
        let reports: serde_json::Map<_, _> =
            (0..).zip(&reports).filter(|(_, r)| !r.is_empty()).map(|(i, r): (u8, _)| (i.to_string(), to_hex(r).into())).collect();
        let profiles: Vec<_> = self.profiles().iter().map(|p| json!({"id": p.id, "name": p.name})).collect();
        Ok(json!({"usb": format!("{usb:?}").to_lowercase(), "activeProfile": self.active_id(),
            "hostReports": reports, "profiles": profiles}).to_string())
    }

    fn set_profile(&self, a: &Value) -> Out {
        let name = self.activate(a["id"].as_str().ok_or("Give the profile id")?)?;
        Ok(format!("The host now sees \"{name}\"."))
    }

    fn load_custom_profile(&self, a: &Value) -> Out {
        let p = named(&a["profile"])?;
        let id = p.id.clone();
        let mut all = self.profiles();
        match all.iter().position(|x| x.id == id) {
            Some(i) if i < BUILT_IN.len() => return Err("The profile needs its own id".into()),
            Some(i) => all[i] = p,
            None if all.len() == BUILT_IN.len() + MAX_CUSTOM => return Err("No room for another custom profile".into()),
            None => all.push(p),
        }
        Ok(format!("Profile \"{id}\" is valid and loaded."))
    }

    fn type_text(&self, a: &Value) -> Out {
        let gap = number(a, "interval_ms", 2., 500., 12.)?;
        let text = a["text"].as_str().unwrap_or("");
        let count = text.chars().count();
        if !(1..=500).contains(&count) {
            return Err("text must have 1 to 500 characters".into());
        }
        let bad: String = text.chars().filter(|c| key_for(*c).is_none()).collect();
        if !bad.is_empty() {
            return Err(format!("A US keyboard cannot type: {bad}"));
        }
        let mut steps = Steps::new();
        for (m, key) in text.chars().filter_map(key_for) {
            steps.add(gap, 0, &[m, 0, key, 0, 0, 0, 0, 0]);
            steps.add(gap, 0, &[0; 8]);
        }
        self.activate("keyboard")?;
        self.play(steps)?;
        Ok(format!("Typed {count} characters."))
    }

    fn press_keys(&self, a: &Value) -> Out {
        let hold = number(a, "hold_ms", 1., 10_000., 40.)?;
        let mut report = [0u8; 8];
        for m in array(a, "modifiers")? {
            report[0] |= 1 << choice(Some(m), &MODIFIERS, "modifiers")?;
        }
        let keys = array(a, "keys")?;
        if keys.len() > 6 {
            return Err("At most 6 keys at once".into());
        }
        for (i, k) in keys.iter().enumerate() {
            let text = k.as_str().unwrap_or("");
            let named = KEYS.iter().find(|x| x.0 == text.to_lowercase()).map(|x| (0, x.1));
            let single = || text.chars().next().filter(|_| text.chars().count() == 1).and_then(key_for);
            let (shift, key) = named.or_else(single).ok_or_else(|| format!("Unknown key \"{text}\""))?;
            report[0] |= shift;
            report[2 + i] = key;
        }
        if report == [0; 8] {
            return Err("Give at least one key or modifier".into());
        }
        let mut steps = Steps::new();
        steps.add(0., 0, &report);
        steps.add(hold, 0, &[0; 8]);
        self.activate("keyboard")?;
        self.play(steps)?;
        Ok("Pressed and released.".into())
    }

    fn move_mouse(&self, a: &Value) -> Out {
        let dx = number(a, "dx", -5000., 5000., 0.)? as i32;
        let dy = number(a, "dy", -5000., 5000., 0.)? as i32;
        let wheel = number(a, "wheel", -100., 100., 0.)? as i8;
        let n = (dx.abs().max(dy.abs()) + 99) / 100;
        let mut steps = Steps::new();
        for i in 0..n.max(1) {
            let part = |v: i32| (v * (i + 1) / n.max(1) - v * i / n.max(1)) as i8 as u8; // parts add up exactly
            steps.add(4., 0, &[0, part(dx), part(dy), if i == 0 { wheel as u8 } else { 0 }]);
        }
        self.activate("mouse")?;
        self.play(steps)?;
        Ok("Moved.".into())
    }

    fn click_mouse(&self, a: &Value) -> Out {
        let button = 1 << choice(a.get("button"), &BUTTONS, "button")?;
        let mut steps = Steps::new();
        for _ in 0..number(a, "count", 1., 3., 1.)? as u8 {
            steps.add(40., 0, &[button, 0, 0, 0]);
            steps.add(40., 0, &[0; 4]);
        }
        self.activate("mouse")?;
        self.play(steps)?;
        Ok("Clicked.".into())
    }

    fn gamepad(&self, a: &Value) -> Out {
        let mut bits = 0u16;
        for b in array(a, "buttons")? {
            let n = b.as_u64().filter(|n| (1..=16).contains(n)).ok_or("Buttons are numbered 1 to 16")?;
            bits |= 1 << (n - 1);
        }
        let mut report = bits.to_le_bytes().to_vec();
        report.push(choice(a.get("dpad"), &HAT, "dpad")? as u8);
        for axis in AXES {
            report.push((number(a, axis, -1., 1., 0.)? * 127.0).round() as i8 as u8);
        }
        let mut steps = Steps::new();
        steps.add(0., 0, &report);
        steps.add(number(a, "hold_ms", 1., 10_000., 100.)?, 0, &[0; 7]);
        self.activate("gamepad")?;
        self.play(steps)?;
        Ok("Done.".into())
    }

    fn play_reports(&self, a: &Value) -> Out {
        let list = array(a, "steps")?;
        if !(1..=MAX_STEPS).contains(&list.len()) {
            return Err(format!("steps must hold 1 to {MAX_STEPS} reports"));
        }
        let mut steps = Steps::new();
        for s in list {
            let report = s["report"].as_str().and_then(from_hex).filter(|r| (1..=64).contains(&r.len()));
            let report = report.ok_or("report must be 1 to 64 hex bytes")?;
            steps.add(number(s, "delay_ms", 0., 60_000., 0.)?, number(s, "interface", 0., 3., 0.)? as u8, &report);
        }
        self.play(steps)?;
        Ok(format!("Sent {} reports.", list.len()))
    }
}

fn named(j: &Value) -> Result<Named, String> {
    let text = |key: &str| j[key].as_str().filter(|t| !t.is_empty() && t.len() <= 100).map(String::from);
    Ok(Named {
        id: text("id").ok_or("The profile needs an id")?,
        name: text("name").ok_or("The profile needs a name")?,
        profile: Profile::from_json(j).map_err(explain)?,
    })
}
