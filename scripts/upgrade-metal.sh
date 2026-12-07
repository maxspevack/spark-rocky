#!/bin/bash
# Deliberate, NON-destructive in-place upgrade of the running Spark NVMe metal (#34): kernel, driver, or both.
#
# Converges the metal on the freshly-built tree — whatever config/versions.env pins and 01->04 built. The case
# is dispatched from what actually differs (no flags to get wrong):
#   KERNEL bump (KVER != running)      install the $KVER kernel + modules + fresh zstd initramfs ALONGSIDE the
#                                      running kernel; GRUB default flips, the running kernel stays as a labeled
#                                      fallback. No wipe; the install's data / docker / authorized_keys untouched.
#   DRIVER-only bump (KVER == running, swap the open .ko set in /lib/modules/$KVER/extra + depmod, install the
#     DRIVER_VER != installed)         matched .run userspace (sha256-gated against DRIVER_SHA256) with 02c's rpm
#                                      laid over it, rebuild the initramfs beside the live one and swap it in
#                                      (it carries nvidia). GRUB untouched — same kernel. The replaced .ko set is
#                                      staged under /root/driver-rollback-<old-ver>/ first. "Installed" is read
#                                      from libcuda, the userspace rpm AND the .ko, so a run that died part-way
#                                      is a driver change and a re-run finishes it.
#   both current                       refuse — nothing to upgrade.
#   PAGE SIZE differs, same release    refuse. A 4k and a 64k build of one kernel version share one
#                                      release string, so one NEVRA, one /lib/modules path and one
#                                      vmlinuz name: replacing in place would leave no fallback of the
#                                      same version. Page size crosses by image, or at a kernel bump.
# A KERNEL bump also syncs the driver userspace when it differs (the copied modules tree already carries the
# new .ko; userspace must move with it — NVIDIA kernel module and userspace are a matched pair).
#
# vs install-baremetal.sh: that is a from-scratch WIPE + rsync (a clean reinstall onto a bare disk, run from a
# booted USB). THIS is an additive upgrade of an existing, working install — prefer it for staying current.
# Neither is baked into the released image (#34): both are deliberate, repo-run, documented paths.
#
# Kernel path validated end-to-end on the GB10 (2026-06-29): 6.18.35-64k -> 6.18.37 in place, booted,
# proof-of-life CUDA PASS, fallback retained. Driver-only path encodes the sequence hardware-validated
# 2026-07-16 (610.43.02 -> 610.43.03 on 6.18.38: .ko swap + depmod + userspace + initramfs rebuild, rebooted,
# driver+GSP 610.43.03, CUDA vectorAdd PASS, dmesg baseline-diff clean — zero new err/crit lines).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/../config/versions.env"          # KVER, DRIVER_VER, DRIVER_SHA256 (+ the rest)
W="${W:-$(dirname "$HERE")}"
# build.env: 01's resolved-KVER handoff (clk derives the release, e.g. 6.18.38-clk). Fail closed on
# staleness — never install a kernel whose source/pin diverged from the current versions.env.
source "$HERE/lib/build-env-gate.sh"   # fail-closed staleness gate on 01's build.env (one impl — audit #70 C1)
ROOT_UUID=$(findmnt -no UUID /)
ROOT_DEV=$(findmnt -no SOURCE /)
PREV=$(uname -r)
GRUBCFG=/boot/efi/EFI/rocky/grub.cfg
# Image boot-hygiene cmdline — mirrors 04-build-image.sh's GRUBCFG (a guarded coupling; the test suite checks
# the two carry the same hygiene flags). Any cmdline change is made in 04 first, then here.
CMDLINE="ro rootwait quiet loglevel=3 nvidia-drm.modeset=0 fbcon=nodefer iommu.passthrough=0 init_on_alloc=0 console=tty0 earlycon=uart,mmio32,0x16A00000 selinux=0"
# Metal-only cmdline extras (e.g. crashkernel= for kdump, #62) — a box-local file, NEVER the image:
# the Live USB must not reserve crash memory. Survives kernel bumps because every grub rewrite
# re-reads it; absent file = no extras (fresh installs start clean).
[ -f /etc/spark-rocky-metal-cmdline ] && CMDLINE="$CMDLINE $(tr '\n' ' ' < /etc/spark-rocky-metal-cmdline)"   # translate, never delete: one param per line is the natural format

