//! USB HID and serial through TinyUSB. The device can be replaced by another one at any time.
use doppio_core::{MAX_REPORT, Usb, profile::Profile};
use esp_idf_svc::sys::{self, esp, tinyusb as t};
use std::ffi::{CString, c_char, c_void};
use std::sync::atomic::{AtomicBool, AtomicU8, Ordering::SeqCst};
use std::sync::mpsc::SyncSender;
use std::sync::{Arc, Mutex, OnceLock};

/// Interface and bytes of a report the host sent.
pub type FromHost = (u8, Vec<u8>);

static STATE: AtomicU8 = AtomicU8::new(Usb::Detached as u8);
/// The current device is a serial port.
static SERIAL: AtomicBool = AtomicBool::new(false);
static FROM_HOST: OnceLock<SyncSender<FromHost>> = OnceLock::new();
static DEVICE: Mutex<Option<Device>> = Mutex::new(None);

/// TinyUSB keeps pointers into this while the device is attached.
struct Device {
    profile: Arc<Profile>,
    device: Vec<u8>,
    config: Vec<u8>,
    _strings: Vec<CString>,
    pointers: Vec<*const c_char>,
}
// The pointers are to memory that `_strings` owns.
unsafe impl Send for Device {}

pub fn init(from_host: SyncSender<FromHost>) {
    let _ = FROM_HOST.set(from_host);
}

pub fn state() -> Usb {
    match STATE.load(SeqCst) {
        s if s == Usb::Configured as u8 => Usb::Configured,
        s if s == Usb::Suspended as u8 => Usb::Suspended,
        s if s == Usb::Attached as u8 => Usb::Attached,
        _ => Usb::Detached,
    }
}

/// TinyUSB's string support is limited to 31 ASCII characters.
fn text(s: &str) -> CString {
    let ascii: String = s.chars().take(31).map(|c| if (' '..='~').contains(&c) { c } else { '?' }).collect();
    CString::new(ascii).unwrap_or_default()
}

/// Unplugs the current device, if any, and plugs in one that matches `profile`.
pub fn restart(profile: Arc<Profile>) -> Result<(), sys::EspError> {
    let running = DEVICE.lock().unwrap().is_some();
    if running {
        esp!(unsafe { t::tinyusb_driver_uninstall() })?;
        // Long enough for every host to notice that the old device is gone.
        std::thread::sleep(std::time::Duration::from_millis(200));
    }
    STATE.store(Usb::Attached as u8, SeqCst);
    SERIAL.store(profile.is_serial(), SeqCst);

    let strings: Vec<CString> = profile.text.iter().map(|s| text(s)).collect();
    let mut pointers = vec![c"\x09\x04".as_ptr().cast::<c_char>()]; // US English
    pointers.extend(strings.iter().map(|s| s.as_ptr().cast::<c_char>()));
    let mut slot = DEVICE.lock().unwrap();
    let d = slot.insert(Device {
        device: profile.device_descriptor(),
        config: profile.config_descriptor(),
        profile,
        _strings: strings,
        pointers,
    });

    let mut c: t::tinyusb_config_t = unsafe { std::mem::zeroed() };
    c.port = t::tinyusb_port_t_TINYUSB_PORT_FULL_SPEED_0;
    c.task.size = 4096;
    c.task.priority = 5;
    c.task.xCoreID = 1;
    c.descriptor.device = d.device.as_ptr().cast();
    c.descriptor.full_speed_config = d.config.as_ptr();
    c.descriptor.string = d.pointers.as_mut_ptr().cast();
    c.descriptor.string_count = d.pointers.len() as _;
    c.event_cb = Some(on_event);
    drop(slot); // the host asks for descriptors as soon as the driver runs
    esp!(unsafe { t::tinyusb_driver_install(&c) })
}

pub fn ready(face: u8) -> bool {
    if SERIAL.load(SeqCst) {
        // With no program listening, TinyUSB drops old bytes, so nothing piles up here.
        return unsafe { !t::tud_cdc_n_connected(0) || t::tud_cdc_n_write_available(0) >= MAX_REPORT as u32 };
    }
    unsafe { t::tud_hid_n_ready(face) }
}

/// `report` starts with its report ID, if the interface uses IDs.
pub fn send(face: u8, report: &[u8]) -> bool {
    if SERIAL.load(SeqCst) {
        let sent = unsafe { t::tud_cdc_n_write(0, report.as_ptr().cast(), report.len() as u32) };
        unsafe { t::tud_cdc_n_write_flush(0) };
        return sent > 0;
    }
    unsafe { t::tud_hid_n_report(face, 0, report.as_ptr().cast(), report.len() as u16) }
}

/// Passes on what the host wrote to the serial port. Call often.
pub fn poll() {
    if !SERIAL.load(SeqCst) || state() != Usb::Configured {
        return;
    }
    let mut bytes = [0u8; MAX_REPORT];
    let n = unsafe { t::tud_cdc_n_read(0, bytes.as_mut_ptr().cast(), bytes.len() as u32) } as usize;
    if let (1.., Some(tx)) = (n, FROM_HOST.get()) {
        let _ = tx.try_send((0, bytes[..n].to_vec()));
    }
}

unsafe extern "C" fn on_event(event: *mut t::tinyusb_event_t, _: *mut c_void) {
    #[allow(non_upper_case_globals)]
    let state = match unsafe { (*event).id } {
        t::tinyusb_event_id_t_TINYUSB_EVENT_ATTACHED | t::tinyusb_event_id_t_TINYUSB_EVENT_RESUMED => {
            if unsafe { t::tud_mounted() } { Usb::Configured } else { Usb::Attached }
        }
        t::tinyusb_event_id_t_TINYUSB_EVENT_SUSPENDED => Usb::Suspended,
        _ => Usb::Attached,
    };
    STATE.store(state as u8, SeqCst);
}

// ---- Functions TinyUSB calls ----

#[unsafe(no_mangle)]
extern "C" fn tud_hid_descriptor_report_cb(face: u8) -> *const u8 {
    let device = DEVICE.lock().unwrap();
    let face = device.as_ref().and_then(|d| d.profile.faces.get(face as usize));
    face.map_or(std::ptr::null(), |f| f.descriptor.as_ptr())
}

#[unsafe(no_mangle)]
extern "C" fn tud_hid_get_report_cb(_face: u8, _id: u8, _kind: u32, _buffer: *mut u8, _len: u16) -> u16 {
    0 // refused
}

#[unsafe(no_mangle)]
unsafe extern "C" fn tud_hid_set_report_cb(face: u8, id: u8, kind: u32, buffer: *const u8, len: u16) {
    if kind == t::hid_report_type_t_HID_REPORT_TYPE_FEATURE as u32 || (buffer.is_null() && len > 0) {
        return;
    }
    let body = if len == 0 { &[][..] } else { unsafe { std::slice::from_raw_parts(buffer, len as usize) } };
    // On the control endpoint TinyUSB takes the ID off; the app expects it in front.
    let mut report = Vec::with_capacity(body.len() + 1);
    report.extend((id != 0).then_some(id));
    report.extend_from_slice(body);
    if let Some(tx) = FROM_HOST.get() {
        let _ = tx.try_send((face, report)); // never make the USB task wait
    }
}
