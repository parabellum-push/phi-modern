// SPDX-License-Identifier: GPL-2.0
/*
 * Parts of Intel's RAS module that are not ported: core and uncore machine
 * check handling and the EEPROM error log.  Monitoring does not need them.
 */
#include <linux/kernel.h>
#include "micras.h"

int mcc_init(void) { return 0; }
int mcc_exit(void) { return 0; }
void mcc_sync(void) { }
void mcc_flt_parm(uint8_t *p) { }
int mcu_init(void) { return 0; }
int mcu_exit(void) { return 0; }
int ee_init(void) { return 0; }
int ee_exit(void) { return 0; }
int ee_printk(char *fmt, ...) { return 0; }
