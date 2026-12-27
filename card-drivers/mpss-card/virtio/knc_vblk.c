// SPDX-License-Identifier: GPL-2.0
/*
 * Card side of the MPSS virtio block device, written fresh for Linux 7.x
 * blk-mq (the MPSS 3.8 mic_virtblk.c used the pre-3.x request_fn API and
 * reached into virtio_ring internals).
 *
 * The host (mpss host/vhost/mic_blk.c) backs the disk with the file written to
 * /sys/class/mic/micN/virtblk_file.  Shared state lives in host memory at
 * virtio_addr (struct vb_shared): features, blk_config and the addresses of a
 * legacy split vring that we allocate in card memory.  The host reads the ring
 * through its BAR0 aperture, so ring and buffers use card physical addresses.
 * We ring host doorbell 2 (SBOX SDBIC2) after queueing; the host answers on
 * SBOX ICR index 3 (VIRTIO_SBOX_INT_IDX).
 *
 * Request layout the host insists on: desc 0 = 16-byte virtio_blk_outhdr,
 * data segments, last desc = 1-byte status (device-writable).
 */
#include <linux/blk-mq.h>
#include <linux/blkdev.h>
#include <linux/interrupt.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/scatterlist.h>
#include <linux/virtio_blk.h>
#include <linux/virtio_ring.h>
#include <asm/mic/mic_common.h>
#include <asm/knc.h>

#define VBLK_RING_NUM	128
#define VBLK_ALIGN	PAGE_SIZE
#define VBLK_MAX_SEGS	30			/* + hdr + status = 32 descs */
#define VBLK_DEPTH	(VBLK_RING_NUM / (VBLK_MAX_SEGS + 2))
#define KNC_SDBIC2	0xCC98
#define KNC_DBREQ	0x80000000u

/* host's struct vb_shared (include/mic/mic_virtio.h, 64-bit layout) */
struct knc_vb_shared {
	u32 host_features;
	u32 client_features;
	u8  update;
	u8  pad[7];
	struct {			/* struct vring as seen by the host */
		u32 num;
		u32 pad;
		u64 desc, avail, used;
	} vring;
	struct virtio_blk_config blk_config;
};

struct vblk_req {
	struct virtio_blk_outhdr hdr;
	u8 status;
	int head, ndesc;
	struct scatterlist sg[VBLK_MAX_SEGS];
};

struct knc_vblk {
	struct knc_vb_shared __iomem *sh;
	void __iomem *sbox;
	struct vring vr;
	void *ring_mem;
	size_t ring_size;
	spinlock_t lock;
	u16 free_head, num_free, last_used;
	struct request *owner[VBLK_RING_NUM];	/* by head descriptor */
	struct blk_mq_tag_set tag_set;
	struct gendisk *disk;
	int irq, major;
	u64 capacity;
};

static long virtio_addr;
module_param(virtio_addr, long, 0444);
MODULE_PARM_DESC(virtio_addr, "card-visible address of the host's struct vb_shared");

static struct knc_vblk *vb;

static void vblk_kick(struct knc_vblk *v)
{
	void __iomem *db = v->sbox + KNC_SDBIC2;

	writel(readl(db) | KNC_DBREQ, db);
}

/* chain n descriptors from the free list; caller holds lock */
static int vblk_add(struct knc_vblk *v, struct vblk_req *vr, int nseg,
		    bool write)
{
	int n = nseg + 2, i, head, d, prev = -1;

	if (v->num_free < n)
		return -ENOSPC;
	head = d = v->free_head;
	for (i = 0; i < n; i++) {
		struct vring_desc *desc = &v->vr.desc[d];

		if (i == 0) {
			desc->addr = virt_to_phys(&vr->hdr);
			desc->len = sizeof(vr->hdr);
			desc->flags = VRING_DESC_F_NEXT;
		} else if (i == n - 1) {
			desc->addr = virt_to_phys(&vr->status);
			desc->len = 1;
			desc->flags = VRING_DESC_F_WRITE;
		} else {
			desc->addr = sg_phys(&vr->sg[i - 1]);
			desc->len = vr->sg[i - 1].length;
			desc->flags = VRING_DESC_F_NEXT | (write ? 0 : VRING_DESC_F_WRITE);
		}
		prev = d;
		d = desc->next;
	}
	v->vr.desc[prev].next = 0;
	v->free_head = d;
	v->num_free -= n;
	vr->head = head;
	vr->ndesc = n;

	v->vr.avail->ring[v->vr.avail->idx % v->vr.num] = head;
	wmb();				/* ring entry before index */
	v->vr.avail->idx++;
	return 0;
}

