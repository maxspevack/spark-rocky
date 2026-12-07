#!/bin/bash
# spark-rocky DOCTOR — one command to prove the whole box came up as we built it.
# Boot the image (USB or installed NVMe), log in, and run:  /root/validate.sh
#
# It proves three things and prints one PASS/FAIL:
#   1. provenance  — this IS a spark-rocky image, and it booted the kernel + driver (+ page size) we built
#   2. the stack   — open NVIDIA driver loaded, nvidia-smi works, a real CUDA kernel runs on the GPU
#   3. boot hygiene— the properties that make the image clean + fast are actually ACTIVE at runtime
set -uo pipefail
REL=/etc/spark-rocky-release
line(){ printf '%s\n' "============================================================"; }
sect(){ echo; echo "--- $1 ---"; }
FAIL=0
chk(){ if eval "$1" >/dev/null 2>&1; then echo "  ok: $2"; else echo "  !! $2"; FAIL=1; fi; }

line; echo " spark-rocky doctor · did this box come up as we built it?"; line

sect "1. provenance (what this image claims to be)"
EXP_K=""; EXP_D=""; EXP_PG=""
if [ -f "$REL" ]; then
  sed 's/^/  /' "$REL"
  EXP_K=$(awk -F= '/^kernel=/{print $2}' "$REL")
  EXP_D=$(awk -F= '/^driver=/{print $2}' "$REL")
  EXP_PG=$(awk -F= '/^page_size=/{print $2}' "$REL")
else
  echo "  !! $REL absent — cannot confirm this is a spark-rocky image"; FAIL=1
fi

sect "2. kernel + OS + open NVIDIA driver"
K=$(uname -r);  echo "  kernel:        $K"
OS=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}"); echo "  os:            $OS"
# The LOADED module's version (sysfs), never modinfo: modinfo reads the .ko on disk and answers the
# same with nothing loaded, and every check below that says "running" means running.
DRV=$(cat /sys/module/nvidia/version 2>/dev/null)
echo "  nvidia driver: ${DRV:-NOT LOADED}"
chk '[ -n "$DRV" ]' "nvidia kernel module loaded"
[ -z "$EXP_K" ] || chk '[ "$K" = "$EXP_K" ]'   "running kernel matches the built kernel ($EXP_K)"
# #59: the kernel is a first-class rpm — the database must know the running kernel (truthful packaging).
KPKG=$(rpm -q kernel 2>/dev/null | head -1); echo "  kernel rpm:    ${KPKG:-NOT IN RPM DB}"
chk 'rpm -q kernel >/dev/null 2>&1' "kernel present in the rpm database (#59)"
# #77: the NVIDIA stack is rpm-owned too — the kmod package for THIS kernel, and the driver userspace.
KMODPKG="kmod-nvidia-open-$(uname -r | tr - _)"
chk 'rpm -q "$KMODPKG" >/dev/null 2>&1' "open kernel modules rpm-owned ($KMODPKG, #77)"
chk 'rpm -q nvidia-driver-userspace >/dev/null 2>&1' "driver userspace rpm-owned (nvidia-driver-userspace, #77)"
# Owned is not enough: the record must be for THIS driver (the metal carried a 610.43.03 record
# over 610.57.04 files, Aug-Dec 2026, and this line passed the whole time).
USV=$(rpm -q --qf '%{VERSION}' nvidia-driver-userspace 2>/dev/null) || USV=""
chk '[ -n "$DRV" ] && [ "$USV" = "$DRV" ]' "driver userspace rpm is the running driver's (rpm ${USV:-none}, module ${DRV:-none})"
[ -z "$EXP_D" ] || chk '[ "$DRV" = "$EXP_D" ]' "running driver matches the built driver ($EXP_D)"
if [ -n "$EXP_PG" ]; then
  case "$EXP_PG" in 64k) WANT_PG=65536;; 4k) WANT_PG=4096;; *) WANT_PG="";; esac
  [ -z "$WANT_PG" ] || chk '[ "$(getconf PAGESIZE)" = "$WANT_PG" ]' "page size matches the built kernel ($EXP_PG = $WANT_PG bytes)"
fi

sect "3. nvidia-smi + GPU memory"
if nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null | sed 's/^/  /'; then :
else echo "  !! nvidia-smi failed"; FAIL=1; fi
# GB10 has UNIFIED memory: nvidia-smi reports memory.total as [N/A] (no discrete VRAM) — which looks like a
# failure but isn't. Report the real GPU budget — the shared system RAM pool — instead of that confusing [N/A].
MEM=$(free -g 2>/dev/null | awk '/^Mem:/{print $2}')
echo "  unified memory (GPU budget): ${MEM:-?} GiB"

