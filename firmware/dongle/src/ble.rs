//! The Bluetooth link to the app. Only phones that paired while the button's window was open get in.
use doppio_core::frame::{Reassembler, fragments, msg};
use esp_idf_svc::sys::{self, esp_timer_get_time as now_us};
use esp32_nimble::enums::{AuthReq, SecurityIOCap};
use esp32_nimble::utilities::{BleUuid, mutex::Mutex as BleMutex};
use esp32_nimble::{BLEAdvertisementData, BLECharacteristic, BLEDevice, NimbleProperties, uuid128};
use std::sync::atomic::{AtomicI64, AtomicUsize, Ordering::SeqCst};
use std::sync::mpsc::{Receiver, SyncSender, TrySendError, sync_channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

const SERVICE: BleUuid = uuid128!("d0bb1000-5e2a-4c8e-9d1f-7a3b6c4e2f10");
const COMMAND: BleUuid = uuid128!("d0bb1001-5e2a-4c8e-9d1f-7a3b6c4e2f10");
const EVENT: BleUuid = uuid128!("d0bb1002-5e2a-4c8e-9d1f-7a3b6c4e2f10");

const WINDOW_US: i64 = 60_000_000;
/// Time to finish pairing or encryption before a silent visitor is dropped.
const PATIENCE_US: i64 = 30_000_000;
const OUT_QUEUE: usize = 128;
/// Log messages are dropped when this many frames wait, so answers always get through.
const LOG_LIMIT: usize = 24;

pub enum Event {
    Frame(Vec<u8>),
    Disconnected,
}

struct Link {
    handle: u16,
    since: i64,
    trusted: bool,
    rx: Reassembler,
}

/// Identity address and long-term key: a stranger who copies a phone's address has another key.
#[derive(Clone, Copy, PartialEq)]
struct Bond {
    address: [u8; 7],
    key: [u8; 16],
}

static LINK: Mutex<Option<Link>> = Mutex::new(None);
static TRUSTED: Mutex<Vec<Bond>> = Mutex::new(Vec::new());
static WINDOW_ENDS: AtomicI64 = AtomicI64::new(0);
static WAITING: AtomicUsize = AtomicUsize::new(0);

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

fn now() -> i64 {
    unsafe { now_us() }
}

fn bond_at(key: sys::ble_store_key_sec) -> Option<Bond> {
    let mut v = sys::ble_store_value_sec::default();
    let found = unsafe { sys::ble_store_read_our_sec(&key, &mut v) } == 0 && v.ltk_present() != 0;
    let mut address = [v.peer_addr.type_; 7];
    address[1..].copy_from_slice(&v.peer_addr.val);
    found.then_some(Bond { address, key: v.ltk })
}

fn stored_bonds() -> Vec<Bond> {
    (0..sys::CONFIG_BT_NIMBLE_MAX_BONDS as u8)
        .map_while(|idx| bond_at(sys::ble_store_key_sec { idx, ..Default::default() }))
        .collect()
}

pub fn open_window() {
    WINDOW_ENDS.store(now() + WINDOW_US, SeqCst);
}
pub fn window_open() -> bool {
    now() < WINDOW_ENDS.load(SeqCst)
}
pub fn connected() -> bool {
    lock(&LINK).as_ref().is_some_and(|l| l.trusted)
}

pub fn forget_everyone() {
    WINDOW_ENDS.store(0, SeqCst);
    lock(&TRUSTED).clear();
    if let Some(l) = lock(&LINK).as_mut() {
        l.trusted = false;
    }
    let device = BLEDevice::take();
    let _ = device.delete_all_bonds();
    drop_link();
}

fn drop_link() {
    let handle = lock(&LINK).as_ref().map(|l| l.handle);
    if let Some(handle) = handle {
        let _ = BLEDevice::take().get_server().disconnect(handle);
    }
}

/// Call now and then.
pub fn poll() {
    let late = lock(&LINK).as_ref().is_some_and(|l| !l.trusted && now() - l.since > PATIENCE_US);
    if late {
        drop_link();
    }
}

/// Decides whether the phone that has just encrypted the link may stay.
fn admit(handle: u16, peer: sys::ble_addr_t) -> bool {
    let bond = bond_at(sys::ble_store_key_sec { peer_addr: peer, ..Default::default() });
    let mut trusted = lock(&TRUSTED);
    let ok = match bond {
        Some(b) if trusted.contains(&b) => true,
        Some(b) if window_open() => {
            trusted.retain(|t| t.address != b.address);
            // Keep one place free, so a refused stranger can never push out a known phone.
            if trusted.len() + 1 >= sys::CONFIG_BT_NIMBLE_MAX_BONDS as usize {
                let old = trusted.remove(0).address;
                let mut address = sys::ble_addr_t { type_: old[0], ..Default::default() };
                address.val.copy_from_slice(&old[1..]);
                unsafe { sys::ble_gap_unpair(&address) };
            }
            trusted.push(b);
            WINDOW_ENDS.store(0, SeqCst);
            true
        }
        _ => false,
    };
    if let Some(l) = lock(&LINK).as_mut().filter(|l| l.handle == handle) {
        l.trusted = ok;
    }
    ok
}

/// Queues a frame for the app. Never blocks.
pub fn emit(tx: &SyncSender<Vec<u8>>, frame: Vec<u8>) {
    let is_log = matches!(frame.first(), Some(&(msg::REPORT_SENT | msg::HOST_REPORT)));
    if !connected() || (is_log && WAITING.load(SeqCst) >= LOG_LIMIT) {
        return;
    }
    WAITING.fetch_add(1, SeqCst);
    if let Err(TrySendError::Full(_) | TrySendError::Disconnected(_)) = tx.try_send(frame) {
        WAITING.fetch_sub(1, SeqCst);
        log::warn!("Bluetooth is too slow, message dropped");
    }
}

fn send_loop(rx: Receiver<Vec<u8>>, chr: Arc<BleMutex<BLECharacteristic>>) {
    for frame in rx {
        WAITING.fetch_sub(1, SeqCst);
        let handle = lock(&LINK).as_ref().filter(|l| l.trusted).map(|l| l.handle);
        let Some(handle) = handle else { continue };
        let mtu = unsafe { sys::ble_att_mtu(handle) } as usize;
        if mtu < 23 {
            continue; // the link has just dropped
        }
        'frame: for part in fragments(&frame, (mtu - 3).min(509)) {
            // An error usually means that the radio's buffers are full.
            for _ in 0..200 {
                if chr.lock().notify_with(&part, handle).is_ok() {
                    continue 'frame;
                }
                if !connected() {
                    break 'frame;
                }
                std::thread::sleep(Duration::from_millis(5));
            }
            break; // the app drops a frame with a missing part
        }
    }
}

