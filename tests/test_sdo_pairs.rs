#[allow(dead_code)]
#[path = "../out/test_sdo_pairs/sdo_pairs.rs"]
mod dbc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;
static LAST: Mutex<(u32, u64)> = Mutex::new((0, 0));
static WRITES: AtomicUsize = AtomicUsize::new(0);
fn tx(id: u32, dlc: u8, payload: u64) -> bool {
    assert_eq!(dlc, 7);
    *LAST.lock().unwrap() = (id, payload);
    true
}
fn quiet() -> Option<u8> {
    Some(1)
}
fn write_scaled(_: f32) -> bool {
    WRITES.fetch_add(1, Ordering::Relaxed);
    true
}

#[test]
fn broadcast_and_split_id_reads_and_writes() {
    assert_eq!(dbc::FLASH_QUIET_TCU, 1);
    assert_eq!(dbc::FLASH_QUIET_AUX, 2);
    let mut master = dbc::SdoMaster::new();
    master.set_tx_callback(tx);
    assert!(master.set_flash_quiet_mask(0x7e));
    assert_eq!(*LAST.lock().unwrap(), (490, 0x7e000102));
    let mut slave = dbc::TcuSdoSlave::new();
    slave.set_tx_callback(tx);
    slave.set_flash_quiet_reader(quiet);
    assert!(slave.process(491, 0x101));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x01000180));
    assert!(!slave.process(492, 0x101));

    assert!(master.set_tcu_scaled_value(0.816));
    assert_eq!(*LAST.lock().unwrap(), (491, 0x52000202));
    assert!(master.set_tcu_signed_value(-0.125));
    assert_eq!(*LAST.lock().unwrap(), (491, 0xff000302));
    assert!(!master.set_tcu_flash_quiet(2));
    assert!(!master.set_tcu_scaled_value(1.01));

    assert!(slave.process(491, 0x01000202));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x000002fe));
    slave.set_scaled_value_writer(write_scaled);
    assert!(slave.process(491, 0x00000202));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x000002fd));
    assert!(slave.process(491, 0x01000202));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x01000280));
    assert!(slave.process(491, 0x64000202));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x64000280));
    assert!(slave.process(491, 0x65000202));
    assert_eq!(*LAST.lock().unwrap(), (492, 0x000002fd));
    assert_eq!(WRITES.load(Ordering::Relaxed), 2);
}
