#include "sdodps_master.hpp"
#include "sdodps_slave_tcu.hpp"
#include <cassert>
#include <cstdint>
static std::uint32_t frame_id; static std::uint64_t frame_data;
static bool tx(std::uint32_t id, std::uint8_t, std::uint64_t data) { frame_id=id; frame_data=data; return true; }
static bool read_quiet(std::uint8_t *value) { *value=1; return true; }
int main() {
 static_assert(sdodps::FLASH_QUIET_TCU == 1u);
 static_assert(sdodps::FLASH_QUIET_AUX == 2u);
 sdodps::Master m; m.set_tx_callback(tx);
 assert(m.set_flash_quiet_mask(0x7e)); assert(frame_id==490); assert(frame_data==0x7e000102ULL);
 sdodps::SlaveTcu::set_tx_callback(tx); sdodps::SlaveTcu::set_flash_quiet_reader(read_quiet);
 assert(sdodps::SlaveTcu::process(491,0x101)); assert(frame_id==492); assert(frame_data==0x01000180ULL);
 assert(!sdodps::SlaveTcu::process(492,0x101));
}