pub fn start(events: SyncSender<Event>) -> anyhow::Result<SyncSender<Vec<u8>>> {
    let device = BLEDevice::take();
    BLEDevice::set_device_name("Doppio")?;
    device.set_preferred_mtu(512)?;
    device
        .security()
        .set_auth(AuthReq::Bond | AuthReq::Sc)
        .set_io_cap(SecurityIOCap::NoInputNoOutput)
        .resolve_rpa();
    *lock(&TRUSTED) = stored_bonds();

    let server = device.get_server();
    server.on_connect(|_, desc| {
        *lock(&LINK) = Some(Link { handle: desc.conn_handle(), since: now(), trusted: false, rx: Default::default() });
    });
    let gone = events.clone();
    server.on_disconnect(move |_, _| {
        *lock(&LINK) = None;
        let _ = gone.send(Event::Disconnected);
    });
    server.on_authentication_complete(|server, desc, result| {
        let peer: sys::ble_addr_t = desc.id_address().into();
        if result.is_ok() && admit(desc.conn_handle(), peer) {
            log::info!("Phone connected");
            return;
        }
        log::info!("Phone refused: press PAIR first");
        if result.is_ok() {
            unsafe { sys::ble_gap_unpair(&peer) };
        }
        let _ = server.disconnect(desc.conn_handle());
    });

    let service = server.create_service(SERVICE);
    let command = service.lock().create_characteristic(
        COMMAND,
        NimbleProperties::WRITE | NimbleProperties::WRITE_NO_RSP | NimbleProperties::WRITE_ENC,
    );
    command.lock().on_write(move |args| {
        let handle = args.desc().conn_handle();
        let frame = match lock(&LINK).as_mut() {
            Some(l) if l.handle == handle && l.trusted => l.rx.add(args.recv_data()),
            _ => return args.reject(),
        };
        if let Some(frame) = frame {
            let _ = events.send(Event::Frame(frame));
        }
    });
    let event = service.lock().create_characteristic(
        EVENT,
        NimbleProperties::READ | NimbleProperties::READ_ENC | NimbleProperties::NOTIFY,
    );
    event.lock().set_value(&[doppio_core::PROTOCOL]);

    let (tx, rx) = sync_channel(OUT_QUEUE);
    std::thread::Builder::new().stack_size(6144).spawn(move || send_loop(rx, event))?;

    let advertising = device.get_advertising();
    advertising.lock().set_data(BLEAdvertisementData::new().name("Doppio").add_service_uuid(SERVICE))?;
    advertising.lock().start()?;
    Ok(tx)
}
