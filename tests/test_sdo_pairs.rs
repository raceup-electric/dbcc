#[allow(dead_code)]
#[path = "../.build/test_sdo_pairs/sdo_pairs.rs"]
mod dbc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;
static FRAMES: Mutex<Vec<(u32, u64)>> = Mutex::new(Vec::new());
static WRITES: AtomicUsize = AtomicUsize::new(0);
fn tx(id: u32, dlc: u8, payload: u64) -> bool {
    assert_eq!(dlc, 7);
    FRAMES.lock().unwrap().push((id, payload));
    true
}
fn take_frames() -> Vec<(u32, u64)> {
    std::mem::take(&mut *FRAMES.lock().unwrap())
}

fn read_hash() -> Option<u32> {
    Some(0x1234_5678)
}

fn read_float() -> Option<f32> {
    Some(12.5)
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
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (490, 0x7e000102));
    let mut slave = dbc::TcuSdoSlave::new();
    slave.set_tx_callback(tx);
    slave.set_flash_quiet_reader(quiet);
    assert!(slave.process(491, 0x101));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x01000180));
    assert!(!slave.process(492, 0x101));

    assert!(master.set_tcu_scaled_value(0.816));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (491, 0x52000202));
    assert!(master.set_tcu_signed_value(-0.125));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (491, 0xff000302));
    assert!(!master.set_tcu_flash_quiet(2));
    assert!(!master.set_tcu_scaled_value(1.01));

    assert!(slave.process(491, 0x01000202));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x000002fe));
    slave.set_scaled_value_writer(write_scaled);
    assert!(slave.process(491, 0x00000202));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x000002fd));
    assert!(slave.process(491, 0x01000202));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x01000280));
    assert!(slave.process(491, 0x64000202));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x64000280));
    assert!(slave.process(491, 0x65000202));
    assert_eq!(*FRAMES.lock().unwrap().last().unwrap(), (492, 0x000002fd));
    assert_eq!(WRITES.load(Ordering::Relaxed), 2);

    master.set_expected_tcu_hash(0x1234_5678);
    slave.set_dbc_hash_reader(read_hash);
    slave.set_float_value_reader(read_float);
    take_frames();
    assert!(master.get_all_mess());
    let mut requests = take_frames();
    requests.sort_unstable();
    assert_eq!(requests, [(491, 0x03), (495, 0x03)]);
    assert!(master.request_all_tcu());
    assert_eq!(take_frames(), [(491, 0x03)]);

    assert!(slave.process(491, 0x03));
    let responses = take_frames();
    assert_eq!(responses.len(), dbc::TcuVar::ALL.len());
    for ((id, payload), variable) in responses.into_iter().zip(dbc::TcuVar::ALL) {
        assert_eq!(id, 492);
        assert_eq!((payload >> 8) & 0x3ff, u64::from(*variable as u16));
        master.process(id, payload);
    }
    assert!(master.tcu_hash_verified());
    assert_eq!(master.get_tcu_float_value(), Some(12.5));
    assert_eq!(master.take_tcu_float_value(), Some(12.5));
    assert_eq!(master.take_tcu_float_value(), None);
}