# ---- dispatch: what actually differs? ----
# Installed driver userspace = the libcuda.so.1 symlink target (on-disk truth; needs no loaded GPU driver).
DRV_INSTALLED=$(basename "$(readlink -f /usr/lib64/libcuda.so.1 2>/dev/null)" 2>/dev/null | sed 's/^libcuda\.so\.//')
# The driver is on disk in three places (the .run's libraries, the userspace rpm record, the .ko for
# this kernel). A run that dies between them leaves them disagreeing, and libcuda alone already names
# the new driver by then -- so ANY of the three off the pin is a driver change, and a re-run converges
# instead of answering "nothing to upgrade" over a half-installed driver.
US_RPM=$(rpm -q --qf '%{VERSION}' nvidia-driver-userspace 2>/dev/null) || US_RPM=""
KO_DISK=$(modinfo -F version "/lib/modules/$KVER/extra/nvidia.ko" 2>/dev/null) || KO_DISK=""
KCH=0; [ "$KVER" != "$PREV" ] && KCH=1
DCH=0; [ "$DRIVER_VER" != "$DRV_INSTALLED" ] && DCH=1
[ "$DRIVER_VER" != "$US_RPM" ] && DCH=1
[ "$KCH" = 0 ] && [ "$DRIVER_VER" != "$KO_DISK" ] && DCH=1   # on a kernel bump the .ko for $KVER is not installed yet

echo "== in-place upgrade: kernel $PREV -> $KVER, driver ${DRV_INSTALLED:-none} -> $DRIVER_VER (root=$ROOT_DEV UUID=$ROOT_UUID) =="
echo "   driver on disk: libcuda ${DRV_INSTALLED:-none}, userspace rpm ${US_RPM:-none}, .ko for $KVER ${KO_DISK:-none}"
[ "$(id -u)" = 0 ]        || { echo "FATAL: run as root"; exit 1; }
case "$PAGE_SIZE" in 64k) PIN_PG=65536;; *) PIN_PG=4096;; esac
if [ "$KCH" = 0 ] && [ "$(getconf PAGESIZE)" != "$PIN_PG" ]; then
  echo "FATAL: the pin is PAGE_SIZE=$PAGE_SIZE but the running $PREV has $(getconf PAGESIZE)-byte pages, and the built kernel has the same release."
  echo "       A page-size change cannot be made in place at an unchanged kernel release: reinstall from the image, or cross at the next kernel bump."
  exit 1
fi
[ "$KCH$DCH" != 00 ]      || { echo "FATAL: kernel ($KVER) and driver ($DRIVER_VER) both match the running metal — nothing to upgrade"; exit 1; }
[ -d "$W/rocky-img/rootfs/lib/modules/$KVER" ]     || { echo "FATAL: modules tree missing — run 02/02b first"; exit 1; }
KO_SRC="$W/rocky-img/rootfs/lib/modules/$KVER/extra/nvidia.ko"
VM=$(modinfo -F vermagic "$KO_SRC" 2>/dev/null | awk '{print $1}')
[ "$VM" = "$KVER" ]       || { echo "FATAL: open .ko vermagic '$VM' != $KVER"; exit 1; }
BUILT_DRV=$(modinfo -F version "$KO_SRC" 2>/dev/null)
[ "$BUILT_DRV" = "$DRIVER_VER" ] || { echo "FATAL: built .ko is driver '$BUILT_DRV' but versions.env pins $DRIVER_VER — stale build tree; rerun 01-04"; exit 1; }
# A driver bump also needs 02c's userspace rpm for this exact driver (it is laid over the .run
# install below so the rpm database stays truthful). Checked HERE, before anything is changed.
if [ "$DCH" = 1 ]; then
  [ -n "${USRPM:-}" ] && [ -f "$W/$USRPM" ] || { echo "FATAL: userspace rpm ${USRPM:-UNSET} missing in $W — rerun 02c"; exit 1; }
  [ "$(rpm -qp --qf '%{VERSION}' "$W/$USRPM" 2>/dev/null)" = "$DRIVER_VER" ] || { echo "FATAL: $USRPM is not driver $DRIVER_VER — stale build tree; rerun 02-02c"; exit 1; }
fi
command -v zstd >/dev/null || { echo "FATAL: zstd missing (initramfs would silently fall back to gzip)"; exit 1; }
[ -f "$GRUBCFG" ]         || { echo "FATAL: $GRUBCFG not found — is this the spark-rocky metal?"; exit 1; }

