#include "sdodps_master.hpp"
#include "sdodps_slave_tcu.hpp"

#include <cassert>
#include <cstdint>

static std::uint32_t frame_id;
static std::uint64_t frame_data;
static unsigned writes;

static bool tx(std::uint32_t id, std::uint8_t dlc, std::uint64_t data) {
	assert(dlc == 7u);
	frame_id = id;
	frame_data = data;
	return true;
}

static bool read_quiet(std::uint8_t *value) {
	*value = 1u;
	return true;
}

static bool read_hash(std::uint32_t *value) {
	*value = 0x12345678u;
	return true;
}

static bool read_float(float *value) {
	*value = 12.5f;
	return true;
}

static bool write_scaled(float) {
	++writes;
	return true;
}

int main() {
	static_assert(sdodps::FLASH_QUIET_TCU == 1u);
	static_assert(sdodps::FLASH_QUIET_AUX == 2u);
	sdodps::Master master;
	master.set_tx_callback(tx);
	assert(master.set_flash_quiet_mask(0x7eu));
	assert(frame_id == 490u && frame_data == 0x7e000102ULL);

	using Slave = sdodps::SlaveTcu;
	Slave::set_tx_callback(tx);
	Slave::set_flash_quiet_reader(read_quiet);
	assert(Slave::process(491u, 0x101u));
	assert(frame_id == 492u && frame_data == 0x01000180ULL);
	assert(!Slave::process(492u, 0x101u));
	assert(!Slave::process(491u, 0x03u));

	assert(master.set_tcu_scaled_value(0.816f));
	assert(frame_id == 491u && frame_data == 0x52000202ULL);
	assert(master.set_tcu_signed_value(-0.125f));
	assert(frame_id == 491u && frame_data == 0xff000302ULL);
	assert(!master.set_tcu_flash_quiet(2u));
	assert(!master.set_tcu_scaled_value(1.01f));

	assert(Slave::process(491u, 0x01000202ULL));
	assert(frame_id == 492u && frame_data == 0x000002feULL);
	Slave::set_scaled_value_writer(write_scaled);
	assert(Slave::process(491u, 0x00000202ULL));
	assert(frame_id == 492u && frame_data == 0x000002fdULL);
	assert(Slave::process(491u, 0x01000202ULL));
	assert(frame_id == 492u && frame_data == 0x01000280ULL);
	assert(Slave::process(491u, 0x64000202ULL));
	assert(frame_id == 492u && frame_data == 0x64000280ULL);
	assert(Slave::process(491u, 0x65000202ULL));
	assert(frame_id == 492u && frame_data == 0x000002fdULL);
	assert(writes == 2u);

	master.set_expected_tcu_hash(0x12345678u);
	Slave::set_dbc_hash_reader(read_hash);
	Slave::set_float_value_reader(read_float);
	assert(!master.request_tcu(sdodps::TcuVar::float_value));
	assert(master.request_tcu(sdodps::TcuVar::dbc_hash));
	assert(Slave::process(frame_id, frame_data));
	assert(master.process(frame_id, frame_data));
	std::uint32_t hash{};
	assert(master.take_tcu_dbc_hash(&hash));
	assert(hash == 0x12345678u && master.tcu_hash_verified());
	assert(master.request_tcu(sdodps::TcuVar::float_value));
	assert(Slave::process(frame_id, frame_data));
	assert(master.process(frame_id, frame_data));
	float value{};
	assert(master.take_tcu_float_value(&value));
	assert(value == 12.5f);
}