sect "4. CUDA compute on the GPU"
# Self-contained: the doctor compiles + runs a real CUDA kernel ITSELF — no dependency on a sibling script
# (so it can never falsely report a missing helper script). nvcc-absent on a spark-rocky image is itself a FAIL.
if command -v nvcc >/dev/null 2>&1 || [ -x /usr/local/cuda/bin/nvcc ]; then
  cat > /tmp/va.cu <<'CU'
#include <cstdio>
__global__ void add(const float*a,const float*b,float*c,int n){int i=blockIdx.x*blockDim.x+threadIdx.x; if(i<n) c[i]=a[i]+b[i];}
int main(){int n=1<<20; size_t sz=n*sizeof(float); float *a,*b,*c;
 cudaMallocManaged(&a,sz); cudaMallocManaged(&b,sz); cudaMallocManaged(&c,sz);
 for(int i=0;i<n;i++){a[i]=1.f; b[i]=2.f;}
 add<<<(n+255)/256,256>>>(a,b,c,n); cudaDeviceSynchronize();
 double err=0; for(int i=0;i<n;i++){double d=c[i]-3.0; err+=d*d;}
 cudaError_t e=cudaGetLastError();
 int dev; cudaGetDevice(&dev); cudaDeviceProp p; cudaGetDeviceProperties(&p,dev);
 printf("  device   : %s (compute %d.%d, %.1f GB)\n", p.name, p.major, p.minor, p.totalGlobalMem/1e9);
 printf("  vectorAdd: %d elems, sum-sq-err=%g, status=%s\n", n, err, cudaGetErrorString(e));
 return (e==cudaSuccess && err<1e-6)?0:1;}
CU
  if PATH=/usr/local/cuda/bin:$PATH nvcc -o /tmp/va /tmp/va.cu >/tmp/va.log 2>&1 && /tmp/va >>/tmp/va.log 2>&1; then
    grep -E "device|vectorAdd" /tmp/va.log
    echo "  ok: a real CUDA kernel compiled + ran on the GPU"
  else
    echo "  !! CUDA compile/run FAILED (log: /tmp/va.log):"; tail -3 /tmp/va.log | sed 's/^/     /'; FAIL=1
  fi
  # Managed-memory check (#63): an 8 GiB cudaMallocManaged alloc, written CPU-side and read GPU-side.
  # 8 GiB is the size the 2026-07-17 CLK validation used. It exercises the UVM path and is NOT the
  # #65-class detector (see the device-memory check below). Deliberately not the ~90 GB serve-scale
  # alloc — that is the serve-gate's job (#67); the doctor must stay safe to run on a box with work loaded.
  cat > /tmp/mm.cu <<'CU'
#include <cstdio>
__global__ void bump(unsigned char*p,size_t n){for(size_t i=(size_t)blockIdx.x*blockDim.x+threadIdx.x;i<n;i+=(size_t)gridDim.x*blockDim.x) p[i]+=1;}
int main(){size_t n=8ull<<30; unsigned char*p; if(cudaMallocManaged(&p,n)!=cudaSuccess){printf("  managed-mem: ALLOC FAILED\n"); return 1;}
 for(size_t i=0;i<n;i+=4096) p[i]=7;
 bump<<<4096,256>>>(p,n); cudaDeviceSynchronize(); cudaError_t e=cudaGetLastError();
 int bad=(p[0]!=8)||(p[4096]!=8);
 printf("  managed-mem: 8 GiB cudaMallocManaged CPU-write/GPU-bump, status=%s, data=%s\n", cudaGetErrorString(e), bad?"WRONG":"ok");
 cudaFree(p); return (e==cudaSuccess && !bad)?0:1;}
CU
  if PATH=/usr/local/cuda/bin:$PATH nvcc -o /tmp/mm /tmp/mm.cu >/tmp/mm.log 2>&1 && /tmp/mm >>/tmp/mm.log 2>&1; then
    grep -E "managed-mem" /tmp/mm.log
    echo "  ok: 8 GiB managed memory round-trips CPU<->GPU (#63)"
  else
    echo "  !! managed-memory check FAILED (log: /tmp/mm.log):"; tail -3 /tmp/mm.log | sed 's/^/     /'; FAIL=1
  fi
  # Device-memory check (#65): ONE 5 GiB cudaMalloc, every byte written on the GPU, a sync per GiB.
  # This is the #65-class detector. The managed check above is not: managed memory goes through UVM,
  # and it PASSES on a driver that splits large device mappings at a non-2MiB-aligned boundary
  # (NVIDIA/open-gpu-kernel-modules#1269) -- observed 2026-12-06 on a 64k kernel with that path
  # compiled back in: 8 GiB managed passed, this faulted in GiB 3 (the page below 4 GiB). 5 GiB is
  # the smallest round size that crosses the boundary; the ~90 GiB case is the serve gate's job.
  cat > /tmp/dm.cu <<'CU'
