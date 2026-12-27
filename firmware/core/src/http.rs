//! The smallest HTTP server that MCP's "Streamable HTTP" transport needs: POST /mcp with a
//! bearer key, one JSON answer per request, no sessions.
use crate::engine::Port;
use crate::mcp::{Host, Mcp};
use serde_json::Value;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

const MAX_BODY: usize = 16 * 1024;
const MAX_CLIENTS: usize = 4;

/// Compares in constant time, so response timing reveals nothing about the key.
fn same(a: &[u8], b: &[u8]) -> bool {
    a.len() == b.len() && a.iter().zip(b).fold(0, |d, (x, y)| d | (x ^ y)) == 0
}

struct Request {
    method: String,
    path: String,
    key: String,
    browser: bool,
    body: Vec<u8>,
}

fn read_request(stream: &TcpStream) -> Result<Request, u16> {
    // The limit covers the head and the body, so nobody can make the dongle run out of memory.
    let mut r = BufReader::new(stream.take(MAX_BODY as u64 + 4096));
    let mut line = String::new();
    r.read_line(&mut line).map_err(|_| 400u16)?;
    let mut words = line.split_whitespace();
    let mut q = Request {
        method: words.next().ok_or(400u16)?.into(),
        path: words.next().ok_or(400u16)?.into(),
        key: String::new(),
        browser: false,
        body: vec![],
    };
    let mut length = 0usize;
    loop {
        line.clear();
        if r.read_line(&mut line).map_err(|_| 400u16)? == 0 {
            return Err(400);
        }
        let Some((name, value)) = line.trim_end().split_once(':') else { break };
        let value = value.trim();
        match name.to_ascii_lowercase().as_str() {
            "content-length" => length = value.parse().map_err(|_| 400u16)?,
            "authorization" => q.key = value.strip_prefix("Bearer ").unwrap_or("").into(),
            "origin" => q.browser = true,
            "transfer-encoding" => return Err(411),
            _ => {}
        }
    }
    if length > MAX_BODY {
        return Err(413);
    }
    q.body = vec![0; length];
    r.read_exact(&mut q.body).map_err(|_| 400u16)?;
    Ok(q)
}

fn answer<P: Port, H: Host<P>>(stream: &TcpStream, key: &str, mcp: &Mcp<P, H>, turn: &Mutex<()>) -> (u16, String) {
    let q = match read_request(stream) {
        Ok(q) => q,
        Err(code) => return (code, String::new()),
    };
    if q.path != "/mcp" {
        return (404, String::new());
    }
    // A web page the user happens to visit must never reach the USB device.
    if q.browser {
        return (403, String::new());
    }
    if key.is_empty() || !same(q.key.as_bytes(), key.as_bytes()) {
        return (401, String::new());
    }
    if q.method != "POST" {
        return (405, String::new());
    }
    let Ok(message) = serde_json::from_slice::<Value>(&q.body) else { return (400, String::new()) };
    // One action at a time, except an emergency stop.
    let _turn = (!mcp.is_urgent(&message)).then(|| turn.lock().unwrap_or_else(|e| e.into_inner()));
    match mcp.handle(&message) {
        Some(reply) => (200, reply.to_string()),
        None => (202, String::new()),
    }
}

fn reply(mut stream: &TcpStream, code: u16, body: &str) -> std::io::Result<()> {
    let reason = match code {
        200 => "OK",
        202 => "Accepted",
        401 => "Unauthorized\r\nWWW-Authenticate: Bearer",
        405 => "Method Not Allowed\r\nAllow: POST",
        _ => "Refused",
    };
    let head = format!(
        "HTTP/1.1 {code} {reason}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
        body.len()
    );
    stream.write_all([head.as_bytes(), body.as_bytes()].concat().as_slice())
}

/// Serves until the process ends. `key` can change at any time; an empty key refuses everyone.
pub fn serve<P, H>(listener: TcpListener, key: Arc<Mutex<String>>, mcp: Arc<Mcp<P, H>>)
where
    P: Port + 'static,
    H: Host<P> + Send + Sync + 'static,
{
    static CLIENTS: AtomicUsize = AtomicUsize::new(0);
    static TURN: OnceLock<Mutex<()>> = OnceLock::new();
    for stream in listener.incoming().flatten() {
        if CLIENTS.fetch_add(1, Ordering::SeqCst) >= MAX_CLIENTS {
            CLIENTS.fetch_sub(1, Ordering::SeqCst);
            let _ = reply(&stream, 503, "");
            continue;
        }
        let (key, mcp) = (key.clone(), mcp.clone());
        let work = move || {
            let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
            let _ = stream.set_write_timeout(Some(Duration::from_secs(5)));
            let key = key.lock().unwrap_or_else(|e| e.into_inner()).clone();
            let (code, body) = answer(&stream, &key, &mcp, TURN.get_or_init(Default::default));
            let _ = reply(&stream, code, &body);
            CLIENTS.fetch_sub(1, Ordering::SeqCst);
        };
        if std::thread::Builder::new().stack_size(12 * 1024).spawn(work).is_err() {
            CLIENTS.fetch_sub(1, Ordering::SeqCst);
        }
    }
}
