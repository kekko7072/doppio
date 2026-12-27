//! The dongle's own MCP server on this computer, with a pretend USB host behind it.
//! cargo run --example serve -- 8766 my-key
use doppio_core::{http, mcp::Mcp, sim::SimHost};
use std::sync::{Arc, Mutex};

fn main() {
    let mut args = std::env::args().skip(1);
    let port = args.next().unwrap_or("8766".into());
    let key = args.next().unwrap_or("test".into());
    let listener = std::net::TcpListener::bind(format!("127.0.0.1:{port}")).unwrap();
    println!("http://{}/mcp", listener.local_addr().unwrap());
    http::serve(listener, Arc::new(Mutex::new(key)), Arc::new(Mcp::new(SimHost::default())));
}