#include <cstdio>
__global__ void wr(unsigned char*p,size_t n){size_t i=(size_t)blockIdx.x*blockDim.x+threadIdx.x,s=(size_t)gridDim.x*blockDim.x; for(;i<n;i+=s) p[i]=0x5a;}
int main(){const size_t G=1ull<<30, n=5*G; unsigned char*p=0;
 if(cudaMalloc(&p,n)!=cudaSuccess){printf("  device-mem : 5 GiB cudaMalloc ALLOC FAILED\n"); return 1;}
 for(size_t o=0;o<n;o+=G){ wr<<<4096,256>>>(p+o,G); cudaError_t e=cudaGetLastError(); if(e==cudaSuccess) e=cudaDeviceSynchronize();
  if(e!=cudaSuccess){printf("  device-mem : 5 GiB cudaMalloc, write FAULTED in GiB %zu, status=%s\n",o/G,cudaGetErrorString(e)); return 1;} }
 printf("  device-mem : 5 GiB cudaMalloc, every byte written on the GPU, status=no error\n"); cudaFree(p); return 0;}
CU
  if PATH=/usr/local/cuda/bin:$PATH nvcc -o /tmp/dm /tmp/dm.cu >/tmp/dm.log 2>&1 && /tmp/dm >>/tmp/dm.log 2>&1; then
    grep -E "device-mem" /tmp/dm.log
    echo "  ok: a 5 GiB device allocation is writable across the 4 GiB boundary (#65)"
  else
    echo "  !! device-memory check FAILED (log: /tmp/dm.log) — the #65-class large-allocation detector. Reboot before trusting the GPU again:"; tail -3 /tmp/dm.log | sed 's/^/     /'; FAIL=1
  fi
else
  echo "  !! nvcc not found — cannot run the GPU CUDA check (a spark-rocky image ships CUDA; its absence is a failure)"; FAIL=1
fi

sect "5. boot hygiene (the properties that make the image clean + fast)"
chk 'grep -q nvidia-drm.modeset=0 /proc/cmdline' "nvidia-drm.modeset=0 active (no WQ_UNBOUND flood / console blackout)"
chk '! lsmod | grep -q "^mlx5_core"'             "mlx5_core not loaded (blacklisted — no missing-firmware dmesg flood)"
SWAP=$(awk '/^SwapTotal/{print $2}' /proc/meminfo 2>/dev/null)
chk '[ "${SWAP:-1}" = 0 ]'                       "swap off (SwapTotal=${SWAP:-?} kB; GB10 swap-on-overcommit hang prevention)"
NOISE=$(dmesg 2>/dev/null | grep -ciE 'mlx5.*(firmware|insufficient power)|WQ_UNBOUND')
chk '[ "${NOISE:-1}" = 0 ]'                      "dmesg clean of the known regressions (mlx5-firmware / WQ_UNBOUND): ${NOISE:-?} hit(s)"
chk 'systemctl is-active -q nvidia-persistenced' "nvidia-persistenced active (#62 GSP mitigation, baked since #98)"
chk '[ -c /dev/nvidia-uvm ]'                     "/dev/nvidia-uvm node exists at boot — CDI container launches stat it before any hook; module load alone does not create it (#94 lesson, #98 gate)"
# CDI: a GPU container launch resolves nvidia.com/gpu from the specs in /etc/cdi and /run/cdi. The
# toolkit's nvidia-cdi-refresh unit writes /run/cdi/nvidia.yaml at every nvidia module load; a hand-
# generated /etc/cdi/nvidia.yaml is optional and goes stale at the next driver bump. A spec pins every
# driver library by full version, so one left from another driver breaks launches (2026-08-06), and
# no spec at all means no GPU container can start. So: at least one, and every one names the running driver.
CDI_SPECS=$(ls /etc/cdi/nvidia.yaml /run/cdi/nvidia.yaml 2>/dev/null | tr '\n' ' ')
chk '[ -n "$CDI_SPECS" ]' "a CDI spec exists (${CDI_SPECS:-none in /etc/cdi or /run/cdi}) — none means no GPU containers; is nvidia-container-toolkit's nvidia-cdi-refresh.service present?"
for CDI_F in $CDI_SPECS; do
  chk '[ -n "$DRV" ] && grep -qF ".so.$DRV" "$CDI_F"' "CDI spec $CDI_F names the running driver (${DRV:-?}) — if not, delete it (if it is the static /etc/cdi one) or reload the module"
