/* First-boot init for the KNC card kernel: reports to /dev/kmsg (-> kncmem log). */
#define _GNU_SOURCE
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/syscall.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/sysinfo.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

static int kfd = -1;

static void say(const char *fmt, ...)
{
	char buf[512];
	va_list ap;
	int n = snprintf(buf, sizeof buf, "<5>kncinit: ");

	va_start(ap, fmt);
	n += vsnprintf(buf + n, sizeof buf - n, fmt, ap);
	va_end(ap);
	if (kfd >= 0)
		write(kfd, buf, n);
}

static void cat(const char *path, int maxlines)
{
	char line[256];
	FILE *f = fopen(path, "r");

	if (!f) {
		say("cannot open %s\n", path);
		return;
	}
	while (maxlines-- > 0 && fgets(line, sizeof line, f))
		say("%s: %s", path, line);
	fclose(f);
}

static volatile double sink[256];

static void *worker(void *arg)
{
	long id = (long)arg;
	double s = 0;
	for (int i = 1; i < 200000; i++)
		s += 1.0 / ((double)i * i);
	sink[id & 255] = s;
	return NULL;
}

int main(void)
{
	struct utsname u;
	struct timespec t0, t1;
	pthread_t th[256];
	int ncpu, i, ok = 0;

	mkdir("/dev", 0755);
	mkdir("/proc", 0755);
	mkdir("/sys", 0755);
	mount("devtmpfs", "/dev", "devtmpfs", 0, NULL);
	mount("proc", "/proc", "proc", 0, NULL);
	mount("sysfs", "/sys", "sysfs", 0, NULL);
	kfd = open("/dev/kmsg", O_WRONLY);

	uname(&u);
	say("hello from userspace: %s %s %s %s\n", u.sysname, u.release, u.version, u.machine);
	ncpu = sysconf(_SC_NPROCESSORS_ONLN);
	say("online cpus: %d\n", ncpu);
	cat("/proc/meminfo", 3);
	cat("/proc/cpuinfo", 26);
	say("libm: sqrt(2)=%.15f exp(1)=%.15f powl=%.18Lf\n", sqrt(2.0), exp(1.0), powl(2.0L, 0.5L));

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (i = 0; i < ncpu && i < 256; i++)
		if (!pthread_create(&th[i], NULL, worker, (void *)(long)i))
			ok++;
	for (i = 0; i < ok; i++)
		pthread_join(th[i], NULL);
	clock_gettime(CLOCK_MONOTONIC, &t1);
	say("%d threads done in %.3f s, sum=%.12f (pi^2/6=%.12f)\n", ok,
	    (t1.tv_sec - t0.tv_sec) + (t1.tv_nsec - t0.tv_nsec) / 1e9, sink[0], M_PI * M_PI / 6);

	{
		static const char *mods[] = { "dma_module", "ringbuffer", "micscif",
			"mpssboot", "intel_micveth", "michvc", NULL };
		char cmd[4096] = "", path[128];
		FILE *f = fopen("/proc/cmdline", "r");

		if (f) {
			if (fgets(cmd, sizeof cmd, f))
				cmd[strcspn(cmd, "\n")] = 0;
			fclose(f);
		}
		int nmods = 0;
		char *lm = strstr(cmd, "kncinit.mods=");
		if (lm) nmods = atoi(lm + 13); else nmods = 99;
		for (i = 0; mods[i] && i < nmods; i++) {
			snprintf(path, sizeof path, "/lib/modules/%s.ko", mods[i]);
			int fd = open(path, O_RDONLY | O_CLOEXEC);
			if (fd < 0) {
				say("no %s\n", path);
				continue;
			}
			long r = syscall(SYS_finit_module, fd, cmd, 0);
			say("insmod %s: %s\n", mods[i], r ? strerror(errno) : "ok");
			close(fd);
		}
		sleep(3);
		cat("/proc/interrupts", 0);
		{
			char line[4096];
			FILE *ir = fopen("/proc/interrupts", "r");
			while (ir && fgets(line, sizeof line, ir)) {
				/* drop the 228 per-cpu count columns */
				char *p = strchr(line, ':'), *q;
				if (!p) continue;
				q = p + 1;
				while (*q == ' ' || (*q >= '0' && *q <= '9')) q++;
				*(p + 1) = 0;
				say("irq %s %s", line, q);
			}
			if (ir) fclose(ir);
		}
		cat("/proc/devices", 60);
	}

	for (;;) {
		struct sysinfo si;
		sysinfo(&si);
		say("alive: uptime %ld s, load %.2f, free %lu MiB, procs %u\n", si.uptime,
		    si.loads[0] / 65536.0, si.freeram * si.mem_unit >> 20, si.procs);
		sleep(60);
	}
}