static void vblk_free_chain(struct knc_vblk *v, struct vblk_req *vr)
{
	int i, d = vr->head;

	for (i = 0; i < vr->ndesc - 1; i++)
		d = v->vr.desc[d].next;
	v->vr.desc[d].next = v->free_head;
	v->free_head = vr->head;
	v->num_free += vr->ndesc;
}

static blk_status_t vblk_queue_rq(struct blk_mq_hw_ctx *hctx,
				  const struct blk_mq_queue_data *bd)
{
	struct knc_vblk *v = hctx->queue->queuedata;
	struct request *rq = bd->rq;
	struct vblk_req *vr = blk_mq_rq_to_pdu(rq);
	bool write = false;
	unsigned long flags;
	int nseg = 0, err;

	switch (req_op(rq)) {
	case REQ_OP_READ:
		vr->hdr.type = VIRTIO_BLK_T_IN;
		break;
	case REQ_OP_WRITE:
		vr->hdr.type = VIRTIO_BLK_T_OUT;
		write = true;
		break;
	case REQ_OP_FLUSH:	/* host offers no flush; writes go straight to its file */
		blk_mq_start_request(rq);
		blk_mq_end_request(rq, BLK_STS_OK);
		return BLK_STS_OK;
	default:
		return BLK_STS_NOTSUPP;
	}
	vr->hdr.ioprio = 0;
	vr->hdr.sector = blk_rq_pos(rq);
	vr->status = VIRTIO_BLK_S_UNSUPP;
	blk_mq_start_request(rq);
	sg_init_table(vr->sg, VBLK_MAX_SEGS);
	nseg = blk_rq_map_sg(rq, vr->sg);

	spin_lock_irqsave(&v->lock, flags);
	err = vblk_add(v, vr, nseg, write);
	if (!err)
		v->owner[vr->head] = rq;
	spin_unlock_irqrestore(&v->lock, flags);
	if (err)
		return BLK_STS_DEV_RESOURCE;
	vblk_kick(v);
	return BLK_STS_OK;
}

static irqreturn_t vblk_intr(int irq, void *data)
{
	struct knc_vblk *v = data;
	unsigned long flags;
	bool any = false;

	spin_lock_irqsave(&v->lock, flags);
	while (v->last_used != READ_ONCE(v->vr.used->idx)) {
		struct vring_used_elem *e;
		struct request *rq;
		struct vblk_req *vr;

		rmb();			/* index before entry */
		e = &v->vr.used->ring[v->last_used % v->vr.num];
		v->last_used++;
		rq = e->id < v->vr.num ? v->owner[e->id] : NULL;
		if (!rq) {
			pr_warn_ratelimited("knc_vblk: bogus used id %u\n", e->id);
			continue;
		}
		v->owner[e->id] = NULL;
		vr = blk_mq_rq_to_pdu(rq);
		vblk_free_chain(v, vr);
		blk_mq_end_request(rq, vr->status == VIRTIO_BLK_S_OK ?
				   BLK_STS_OK : BLK_STS_IOERR);
		any = true;
	}
	spin_unlock_irqrestore(&v->lock, flags);
	if (any)
		blk_mq_run_hw_queues(v->disk->queue, true);
	return any ? IRQ_HANDLED : IRQ_NONE;
}

static const struct blk_mq_ops vblk_mq_ops = {
	.queue_rq	= vblk_queue_rq,
};

static const struct block_device_operations vblk_fops = {
	.owner		= THIS_MODULE,
};