done
chk 'systemctl is-active -q chronyd'             "chronyd active (#103 — the image shipped no time sync before it)"
# The gate is the outcome (a synchronized clock), not the package. Offline boots cannot test it.
if ip route show default 2>/dev/null | grep -q .; then
  chk 'chronyc waitsync 30 0 0 2'                "clock synchronized to NTP within 60 s (#103)"
else
  echo "  --: no default route — NTP sync not testable offline (#103)"
fi

sect "6. WiFi radio usable end-to-end (#84 — firmware alone is not WiFi support)"
# The #64 miss encoded as a test: the gate is that NM can MANAGE the radio and a SCAN returns APs,
# not merely that firmware loaded and the link came up. 'unavailable' is the exact state that shipped.
WDEV=$(nmcli -t -f DEVICE,TYPE device status 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
if [ -n "$WDEV" ]; then
  WSTATE=$(nmcli -t -f DEVICE,STATE device status 2>/dev/null | awk -F: -v d="$WDEV" '$1==d{print $2}')
  chk 'rpm -q NetworkManager-wifi >/dev/null 2>&1'  "NetworkManager-wifi installed (the device plugin)"
  chk 'rpm -q wpa_supplicant >/dev/null 2>&1'       "wpa_supplicant installed (required to associate)"
  chk 'ls /usr/lib/firmware/mediatek/mt7925/WIFI_RAM_CODE* >/dev/null 2>&1'  "mt7925 firmware present (#64)"
  chk '[ -d /sys/class/ieee80211/phy0 ]'            "a wifi phy is registered (driver + firmware came up)"
  chk '[ "$WSTATE" != unavailable ]'                "$WDEV is manageable by NM (state=$WSTATE, NOT 'unavailable')"
  nmcli device wifi rescan >/dev/null 2>&1; sleep 5
  APS=$(nmcli -t -f SSID device wifi list 2>/dev/null | grep -c .) || true   # grep -c prints 0 and exits 1; `|| echo 0` would append a SECOND line (#70 A4)
  chk '[ "${APS:-0}" -ge 1 ]'                       "a scan returns access points (${APS:-0} seen) — proves firmware+driver+plugin+supplicant work together"
  chk '[ "$(iw dev '"$WDEV"' get power_save 2>/dev/null | awk "{print \$3}")" = off ]'  "wifi powersave off (PS on costs ~4x gateway RTT — measured 2026-08-03)"
else
  echo "  !! no wifi device found at all — the image is supposed to ship a usable MT7925 radio (#84)"; FAIL=1
fi

sect "7. console autologin fired (#97 — the drop-in FILE shipping is not a root shell on tty1)"
# The #97 miss encoded as a test: 04 baked the getty drop-in from 2026-06-12 and the gates only ever
# verified the file's existence in the image — the behavior went unverified and the metal (installed
# 2026-06-10, two days before the bake) never had it. The gate is the user-visible outcome: a root
# session on tty1 by the time this doctor runs. Honest race: sshd and getty@tty1 start in
# parallel under multi-user.target, so a root SSH in the first seconds of boot can observe
# tty1 before agetty's login -f writes utmp — a false FAIL (fail-closed; re-run). The file
# check below tells race/regression apart from deployment gap.
chk 'who | grep -qE "^root +tty1 "'  "root is logged in on tty1 without input (autologin fired)"
chk '[ -f /etc/systemd/system/getty@tty1.service.d/autologin.conf ]'  "the autologin drop-in exists (diagnosis aid: behavior-fail + file-present = race/regression; file-absent = deployment gap, the metal's 2026-08-10 failure mode)"

line
if [ "$FAIL" = 0 ]; then
  echo " RESULT: PASS"
  echo " Rocky + kernel $K + open driver $DRV drives the GB10 on this box, and the image is clean."
else
  echo " RESULT: FAIL"
  echo " Something above did not come up as expected — see the failed checks (!!) above."
fi
line
exit "$FAIL"   # the status is the result: `validate.sh && next-step` must not run next-step on a FAIL
