/* @copyright SUBLEQ LTD. (2025)
 * @license MIT */
#ifndef _2SDODPS_H
#define _2SDODPS_H

#ifdef __cplusplus
extern "C" {
#endif

#include "can.h"

/* Logical SDO request/response pairs shared by the C++ and Rust generators. */
const char *sdo_pair_key(const can_msg_t *msg);
const can_msg_t *sdo_pair_response(const dbc_t *dbc, const can_msg_t *master);
bool sdo_is_quiet_board(const can_msg_t *msg);
size_t sdo_quiet_bit(const dbc_t *dbc, const can_msg_t *msg);
bool sdo_validate_pairs(const dbc_t *dbc);
bool sdo_write_bounds(const signal_t *sig, double *minimum, double *maximum);

int dbc2sdodps(dbc_t *dbc, const char *dbc_file, const char *outdir);

#ifdef __cplusplus
}
#endif

#endif
