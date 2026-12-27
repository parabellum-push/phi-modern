/*
 * kcompat.h - shims that let the Intel MPSS 3.8.6 host driver (mic.ko)
 * build on current kernels (tested: Debian 13 6.12, Debian 14 7.3).
 *
 * Force-included into every object by Kbuild (-include).  Only simple
 * renames live here; anything that changes behaviour is fixed in place.
 */
#ifndef _MIC_KCOMPAT_H
#define _MIC_KCOMPAT_H

#include <linux/version.h>
#include <linux/types.h>
#include <linux/string.h>
#include <linux/pci.h>
#include <linux/dma-mapping.h>
#include <linux/timer.h>
#include <linux/mm.h>
#include <linux/etherdevice.h>
#include <linux/proc_fs.h>
#include <linux/nmi.h>

#if LINUX_VERSION_CODE < KERNEL_VERSION(6, 12, 0)
#error "this port targets Linux 6.12 or newer"
#endif

/* --- pci_* DMA wrappers (removed in 5.18) --------------------------- */
#ifndef PCI_DMA_BIDIRECTIONAL
#define PCI_DMA_BIDIRECTIONAL	DMA_BIDIRECTIONAL
#define PCI_DMA_TODEVICE	DMA_TO_DEVICE
#define PCI_DMA_FROMDEVICE	DMA_FROM_DEVICE
#define PCI_DMA_NONE		DMA_NONE
#endif

#define pci_map_single(p, a, s, d)	dma_map_single(&(p)->dev, a, s, (enum dma_data_direction)(d))
#define pci_unmap_single(p, a, s, d)	dma_unmap_single(&(p)->dev, a, s, (enum dma_data_direction)(d))
#define pci_map_page(p, pg, o, s, d)	dma_map_page(&(p)->dev, pg, o, s, (enum dma_data_direction)(d))
#define pci_unmap_page(p, a, s, d)	dma_unmap_page(&(p)->dev, a, s, (enum dma_data_direction)(d))
#define pci_map_sg(p, sg, n, d)		dma_map_sg(&(p)->dev, sg, n, (enum dma_data_direction)(d))
#define pci_unmap_sg(p, sg, n, d)	dma_unmap_sg(&(p)->dev, sg, n, (enum dma_data_direction)(d))
#define pci_dma_mapping_error(p, a)	dma_mapping_error(&(p)->dev, a)
#define pci_dma_sync_single_for_cpu(p, a, s, d) \
	dma_sync_single_for_cpu(&(p)->dev, a, s, (enum dma_data_direction)(d))
#define pci_dma_sync_single_for_device(p, a, s, d) \
	dma_sync_single_for_device(&(p)->dev, a, s, (enum dma_data_direction)(d))
#define pci_set_dma_mask(p, m)		dma_set_mask(&(p)->dev, m)
#define pci_set_consistent_dma_mask(p, m) dma_set_coherent_mask(&(p)->dev, m)
#define pci_alloc_consistent(p, s, h)	dma_alloc_coherent(&(p)->dev, s, h, GFP_ATOMIC)
#define pci_free_consistent(p, s, v, h)	dma_free_coherent(&(p)->dev, s, v, h)

/* --- misc renames ---------------------------------------------------- */
#define PDE_DATA(inode)			pde_data(inode)
#define random_ether_addr(a)		eth_random_addr(a)
#define ioremap_nocache(a, s)		ioremap(a, s)
#define page_cache_release(p)		put_page(p)
#define ACCESS_ONCE(x)			READ_ONCE(x)
#define read_barrier_depends()		do { } while (0)
#define smp_read_barrier_depends()	do { } while (0)
#define wait_queue_t			wait_queue_entry_t
#define IRQF_DISABLED			0

/*
 * MAX_ORDER used to be exclusive (largest block = 1 << (MAX_ORDER-1)
 * pages).  6.4 made it inclusive and 6.8 renamed it MAX_PAGE_ORDER.
 * The driver uses the old meaning.
 */
#ifndef MAX_ORDER
#define MAX_ORDER			(MAX_PAGE_ORDER + 1)
#endif

/* pci_enable_msix (removed 4.19): old API returned 0 or a positive count */
#define pci_enable_msix(p, e, n)	pci_enable_msix_exact(p, e, n)

/* strncpy was removed from the kernel in 7.x; keep its exact semantics */
static inline char *mic_strncpy(char *dst, const char *src, size_t n)
{
	size_t i = 0;
	for (; i < n && src[i]; i++)
		dst[i] = src[i];
	for (; i < n; i++)
		dst[i] = '\0';
	return dst;
}
#define strncpy(d, s, n)		mic_strncpy(d, s, n)

/* --- timers: del_timer* / from_timer renamed in 6.15 / 6.16 ---------- */
#define del_timer_sync(t)		timer_delete_sync(t)
#define del_timer(t)			timer_delete(t)
#ifndef from_timer
#define from_timer(var, t, field)	timer_container_of(var, t, field)
#define destroy_timer_on_stack(t)	timer_destroy_on_stack(t)
#endif

/* --- sysfs bin_attribute callbacks became const in 6.13 -------------- */
#if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 13, 0)
#define MIC_BIN_ATTR_CONST const
#else
#define MIC_BIN_ATTR_CONST
#endif

/*
 * system_state values as the card's uOS kernel (Linux 2.6.38) numbers them;
 * the card writes these to SBOX_SDBIC1 when it halts or reboots.
 */
#define MIC_UOS_SYSTEM_BOOTING		0
#define MIC_UOS_SYSTEM_RUNNING		1
#define MIC_UOS_SYSTEM_HALT		2
#define MIC_UOS_SYSTEM_POWER_OFF	3
#define MIC_UOS_SYSTEM_RESTART		4
#define MIC_UOS_SYSTEM_SUSPEND_DISK	5

#endif /* _MIC_KCOMPAT_H */
