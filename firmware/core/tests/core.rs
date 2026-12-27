use doppio_core::engine::{AGENT_SLOT, Engine};
use doppio_core::frame::{self, Reassembler, msg};
use doppio_core::mcp::Mcp;
use doppio_core::profile::{Profile, from_hex, to_hex};
use doppio_core::sim::{Sim, SimHost, SimPort};
use doppio_core::{Status, Usb};
use serde_json::{Value, json};

fn vectors() -> Value {
    serde_json::from_str(include_str!("../../../protocol/vectors.json")).unwrap()
}
fn encoded(id: &str) -> Vec<u8> {
    hex(&vectors()["profiles"][id])
}
fn hex(v: &Value) -> Vec<u8> {
    from_hex(v.as_str().unwrap()).unwrap()
}
fn command(e: &mut Engine<SimPort>, kind: u8, payload: &[u8]) -> Option<Status> {
    e.port.messages.clear();
    e.on_frame(&frame::encode(kind, 7, payload));
    let code = e.port.messages.iter().rev().find(|m| m.0 == msg::RESPONSE || m.0 == msg::ERROR)?.1[0];
    Some(unsafe { std::mem::transmute::<u8, Status>(code) })
}
fn ready(id: &str) -> Sim {
    let mut s = Sim::default();
    assert_eq!(command(&mut s.engine, msg::PROFILE_SET, &encoded(id)), Some(Status::Ok));
    s.run_ms(200);
    assert_eq!(s.engine.usb(), Usb::Configured);
    s
}
fn released(s: &Sim) -> bool {
    s.engine.port.sent.last().is_some_and(|r| r.2.iter().all(|b| *b == 0))
}

#[test]
fn shared_vectors() {
    let v = vectors();
    for f in v["frames"].as_array().unwrap() {
        let (kind, seq) = (f["type"].as_u64().unwrap() as u8, f["seq"].as_u64().unwrap() as u8);
        let (payload, want) = (hex(&f["payload"]), hex(&f["encoded"]));
        assert_eq!(frame::encode(kind, seq, &payload), want);
        assert_eq!(frame::decode(&want), Some((kind, seq, &payload[..])));
    }
    for f in v["fragments"].as_array().unwrap() {
        let whole = hex(&f["frame"]);
        let parts: Vec<_> = frame::fragments(&whole, f["size"].as_u64().unwrap() as usize).collect();
        assert_eq!(json!(parts.iter().map(|p| to_hex(p)).collect::<Vec<_>>()), f["parts"]);
        let mut r = Reassembler::default();
        let done: Vec<_> = parts.iter().filter_map(|p| r.add(p)).collect();
        assert_eq!(done, [whole]);
    }
    for id in ["keyboard", "mouse", "gamepad", "gps"] {
        let j = std::fs::read_to_string(format!("../../profiles/{id}.json")).unwrap();
        let from_json = Profile::from_json(&serde_json::from_str(&j).unwrap()).unwrap();
        assert_eq!(Profile::decode(&encoded(id)).unwrap(), from_json);
    }
}

#[test]
fn damaged_fragments_are_dropped() {
    let mut r = Reassembler::default();
    for part in [&[][..], &[0x00, 1], &[0x80, 1], &[0x42, 1], &[0x41, 1]] {
        assert_eq!(r.add(part), None);
    }
    assert_eq!(r.add(&[0xC0, 9]), Some(vec![9]));
    for i in 0..200u8 {
        let mut part = vec![0; 600];
        part[0] = if i == 0 { 0x80 } else { i & 0x3F };
        assert_eq!(r.add(&part), None);
    }
}