static int __init knc_vblk_init(void)
{
	struct queue_limits lim = { };
	u32 seg_max, blk_size, feat;
	int i, err;

	if (!virtio_addr) {
		pr_err("knc_vblk: no virtio_addr from host\n");
		return -ENODEV;
	}
	vb = kzalloc(sizeof(*vb), GFP_KERNEL);
	if (!vb)
		return -ENOMEM;
	spin_lock_init(&vb->lock);
	vb->sh = ioremap(virtio_addr, sizeof(*vb->sh));
	vb->sbox = mic_sbox_mmio_va;
	if (!vb->sh || !vb->sbox) {
		err = -ENOMEM;
		goto out_free;
	}
	feat = readl(&vb->sh->host_features);
	vb->capacity = readl(&vb->sh->blk_config.capacity);
	seg_max = (feat & (1u << VIRTIO_BLK_F_SEG_MAX)) ?
		readl(&vb->sh->blk_config.seg_max) : 1;
	blk_size = (feat & (1u << VIRTIO_BLK_F_BLK_SIZE)) ?
		readl(&vb->sh->blk_config.blk_size) : 512;
	pr_info("knc_vblk: host features %#x capacity %llu sectors seg_max %u blk_size %u\n",
		feat, vb->capacity, seg_max, blk_size);
	if (!vb->capacity) {
		pr_info("knc_vblk: host has no virtblk_file set, no disk\n");
		err = -ENODEV;
		goto out_unmap;
	}

	/* legacy split ring in card memory */
	vb->ring_size = PAGE_ALIGN(vring_size(VBLK_RING_NUM, VBLK_ALIGN));
	vb->ring_mem = alloc_pages_exact(vb->ring_size, GFP_KERNEL | __GFP_ZERO);
	if (!vb->ring_mem) {
		err = -ENOMEM;
		goto out_unmap;
	}
	vring_init(&vb->vr, VBLK_RING_NUM, vb->ring_mem, VBLK_ALIGN);
	for (i = 0; i < VBLK_RING_NUM - 1; i++)
		vb->vr.desc[i].next = i + 1;
	vb->num_free = VBLK_RING_NUM;

	vb->irq = get_sbox_irq(VIRTIO_SBOX_INT_IDX);
	err = request_irq(vb->irq, vblk_intr, 0, "knc_vblk", vb);
	if (err)
		goto out_ring;

	writel(feat & ((1u << VIRTIO_BLK_F_SEG_MAX) | (1u << VIRTIO_BLK_F_BLK_SIZE)),
	       &vb->sh->client_features);
	writel(VBLK_RING_NUM, &vb->sh->vring.num);
	writeq(virt_to_phys(vb->vr.desc), &vb->sh->vring.desc);
	writeq(virt_to_phys(vb->vr.avail), &vb->sh->vring.avail);
	writeq(virt_to_phys(vb->vr.used), &vb->sh->vring.used);
	wmb();
	writeb(1, &vb->sh->update);

	vb->tag_set.ops = &vblk_mq_ops;
	vb->tag_set.nr_hw_queues = 1;
	vb->tag_set.queue_depth = VBLK_DEPTH;
	vb->tag_set.numa_node = NUMA_NO_NODE;
	vb->tag_set.cmd_size = sizeof(struct vblk_req);
	vb->tag_set.driver_data = vb;
	err = blk_mq_alloc_tag_set(&vb->tag_set);
	if (err)
		goto out_irq;

	lim.logical_block_size = blk_size;
	lim.max_segments = min_t(u32, seg_max, VBLK_MAX_SEGS);
	lim.max_hw_sectors = 1024;
	vb->disk = blk_mq_alloc_disk(&vb->tag_set, &lim, vb);
	if (IS_ERR(vb->disk)) {
		err = PTR_ERR(vb->disk);
		goto out_tags;
	}
	vb->major = register_blkdev(0, "vda");
	if (vb->major < 0) {
		err = vb->major;
		goto out_disk;
	}
	vb->disk->major = vb->major;
	vb->disk->first_minor = 0;
	vb->disk->minors = 16;
	vb->disk->fops = &vblk_fops;
	vb->disk->private_data = vb;
	strscpy(vb->disk->disk_name, "vda", sizeof(vb->disk->disk_name));
	set_capacity(vb->disk, vb->capacity);
	err = add_disk(vb->disk);
	if (err)
		goto out_blkdev;
	pr_info("knc_vblk: vda %llu MiB\n", vb->capacity >> 11);
	return 0;

out_blkdev:
	unregister_blkdev(vb->major, "vda");
out_disk:
	put_disk(vb->disk);
out_tags:
	blk_mq_free_tag_set(&vb->tag_set);
out_irq:
	writel(0, &vb->sh->vring.num);
	free_irq(vb->irq, vb);
out_ring:
	free_pages_exact(vb->ring_mem, vb->ring_size);
out_unmap:
	iounmap(vb->sh);
out_free:
	kfree(vb);
	return err;
}

static void __exit knc_vblk_exit(void)
{
	del_gendisk(vb->disk);
	put_disk(vb->disk);
	unregister_blkdev(vb->major, "vda");
	blk_mq_free_tag_set(&vb->tag_set);
	writel(0, &vb->sh->vring.num);
	free_irq(vb->irq, vb);
	free_pages_exact(vb->ring_mem, vb->ring_size);
	iounmap(vb->sh);
	kfree(vb);
}

module_init(knc_vblk_init);
module_exit(knc_vblk_exit);
MODULE_DESCRIPTION("Xeon Phi card virtio block (MPSS host file) for Linux 7.x");
MODULE_LICENSE("GPL");