# Install a local rpm so that exactly its NEVRA is what is installed afterwards: reinstall when it
# already is (an idempotent re-run), otherwise install -- which with a local file is also the
# upgrade and, on a rollback run at an older pin, the downgrade (dnf 4.20.0, tested 2026-12-06).
# --disablerepo: a local file needs no repo metadata, and an unreachable mirror must not be able to
# fail a step that sits between the userspace swap and the initramfs rebuild. The outcome is
# checked with rpm -q, not taken from dnf's exit status.
rpm_converge() {
  local f=$1 n op=install
  n=$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$f") || return 1
  rpm -q "$n" >/dev/null 2>&1 && op=reinstall
  dnf -y -q --nogpgcheck '--disablerepo=*' --setopt=tsflags=noscripts "$op" "$f" || return 1
  rpm -q "$n" >/dev/null 2>&1
}

# The open .ko set installs as the kmod rpm on BOTH dispatch paths (#77). /lib/modules on the metal
# is 100% rpm-owned (kernel rpm + this). Afterwards the .ko on disk must BE the pinned driver.
install_kmod_rpm() {
  [ -n "${KMODRPM:-}" ] || { echo "FATAL: KMODRPM not set — build.env predates the kmod-rpm pipeline; rerun 02b"; exit 1; }
  [ -f "$W/$KMODRPM" ]  || { echo "FATAL: kmod rpm $W/$KMODRPM missing — rerun 02b"; exit 1; }
  rpm_converge "$W/$KMODRPM" || { echo "FATAL: $KMODRPM did not install"; exit 1; }
  local got; got=$(modinfo -F version "/lib/modules/$KVER/extra/nvidia.ko" 2>/dev/null) || got=""
  [ "$got" = "$DRIVER_VER" ] || { echo "FATAL: /lib/modules/$KVER/extra/nvidia.ko is driver '${got:-none}' after installing $KMODRPM, not $DRIVER_VER"; exit 1; }
}

if [ "$KCH" = 1 ]; then
  echo "== install kernel from the rpm (#59): ${KRPM:-UNSET} =="
  # dnf-install (not file copies): the metal's rpm database stays truthful — rpm -q kernel names what
  # actually boots. tsflags=noscripts: the rpm %post runs kernel-install/BLS; this box owns its own boot
  # plumbing (static GRUB + our dracut below), so we replicate the %post file copies ourselves.
  [ -n "${KRPM:-}" ] || { echo "FATAL: KRPM not set — build.env predates the rpm pipeline; rerun 01-build-kernel.sh"; exit 1; }
  [ -f "$W/$KRPM" ]  || { echo "FATAL: kernel rpm $W/$KRPM missing — rerun 01-build-kernel.sh"; exit 1; }
  rpm_converge "$W/$KRPM" || { echo "FATAL: $KRPM did not install"; exit 1; }
  # The skipped %post copies vmlinuz/System.map/config from /lib/modules/$KVER/ to /boot; do it ourselves.
  for f in vmlinuz System.map config; do
    cp -f "/lib/modules/$KVER/$f" "/boot/$f-$KVER" || { echo "FATAL: $f missing from the kernel rpm"; exit 1; }
  done
  # The kernel rpm carries only the kernel's own modules — the open NVIDIA .ko set arrives as the kmod
  # rpm (#77, built by 02b). Without it a kernel bump silently sheds the GPU driver (the modules.dep
  # gate below backstops).
  install_kmod_rpm
  depmod "$KVER"
else
  echo "== driver-only: swap the open .ko set via the kmod rpm (kernel $KVER unchanged) =="
  BK="/root/driver-rollback-${DRV_INSTALLED:-unknown}"
  mkdir -p "$BK"; cp -a "/lib/modules/$KVER/extra/"*.ko "$BK"/ 2>/dev/null || true
  install_kmod_rpm
  depmod "$KVER"
  echo "   replaced .ko set staged at $BK. Rollback = this script again at the previous pin (check it out, rerun 02-02c): it downgrades both rpms and the .run userspace."
fi
grep -q "extra/nvidia.ko" "/lib/modules/$KVER/modules.dep" || { echo "FATAL: nvidia.ko not in modules.dep after depmod"; exit 1; }

# Provenance stamp: the upgraded metal is SELF-DESCRIBING — the doctor (validate.sh) reads this to
# confirm the box runs what was built. 05 stamps images; this is the metal's equivalent (found missing
# by the doctor after the 2026-07-23 .39 upgrade — audit #70).
cat > /etc/spark-rocky-release <<EOF
spark-rocky metal (in-place upgrade)
build_id=metal-upgrade-$(date -u +%Y%m%d)
kernel=$KVER
kernel_rpm=$(rpm -qf "/lib/modules/$KVER/vmlinuz" 2>/dev/null || echo not-rpm-managed)
kernel_source=$KERNEL_SOURCE
clk_commit=${CLK_COMMIT:-}
page_size=$PAGE_SIZE
driver=$DRIVER_VER
upgraded_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