/// Every single-byte change, every truncation and random data must be handled without a panic.
#[test]
fn hostile_input() {
    for id in ["keyboard", "mouse", "gamepad"] {
        let good = encoded(id);
        for n in 0..good.len() {
            assert_eq!(Profile::decode(&good[..n]), Err(Status::BadProfile));
        }
        for i in 0..good.len() {
            for v in 0..=255 {
                let mut d = good.clone();
                d[i] = v;
                if let Ok(p) = Profile::decode(&d) {
                    p.config_descriptor();
                }
            }
        }
    }
    let (mut seed, mut s) = (1u64, ready("keyboard"));
    let mut random = || {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (seed >> 33) as u8
    };
    for _ in 0..50_000 {
        let payload: Vec<u8> = (0..random()).map(|_| random()).collect();
        s.engine.on_frame(&payload);
        s.engine.on_frame(&frame::encode(random() % 12, 0, &payload));
        s.engine.port.messages.clear();
        s.engine.port.sent.clear();
        s.run_ms(1);
    }
}

#[test]
fn endpoint_limits_and_descriptors() {
    let one = Profile::decode(&encoded("keyboard")).unwrap();
    let good = encoded("keyboard");
    let start = good.len() - 1 - (good.len() - 1 - (7 + 8 + 16 + 11)); // after the three strings
    assert_eq!(good[start], 1);
    for count in 1..=5usize {
        for out in 0..=1u8 {
            let mut d = good[..start].to_vec();
            d.push(count as u8);
            for _ in 0..count {
                let at = d.len();
                d.extend(&good[start + 1..]);
                d[at + 4] = out;
            }
            let p = Profile::decode(&d);
            if count > 4 || count * (1 + out as usize) > 6 {
                assert_eq!(p, Err(Status::TooManyEndpoints));
                continue;
            }
            let c = p.unwrap().config_descriptor();
            assert_eq!(u16::from_le_bytes([c[2], c[3]]) as usize, c.len());
            let (mut at, mut interfaces, mut endpoints) = (0, 0, vec![]);
            while at < c.len() {
                match c[at + 1] {
                    4 => interfaces += 1,
                    5 => endpoints.push(c[at + 2]),
                    _ => {}
                }
                at += c[at] as usize;
            }
            assert_eq!((at, interfaces, endpoints.len()), (c.len(), count, count * (1 + out as usize)));
            endpoints.sort();
            endpoints.dedup();
            assert_eq!(endpoints.len(), count * (1 + out as usize));
        }
    }
    assert_eq!(one.device_descriptor().len(), 18);
}

#[test]
fn serial_port() {
    let mut s = ready("gps");
    let p = Profile::decode(&encoded("gps")).unwrap();
    assert_eq!(p.device_descriptor()[4], 2);
    let c = p.config_descriptor();
    assert_eq!((c.len(), c[2], c[4]), (67, 67, 2));
    let text = [b"\x00".as_slice(), b"$GPRMC\r\n"].concat();
    assert_eq!(command(&mut s.engine, msg::INPUT, &text), None);
    s.run_ms(5);
    assert_eq!(s.engine.port.sent.last().unwrap().2, b"$GPRMC\r\n");
    assert_eq!(command(&mut s.engine, msg::INPUT, &[0; 66]), Some(Status::BadReport));
    assert_eq!(command(&mut s.engine, msg::INPUT, &[0]), Some(Status::BadReport));
    // A serial port shares the device with nothing else.
    let mut two = encoded("gps");
    let at = two.len() - 4;
    two[at] = 2;
    two.extend([2, 0, 0]);
    assert_eq!(Profile::decode(&two), Err(Status::BadProfile));
}

