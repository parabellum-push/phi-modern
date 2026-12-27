#!/bin/sh
# In phi-tc:forky as the user: build the MPSS card modules against build/kernel. Log: build/cardmods.log
export PATH=/w/tc/bin:$PATH
make -C /w/src/kernel/linux-7.3.9 O=/w/build/kernel ARCH=x86_64 CROSS_COMPILE=x86_64-linux-gnuknc- \
	M=/w/src/mpss-card CONFIG_X86_MICPCI=y MIC_CARD_ARCH=k1om modules -j16 > /w/build/cardmods.log 2>&1
r=$?; grep -E "error|undefined|warning: ras|ras/.*warning" /w/build/cardmods.log | sort -u | head -50; echo "EXIT=$r"
