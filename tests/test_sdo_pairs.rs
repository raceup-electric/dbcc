#[allow(dead_code)]
#[path = "../out/test_sdo_pairs/sdo_pairs.rs"]
mod dbc;
use std::sync::Mutex;
static LAST: Mutex<(u32, u64)> = Mutex::new((0, 0));
fn tx(id: u32, _: u8, payload: u64) -> bool { *LAST.lock().unwrap() = (id, payload); true }
fn quiet() -> Option<u8> { Some(1) }
#[test]
fn broadcast_and_distinct_request_response_ids() {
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
}