#[test]
fn live_input() {
    let mut s = Sim::default();
    let press = [0, 2, 0, 4, 0, 0, 0, 0, 0];
    let e = &mut s.engine;
    assert_eq!(command(e, msg::INPUT, &press), Some(Status::NoProfile));
    assert_eq!(command(e, msg::PROFILE_SET, &encoded("keyboard")), Some(Status::Ok));
    assert_eq!(e.port.messages[0], (msg::STATUS, vec![0, 1, 0xFF])); // "detached" comes before the response
    assert_eq!(command(e, msg::INPUT, &press), Some(Status::UsbNotReady));
    s.run_ms(200);
    let e = &mut s.engine;
    assert_eq!(command(e, msg::INPUT, &press[..8]), Some(Status::BadReport));
    assert_eq!(command(e, msg::INPUT, &[1, 2, 0, 4, 0, 0, 0, 0, 0]), Some(Status::BadReport));
    assert_eq!(command(e, msg::INPUT, &press), None); // silence is success
    s.run_ms(5);
    assert_eq!(s.engine.port.sent.last().unwrap().2, press[1..]);
    s.engine.on_disconnect();
    s.run_ms(5);
    assert!(released(&s));
    // The host stops reading: the queue fills, and letting go still comes first.
    s.engine.port.stuck = true;
    let busy = (0..40).filter(|_| command(&mut s.engine, msg::INPUT, &press) == Some(Status::Busy)).count();
    assert_eq!(busy, 8);
    assert_eq!(command(&mut s.engine, msg::RELEASE_ALL, &[]), Some(Status::Ok));
    s.engine.port.stuck = false;
    let before = s.engine.port.sent.len();
    s.run_ms(50);
    assert!(s.engine.port.sent.len() == before + 1 && released(&s));

    s.engine.on_host_report(0, &[2]);
    assert_eq!(s.engine.port.messages.last().unwrap().1[4..], [0, 2]);
    assert_eq!(command(&mut s.engine, 0x55, &[]), Some(Status::Unsupported));
    s.engine.on_frame(&[1, 1, 9, 0]);
    assert_eq!(s.engine.port.messages.last().unwrap(), &(msg::ERROR, vec![Status::BadFrame as u8]));
}

#[test]
fn switching_profile_releases_keys_first() {
    let mut s = ready("keyboard");
    command(&mut s.engine, msg::INPUT, &[0, 0, 0, 4, 0, 0, 0, 0, 0]);
    s.run_ms(5);
    command(&mut s.engine, msg::PROFILE_SET, &encoded("mouse"));
    s.run_ms(20);
    assert!(released(&s) && s.engine.port.sent.last().unwrap().2.len() == 8);
    s.run_ms(200);
    assert_eq!(s.engine.usb(), Usb::Configured);
}

#[test]
fn macros() {
    let m = hex(&vectors()["macro"]["encoded"]);
    let mut s = Sim::default();
    assert_eq!(command(&mut s.engine, msg::MACRO_SET, &m), Some(Status::NoProfile));
    let mut s = ready("keyboard");
    assert_eq!(command(&mut s.engine, msg::MACRO_PLAY, &[0, 1, 0]), Some(Status::BadMacro));
    for n in 0..m.len() {
        assert_eq!(command(&mut s.engine, msg::MACRO_SET, &m[..n]), Some(Status::BadMacro));
    }
    let mut reserved = m.clone();
    reserved[0] = AGENT_SLOT;
    assert_eq!(command(&mut s.engine, msg::MACRO_SET, &reserved), Some(Status::BadMacro));
    assert_eq!(command(&mut s.engine, msg::MACRO_SET, &m), Some(Status::Ok));
    s.engine.port.sent.clear();
    assert_eq!(command(&mut s.engine, msg::MACRO_PLAY, &[0, 3, 0]), Some(Status::Ok));
    assert_eq!(command(&mut s.engine, msg::MACRO_PLAY, &[0, 3, 0]), Some(Status::Busy));
    assert_eq!(command(&mut s.engine, msg::MACRO_SET, &m), Some(Status::Busy));
    s.run_ms(100);
    let t: Vec<_> = s.engine.port.sent.iter().map(|r| r.0).collect();
    assert!(!s.engine.playing() && !s.engine.was_stopped() && released(&s));
    assert_eq!(t.len(), 7); // three rounds of two, then the neutral report
    // The first report leaves on the next pass of the loop; from there every round takes 12 + 1 ms.
    assert!((11_000..=12_000).contains(&(t[1] - t[0])));
    assert_eq!((t[3] - t[1], t[5] - t[1]), (13_000, 26_000));
    // Endless, then stopped in the middle.
    command(&mut s.engine, msg::MACRO_PLAY, &[0, 0, 0]);
    s.run_ms(500);
    assert!(s.engine.playing());
    assert_eq!(command(&mut s.engine, msg::MACRO_STOP, &[]), Some(Status::Ok));
    s.run_ms(5);
    assert!(s.engine.was_stopped() && released(&s));
    // Unplugging ends it too, and a new profile forgets old macros.
    command(&mut s.engine, msg::MACRO_PLAY, &[0, 0, 0]);
    s.engine.on_usb(Usb::Detached);
    assert!(!s.engine.playing());
    command(&mut s.engine, msg::PROFILE_SET, &encoded("mouse"));
    s.run_ms(200);
    assert_eq!(command(&mut s.engine, msg::MACRO_PLAY, &[0, 1, 0]), Some(Status::BadMacro));
}