if [ "$DCH" = 1 ]; then
  echo "== driver userspace ${DRV_INSTALLED:-none} -> $DRIVER_VER (.run, sha256-gated) =="
  # glvnd comes from Rocky (rpm-owned), never from the .run: see
  # docs/build/branch-transition.md. Forcing --install-libglvnd stranded the
  # metal driverless on 2026-07-28 and overwrites rpm-owned files besides.
  RUN="$W/driver-610/NVIDIA-Linux-aarch64-$DRIVER_VER.run"
  [ -f "$RUN" ] || { echo "FATAL: $RUN missing — run 02b first (it downloads the .run)"; exit 1; }
  echo "$DRIVER_SHA256  $RUN" | sha256sum -c - >/dev/null 2>&1 \
    || { echo "FATAL: .run sha256 != pinned DRIVER_SHA256 (versions.env) — refusing to install"; exit 1; }
  sh "$RUN" --no-kernel-modules --no-questions --ui=none --no-x-check --no-nouveau-check --no-install-libglvnd 2>&1 | tail -2
  [ -d "/lib/firmware/nvidia/$DRIVER_VER" ]  || { echo "FATAL: no /lib/firmware/nvidia/$DRIVER_VER after the userspace install (GSP firmware missing)"; exit 1; }
  [ -e "/usr/lib64/libcuda.so.$DRIVER_VER" ] || { echo "FATAL: libcuda.so.$DRIVER_VER not installed"; exit 1; }
  # The .run has just rewritten files the rpm database still attributes to the previous
  # nvidia-driver-userspace. Lay 02c's rpm (the same .run's payload) over them, as 02c does in the
  # image, so rpm -q and rpm -V describe what is on disk (#77). Until 2026-12-06 this step did not
  # exist and the metal carried a 610.43.03 record over 610.57.04 files for four months.
  rpm_converge "$W/$USRPM" || { echo "FATAL: $USRPM did not install"; exit 1; }
  ldconfig
  [ -e "/usr/lib64/libcuda.so.$DRIVER_VER" ] || { echo "FATAL: libcuda.so.$DRIVER_VER gone after the rpm overlay"; exit 1; }
  echo "  driver userspace rpm-owned: $(rpm -q nvidia-driver-userspace)"
  # CDI: nothing to do here. The container toolkit's nvidia-cdi-refresh unit rewrites
  # /run/cdi/nvidia.yaml at every nvidia module load, i.e. at the reboot this bump needs anyway; the
  # doctor fails on any spec that does not name the running driver. (Until 2026-12-06 this script
  # regenerated a static /etc/cdi/nvidia.yaml, which nvidia-ctk cannot do before the reboot: NVML
  # refuses while the loaded module is the previous driver, and that FATAL stranded the first bump.)
  [ ! -f /etc/cdi/nvidia.yaml ] || echo "  NOTE: a static /etc/cdi/nvidia.yaml exists and will name the OLD driver after the reboot; delete it (the doctor will insist)"
fi

echo "== build initramfs (04's flags) =="
# Built BESIDE the installed one and checked before it replaces it: on a driver-only bump this is the
# default boot entry's initramfs, and a dracut that dies part-way must not cost the box its boot.
# The replaced image stays as .prev (one generation).
INITRD="/boot/initramfs-$KVER.img"
dracut --force --no-hostonly --compress zstd --omit-drivers "mlx5_core mlx5_ib mlx5_fwctl" \
  --add-drivers "usb_storage uas xhci_pci xhci_hcd ehci_pci ext4 nvme" --kver "$KVER" "$INITRD.new" "$KVER" \
  || { echo "FATAL: dracut failed — $INITRD is untouched"; rm -f "$INITRD.new"; exit 1; }
ISZ=$(stat -c%s "$INITRD.new" 2>/dev/null || echo 0)
{ [ "$ISZ" -gt 5000000 ] && [ "$(od -An -tx1 -N4 "$INITRD.new" | tr -d ' ')" = 28b52ffd ]; } \
  || { echo "FATAL: new initramfs-$KVER missing/too-small/not-zstd ($ISZ bytes) — $INITRD is untouched"; rm -f "$INITRD.new"; exit 1; }
