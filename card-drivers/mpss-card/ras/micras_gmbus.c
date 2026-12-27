// SPDX-License-Identifier: GPL-2.0
/*
 * Read-only access to the card's SMC over the DBOX GMBUS I2C controller.
 *
 * Intel's 2.6.38 card kernel had this in drivers/gpu/drm/i915/intel_i2c.c
 * (gmbus_i2c_read); same register sequence, without the i2c core.
 * Error codes match gm_err() in micras_knc.c.
 */
#include <linux/delay.h>
#include <linux/kernel.h>
#include <linux/mutex.h>
#include "micras.h"

#define GMBUS0			0x5100
#define   GMBUS_HOLD_EXT	(1U << 7)	/* rate bits 9:8 = 0: 100 kHz */
#define GMBUS1			0x5104
#define   GMBUS_SW_CLR_INT	(1U << 31)
#define   GMBUS_SW_RDY		(1U << 30)
#define   GMBUS_ENT		(1U << 29)
#define   GMBUS_CYCLE_WAIT	(1U << 25)
#define   GMBUS_CYCLE_INDEX	(2U << 25)
#define   GMBUS_CYCLE_STOP	(4U << 25)
#define GMBUS2			0x5108
#define   GMBUS_INUSE		(1U << 15)
#define   GMBUS_STALL_TIMEOUT	(1U << 13)
#define   GMBUS_HW_RDY		(1U << 11)
#define   GMBUS_SATOER		(1U << 10)
#define   GMBUS_ACTIVE		(1U << 9)
#define GMBUS3			0x510c
#define GMBUS5			0x5120

#define ERR_TIMEOUT		-1
#define ERR_ACK			-2
#define ERR_INVALID_CMD		-4

static DEFINE_MUTEX(gmbus_lock);

static u32 rd(u32 reg)		{ return mr_dbox_rl(0, reg); }
static void wr(u32 reg, u32 v)	{ mr_dbox_wl(0, reg, v); }

/* Recovers DBOX access after a clock ratio change (HSD 4118169) */
static void dbox_dummy_reads(void)
{
	rd(0x600);
	rd(0x2440);
}

static int wait_hw_rdy(void)
{
	int i;

	for (i = 0; i < 400; i++) {		/* ~40 ms */
		u32 v;

		if (i == 399)
			dbox_dummy_reads();
		v = rd(GMBUS2);
		if (v & (GMBUS_STALL_TIMEOUT | GMBUS_SATOER))
			return ERR_ACK;
		if (v & GMBUS_HW_RDY)
			return 0;
		usleep_range(75, 125);
	}
	return ERR_TIMEOUT;
}

static int wait_clear(u32 bit, int ms)
{
	int i;

	for (i = 0; i < ms * 5; i++) {
		if (!(rd(GMBUS2) & bit))
			return 0;
		usleep_range(200, 300);
	}
	return ERR_TIMEOUT;
}

int gmbus_i2c_read(uint8_t port, uint8_t tgt, uint8_t index, uint8_t *buf, uint16_t len)
{
	uint8_t *p = buf;
	int left = len, ret, i;
	u32 v;

	if (!buf || len < 4 || len > 511 || !port || port > 3)
		return -EINVAL;

	mutex_lock(&gmbus_lock);
	wr(GMBUS0, port | GMBUS_HOLD_EXT);
	wr(GMBUS5, 0);
	/* Reading INUSE as 0 also takes the hardware mutex */
	ret = wait_clear(GMBUS_INUSE, 100);
	if (ret)
		goto out;

	wr(GMBUS1, GMBUS_SW_CLR_INT);
	wr(GMBUS1, 0);
	wr(GMBUS1, GMBUS_SW_RDY | GMBUS_ENT | GMBUS_CYCLE_INDEX | GMBUS_CYCLE_WAIT |
		   (u32)len << 16 | (u32)index << 8 | (u32)tgt << 1 | 1);
	while (left > 0) {
		ret = wait_hw_rdy();
		if (ret)
			break;
		v = rd(GMBUS3);
		for (i = 0; i < 4 && left > 0; i++, left--, v >>= 8)
			*p++ = v;
	}
	if (ret) {
		wr(GMBUS1, GMBUS_SW_CLR_INT);
		wr(GMBUS1, 0);
	} else {
		wr(GMBUS1, GMBUS_SW_RDY | GMBUS_CYCLE_STOP);
		if (wait_clear(GMBUS_ACTIVE, 5))
			pr_warn("micras: GMBUS still active after stop\n");
	}
	wr(GMBUS0, 0);
	dbox_dummy_reads();
	wr(GMBUS2, GMBUS_INUSE);		/* release the hardware mutex */
out:
	mutex_unlock(&gmbus_lock);
	if (ret)
		return ret;
	v = *(u32 *)buf;
	return v == 0xe0e0e0e0 || v == 0xe0e0e0e2 ? ERR_INVALID_CMD : len;
}

/* This port only monitors: nothing may change the SMC's settings */
int gmbus_i2c_write(uint8_t port, uint8_t tgt, uint8_t index, uint8_t *buf, uint16_t len)
{
	return -EPERM;
}