struct Agent(Mcp<SimPort, SimHost>);

impl Agent {
    fn ask(&self, method: &str, params: Value) -> Value {
        self.0.handle(&json!({"jsonrpc": "2.0", "id": 1, "method": method, "params": params})).map(|t| serde_json::from_str(&t).unwrap()).unwrap()
    }
    /// Text of the answer, marked when it is an error, and the reports the host received.
    fn call(&self, name: &str, args: Value) -> (String, Vec<Vec<u8>>) {
        self.0.host().0.lock().unwrap().engine.port.sent.clear();
        let r = self.ask("tools/call", json!({"name": name, "arguments": args}));
        let text = r["result"]["content"][0]["text"].as_str().unwrap_or_else(|| panic!("{r}"));
        let mark = if r["result"]["isError"] == true { "ERROR " } else { "" };
        let mut sim = self.0.host().0.lock().unwrap();
        sim.run_ms(5);
        (format!("{mark}{text}"), sim.engine.port.sent.iter().map(|s| s.2.clone()).collect())
    }
}

#[test]
fn mcp_protocol() {
    let a = Agent(Mcp::new(SimHost::default()));
    assert_eq!(a.ask("initialize", json!({"protocolVersion": "2025-06-18"}))["result"]["protocolVersion"], "2025-06-18");
    assert_eq!(a.ask("initialize", json!({"protocolVersion": "1999-01-01"}))["result"]["protocolVersion"], "2025-11-25");
    assert_eq!(a.ask("tools/list", Value::Null)["result"]["tools"].as_array().unwrap().len(), 10);
    assert_eq!(a.ask("nope", Value::Null)["error"]["code"], -32601);
    assert_eq!(a.ask("tools/call", json!({"name": "nope"}))["error"]["code"], -32602);
    assert!(a.0.handle(&json!({"jsonrpc": "2.0", "method": "notifications/initialized"})).is_none());
    for bad in [json!([]), json!(1), json!({"id": 3}), json!({"id": null, "method": "ping"})] {
        let reply: Value = serde_json::from_str(&a.0.handle(&bad).unwrap()).unwrap();
        assert_eq!(reply["error"]["code"], -32600);
    }
    assert!(!a.0.is_urgent(&json!({"method": "tools/call", "params": {"name": "type_text", "arguments": {"text": "release_all"}}})));
}

