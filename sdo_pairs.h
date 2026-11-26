/* Logical SDO request/response pairs shared by the C++ and Rust generators. */
#ifndef DBCC_SDO_PAIRS_H
#define DBCC_SDO_PAIRS_H

#include "can.h"
#include <string.h>

static const char *sdo_pair_key(const can_msg_t *msg)
{
	if (!strncmp(msg->name, "SDO_MASTER_", 11)) return msg->name + 11;
	if (!strncmp(msg->name, "SDO_SLAVE_", 10)) return msg->name + 10;
	return NULL;
}

static can_msg_t *sdo_pair_response(const dbc_t *dbc, const can_msg_t *master)
{
	const char *key = sdo_pair_key(master);
	if (!key) return (can_msg_t *)master; /* Legacy same-ID layouts. */
	for (size_t i = 0; i < dbc->message_count; ++i) {
		can_msg_t *m = dbc->messages[i];
		if (!strncmp(m->name, "SDO_SLAVE_", 10) && !strcmp(m->name + 10, key))
			return m;
	}
	return NULL;
}

/* Only board-level pairs exposing flash_quiet participate in the mask.
 * The protocol assigns bits in ascending master CAN-ID order. */
static bool sdo_is_quiet_board(const can_msg_t *msg)
{
	if (strncmp(msg->name, "SDO_MASTER_", 11) || !strcmp(msg->name, "SDO_MASTER_ALL"))
		return false;
	for (size_t i = 0; i < msg->signal_count; ++i)
		if (!strcmp(msg->sigs[i]->name, "flash_quiet")) return true;
	return false;
}

static size_t sdo_quiet_bit(const dbc_t *dbc, const can_msg_t *msg)
{
	size_t bit = 0;
	for (size_t i = 0; i < dbc->message_count; ++i)
		if (sdo_is_quiet_board(dbc->messages[i]) && dbc->messages[i]->id < msg->id)
			++bit;
	return bit;
}

static bool sdo_same_values(const val_list_t *a, const val_list_t *b)
{
	if (!a || !b) return a == b;
	if (a->is_val_table_reference != b->is_val_table_reference ||
	    a->val_list_item_count != b->val_list_item_count) return false;
	if ((a->val_table_name == NULL) != (b->val_table_name == NULL)) return false;
	if (a->val_table_name && strcmp(a->val_table_name, b->val_table_name)) return false;
	for (size_t i = 0; i < a->val_list_item_count; ++i)
		if (a->val_list_items[i]->value != b->val_list_items[i]->value ||
		    strcmp(a->val_list_items[i]->name, b->val_list_items[i]->name)) return false;
	return true;
}

static bool sdo_same_layout(const can_msg_t *a, const can_msg_t *b)
{
	if (a->dlc != b->dlc || a->signal_count != b->signal_count) return false;
	for (size_t i = 0; i < a->signal_count; ++i) {
		const signal_t *x = a->sigs[i], *y = b->sigs[i];
		if (strcmp(x->name, y->name) || x->start_bit != y->start_bit ||
		    x->bit_length != y->bit_length || x->endianess != y->endianess ||
		    x->is_signed != y->is_signed || x->sigval != y->sigval ||
		    x->scaling != y->scaling || x->offset != y->offset ||
		    x->minimum != y->minimum || x->maximum != y->maximum ||
		    strcmp(x->units ? x->units : "", y->units ? y->units : "") ||
		    x->is_multiplexor != y->is_multiplexor ||
		    x->is_multiplexed != y->is_multiplexed || x->switchval != y->switchval ||
		    !sdo_same_values(x->val_list, y->val_list)) return false;
	}
	return true;
}

static bool sdo_validate_pairs(const dbc_t *dbc)
{
	for (size_t i = 0; i < dbc->message_count; ++i) {
		can_msg_t *m = dbc->messages[i];
		const char *key = sdo_pair_key(m);
		if (!key) continue;
		if (!*key || (!strcmp(key, "ALL") && strncmp(m->name, "SDO_MASTER_", 11))) return false;
		if (sdo_is_quiet_board(m) && sdo_quiet_bit(dbc, m) >= 32) return false;
		for (size_t j = 0; j < dbc->message_count; ++j) {
			if (j == i) continue;
			can_msg_t *n = dbc->messages[j];
			if (n->id == m->id || !strcmp(n->name, m->name)) return false;
		}
		if (!strcmp(key, "ALL")) {
			bool found = false;
			for (size_t j = 0; j < m->signal_count; ++j) {
				const signal_t *sig = m->sigs[j];
				if (!strcmp(sig->name, "flash_quiet_mask") && sig->is_multiplexed &&
				    sig->switchval == 1 && sig->start_bit == 24 && sig->bit_length == 32 &&
				    sig->endianess == endianess_intel_e && !sig->is_signed &&
				    sig->scaling == 1.0 && sig->offset == 0.0) found = true;
			}
			if (!found || m->dlc != 7) return false;
			continue;
		}
		if (!strncmp(m->name, "SDO_MASTER_", 11)) {
			can_msg_t *slave = sdo_pair_response(dbc, m);
			if (!slave || !sdo_same_layout(m, slave)) return false;
		} else {
			bool found = false;
			for (size_t j = 0; j < dbc->message_count; ++j) {
				can_msg_t *n = dbc->messages[j];
				if (!strncmp(n->name, "SDO_MASTER_", 11) && !strcmp(n->name + 11, key)) found = true;
			}
			if (!found) return false;
		}
	}
	return true;
}
#endif
