#!/bin/bash
# One health-gated bigalloc2 trial, with the identity of what it ran on and the kernel-log delta.
#   bigalloc-trial.sh single <GiB> | chunked <GiB> [chunkGiB] | managed <GiB> | poke <GiB> <offsetHex>
# This is the reproducer of docs/build/build.md step 2a (run at every driver bump) and the admission
# instrument for DRIVER_64K_SAFE (config/versions.env): the suite requires its BIGALLOC-TRIAL and
# BIGALLOC2-PASS lines, verbatim, in receipts/64k-admission-<driver>.txt for every listed driver.
# Under 64 KiB pages a driver with the #1269 defect passes cudaMalloc and faults on the page below
# each 4 GiB boundary, so `single 5` is the smallest trial that can fail; `single 90` is serve scale.
# Protocol: PASS trials may chain. After any FAULT, reboot before the next trial (faults accumulate).
# Exit: bigalloc2's (0 pass, 3 fault, 4 alloc failed), or 9 when the health gate refuses the trial.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="${BIGALLOC2_BIN:-/root/bigalloc2-$(sha256sum "$HERE/bigalloc2.cu" | cut -c1-12)}"   # one binary per source revision
[ $# -ge 2 ] || { echo "usage: $0 single|chunked|managed|poke <GiB> [arg]"; exit 9; }
if [ ! -x "$BIN" ]; then
  PATH=/usr/local/cuda/bin:$PATH nvcc -o "$BIN" "$HERE/bigalloc2.cu" >/dev/null 2>&1 || { echo "TRIAL-ABORT: cannot build bigalloc2 (nvcc)"; exit 9; }
fi
nvidia-smi >/dev/null 2>&1 || { echo "TRIAL-ABORT: nvidia-smi errored — reboot before retrying"; exit 9; }
sync; echo 3 > /proc/sys/vm/drop_caches
"$BIN" single 1 >/dev/null 2>&1 || { echo "TRIAL-ABORT: a 1 GiB device alloc+write fails before the trial — the GPU is degraded; reboot"; exit 9; }
CUR=$(journalctl -k --lines=0 --show-cursor 2>/dev/null | sed -n 's/^-- cursor: //p')
echo "BIGALLOC-TRIAL kernel=$(uname -r) pagesize=$(getconf PAGESIZE) driver=$(cat /sys/module/nvidia/version 2>/dev/null) args=$*"
"$BIN" "$@"; rc=$?
echo "rc=$rc"
journalctl -k --after-cursor="$CUR" --no-pager 2>/dev/null | grep -iE "xid|nvrm" | sed 's/^/kernel-log: /'
exit "$rc"