#[test]
fn mcp_tools() {
    let a = Agent(Mcp::new(SimHost::default()));
    let (text, sent) = a.call("type_text", json!({"text": "Hi, \"A\"\n?"}));
    assert_eq!(text, "Typed 9 characters.");
    assert_eq!(sent[0], [2, 0, 0x0b, 0, 0, 0, 0, 0]);
    assert_eq!(sent.last().unwrap(), &[0; 8]);
    assert!(a.call("type_text", json!({"text": "è"})).0.starts_with("ERROR A US keyboard cannot type: è"));
    assert!(a.call("type_text", json!({})).0.starts_with("ERROR"));
    assert!(a.call("type_text", json!({"text": "a", "interval_ms": 0})).0.starts_with("ERROR interval_ms"));

    let (_, sent) = a.call("press_keys", json!({"keys": ["F12", "A"], "modifiers": ["ctrl", "alt"]}));
    assert_eq!(sent[0], [7, 0, 0x45, 4, 0, 0, 0, 0]);
    for bad in [json!({}), json!({"keys": ["f13"]}), json!({"keys": "a"}), json!({"modifiers": ["hyper"]})] {
        assert!(a.call("press_keys", bad).0.starts_with("ERROR"));
    }

    let (_, sent) = a.call("move_mouse", json!({"dx": 333, "dy": -250, "wheel": -1}));
    let sum = |i: usize| sent.iter().filter(|r| r.len() == 4).map(|r| r[i] as i8 as i32).sum::<i32>();
    assert_eq!((sum(1), sum(2), sum(3)), (333, -250, -1));
    assert!(a.call("get_status", json!({})).0.contains("\"activeProfile\":\"mouse\""));
    let (_, sent) = a.call("click_mouse", json!({"button": "right", "count": 2}));
    assert_eq!(sent.iter().filter(|r| **r == [2, 0, 0, 0]).count(), 2);

    let (_, sent) = a.call("gamepad", json!({"buttons": [1, 16], "dpad": "left", "left_x": -1, "right_y": 0.5}));
    assert!(sent.contains(&vec![1, 0x80, 7, 0x81, 0, 0, 64]) && sent.last().unwrap() == &[0; 7]);
    assert_eq!(a.call("play_reports", json!({"steps": [{"report": "01 00 00 00 00 00 00"}]})).0, "Sent 1 reports.");
    assert!(a.call("play_reports", json!({"steps": [{"report": "01"}]})).0.contains("does not match"));
    assert!(a.call("play_reports", json!({"steps": [{"report": "zz"}]})).0.contains("hex"));

    let mut p: Value = serde_json::from_str(include_str!("../../../profiles/keyboard.json")).unwrap();
    assert!(a.call("load_custom_profile", json!({"profile": p})).0.contains("own id"));
    p["id"] = json!("mine");
    p["usb"]["pid"] = json!("0x0009");
    assert!(a.call("load_custom_profile", json!({"profile": p})).0.contains("valid"));
    assert!(a.call("set_profile", json!({"id": "mine"})).0.starts_with("The host now sees"));
    assert!(a.call("set_profile", json!({"id": "webcam"})).0.starts_with("ERROR Unknown profile"));
    assert_eq!(a.call("release_all", json!({})).0, "Everything is released.");
}

/// Must match the character table of the app (app/lib/core/keymap.dart).
#[test]
fn us_layout() {
    let want: [u8; 43] = [
        0x2c, 0x9e, 0xb4, 0xa0, 0xa1, 0xa2, 0xa4, 0x34, 0xa6, 0xa7, 0xa5, 0xae, 0x36, 0x2d, 0x37, 0x38, 0x27, 0x1e, 0x1f, 0x20,
        0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0xb3, 0x33, 0xb6, 0x2e, 0xb7, 0xb8, 0x9f, 0x2f, 0x31, 0x30, 0xa3, 0xad, 0x35, 0xaf,
        0xb1, 0xb0, 0xb5,
    ];
    for (c, w) in " !\"#$%&'()*+,-./0123456789:;<=>?@[\\]^_`{|}~".chars().zip(want) {
        let (m, k) = doppio_core::mcp::key_for(c).unwrap();
        assert_eq!(k | if m == 2 { 0x80 } else { 0 }, w, "{c}");
    }
}