NGSP=$(lsinitrd "$INITRD.new" 2>/dev/null | grep -c "firmware/nvidia/$DRIVER_VER/gsp") || true
[ "${NGSP:-0}" -ge 1 ] || { echo "FATAL: new initramfs-$KVER carries no GSP firmware for driver $DRIVER_VER — $INITRD is untouched"; rm -f "$INITRD.new"; exit 1; }
[ ! -f "$INITRD" ] || cp -f "$INITRD" "$INITRD.prev"
mv -f "$INITRD.new" "$INITRD"
echo "  initramfs-$KVER.img replaced ($ISZ bytes, $NGSP GSP firmware files for $DRIVER_VER); the previous one is $INITRD.prev"

if [ "$KCH" = 1 ]; then
  # kdump (metal-only, #62): the kdump kexec loader cannot parse our zboot vmlinuz (zimg header,
# no .linux PE section), so the metal keeps an extracted raw Image per kernel and
# /etc/sysconfig/kdump points KDUMP_IMG at it. Extract for the new kernel or the next kdump
# start fails silently. Skipped when kdump-utils is absent (fresh installs without kdump).
if rpm -q kdump-utils >/dev/null 2>&1 && [ ! -f "/boot/Image-$KVER" ]; then
  ZOFF=$(od -Ad -tu4 -j 8  -N 4 "/boot/vmlinuz-$KVER" | awk '{print $2; exit}')
  ZSZ=$(od -Ad -tu4 -j 12 -N 4 "/boot/vmlinuz-$KVER" | awk '{print $2; exit}')
  dd if="/boot/vmlinuz-$KVER" bs=4M iflag=skip_bytes,count_bytes skip="$ZOFF" count="$ZSZ" status=none | zstd -dc > "/boot/Image-$KVER" \
    && od -Ax -tx1 -j 56 -N 4 "/boot/Image-$KVER" | grep -q "41 52 4d 64" \
    && echo "  kdump: raw Image-$KVER extracted (ARMd magic verified)" \
    || { echo "  WARN: kdump Image extraction failed — kdump will not arm on the new kernel"; rm -f "/boot/Image-$KVER"; }
fi

echo "== rewrite GRUB (backup first; $KVER default, $PREV fallback) =="
  cp -f "$GRUBCFG" "$GRUBCFG.bak-pre-$KVER"
  # Write-to-new + atomic mv (review MINOR-11): a truncate-in-place heredoc that dies mid-write
  # (ENOSPC on the ESP) leaves an unbootable default path; mv on the same FAT filesystem is the
  # closest to atomic the ESP offers.
  cat > "$GRUBCFG.new" <<EOF
load_env
set default=0
set timeout=5
if [ "\${next_entry}" ] ; then set default="\${next_entry}"; set next_entry=; save_env next_entry; fi
insmod all_video
menuentry 'Rocky + $KVER (GB10) [default]' {
  search --no-floppy --fs-uuid --set=root $ROOT_UUID
  linux /boot/vmlinuz-$KVER root=UUID=$ROOT_UUID $CMDLINE
  initrd /boot/initramfs-$KVER.img
}
menuentry 'Rocky + $PREV (GB10) [previous - fallback]' {
  search --no-floppy --fs-uuid --set=root $ROOT_UUID
  linux /boot/vmlinuz-$PREV root=UUID=$ROOT_UUID $CMDLINE
  initrd /boot/initramfs-$PREV.img
}
EOF
  { grep -q "vmlinuz-$KVER" "$GRUBCFG.new" && grep -q "vmlinuz-$PREV" "$GRUBCFG.new"; } \
    || { echo "FATAL: new grub.cfg missing an entry — original left untouched"; rm -f "$GRUBCFG.new"; exit 1; }
  mv -f "$GRUBCFG.new" "$GRUBCFG"
fi

echo ""
if [ "$KCH" = 1 ]; then
  echo "UPGRADE-METAL-OK: kernel $KVER installed as default; $PREV kept as the GRUB fallback (one menu entry away)."
  [ "$DCH" = 1 ] && echo "  driver userspace synced to $DRIVER_VER. NOTE: the $PREV fallback keeps its old .ko while userspace moved — on a fallback boot the GPU may refuse to init (version mismatch); SSH and the OS still come up."
  echo "Reboot to boot $KVER; if anything is off, pick the '$PREV [previous - fallback]' entry at the 5s menu."
else
  echo "UPGRADE-METAL-OK: driver ${DRV_INSTALLED:-none} -> $DRIVER_VER on kernel $KVER (GRUB untouched)."
  echo "Reboot to load the new driver, then run validate.sh (it exits non-zero on a FAIL)."
  echo "Rollback: this script again at the previous pin. The replaced .ko set is in $BK and the replaced initramfs is $INITRD.prev."
fi
