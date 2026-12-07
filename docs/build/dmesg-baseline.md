# dmesg err/crit baseline (GB10, 6.18.y)

A durable census of the kernel `err`/`crit` lines a healthy spark-rocky box emits at boot, each root-caused
and marked benign, so a future build's `dmesg -t -l err,crit,alert,emerg` can be diffed against this instead
of re-litigated. **None of these affect the GPU/CUDA path** (proof-of-life passes). The census below was
captured on the GB10; the stay-current gate re-confirms it each release (see the release-diff sections at the
end). Kernel point releases hold the census steady (6.18.35 through 6.18.39: zero kernel-driven changes);
what moves it is firmware (22→19, 2026-07-17) and packaging (19→18, 2026-07-23) — each move gated + explained.

## The baseline (benign — GB10 platform + minimal-image artifacts)

> **Dated 2026-07-23: this table is the pre-2026-07-17 state.** The authoritative **current** census (**18
> distinct lines**) is the **`6.18.38-clk` → `6.18.39-clk` section at the end** (2026-07-23) — the
> `0x02009b0b` SoC/UEFI firmware retired the PCI-OF, FF-A, and cma classes (2026-07-17), the #64
> firmware fix retired the MT7925 radio class, and the NVDA8800 pair is boot-to-boot intermittent. The
> rows below stand as the root-cause record for every retired class.

| Line (timestamp-stripped) | Count | Root cause | Verdict |
|---|---|---|---|
| `PCI: OF: of_root node is NULL, cannot create PCI host bridge node` | 8 | ACPI-described platform has no device-tree (OF) root; the PCI layer notes its absence. | benign — SBSA/ACPI constant |
| `platform NVDA8800:00: failed to claim resource 0: [mem 0x05170000-0x051cffff]` | 1 | An NVIDIA ACPI platform-device memory region is already claimed (EBUSY). | benign — GPU works regardless |
| `acpi NVDA8800:00: platform device creation failed: -16` | 1 | Same NVDA8800 device, `-EBUSY` from the above. | benign |
| `ARM FF-A: failed to register FFA RxTx buffers` | 1 | Arm Firmware-Framework (secure-world) RxTx setup; FF-A unused here. | benign |
| `cma: __cma_alloc: reserved: alloc failed, req-size: {256,128} pages, ret: -16` | 2 | Contiguous-memory-allocator reservation retries at boot; allocator falls back. | benign |
| `processor cpuN: EM: CPUs of 0-4,10-14 must have the same capacity` | 10 | Energy Model building domains over the heterogeneous Grace cores (10× Cortex-X925 + 10× Cortex-A725). | benign — correct for a big.LITTLE SoC |
| `processor cpuN: EM: CPUs of 15-19 must have the same capacity` | 5 | Same, the second capacity group. | benign |

These are platform-firmware / ACPI / CPU-topology artifacts we do not own. "Fixing" them would mean carrying
kernel patches (violates the zero-carried-patches thesis) or lying to the scheduler about the topology. We
leave them, by design.

## 6.18.35 → 6.18.37 baseline diff (the stay-current gate, 2026-06-29)

Diffed the running 6.18.35-64k metal's `err/crit` set against the 6.18.37 image's. **Identical except three
lines present on 6.18.37 and absent on the 6.18.35 metal:**

```
Bluetooth: hci0: Failed to load firmware file (-2)
Bluetooth: hci0: Failed to set up firmware (-2)
mt7925e 0009:01:00.0: hardware init failed
```

**These are NOT a 6.18.37 kernel regression.** Root cause, verified by inspecting both rootfs trees:

- The 6.18.35 metal carries `linux-firmware-20260411` (monolithic), which **includes** the MediaTek WiFi/BT
  firmware (`/lib/firmware/mediatek/mt7925`), so the onboard MT7925 radios init silently.
- The fresh 6.18.37 image carries `linux-firmware-20260609`, by which point Rocky had **split `linux-firmware`
  into per-vendor subpackages** (`amd/intel/nvidia-gpu-firmware`, etc.). The MediaTek firmware moved into a
  subpackage that, as a *weak* dependency, is excluded by `02-build-rootfs.sh`'s `--setopt=install_weak_deps=False`.
  So the image ships no MT7925 firmware, and the radios log firmware-missing.

A 6.18.35 rootfs rebuilt with today's packages would show the same three lines — the delta is the userspace
firmware-packaging split, not the kernel. The MT7925 WiFi/BT radios are **unused** (the box is wired:
`r8169`/`enP7s7`), so the lines are benign and the image is in fact more minimal. Optionally silencing them by
blacklisting the unused radios is tracked separately (it needs the `mt7925e` + `btmtk` levers and does not gate
a release).

**Gate result: PASS** — `err/crit(6.18.37) ⊆ err/crit(6.18.35)` plus three explained, benign firmware lines;
the mlx5 missing-firmware flood (#30/#40) is absent on both.

## 6.18.37 → 6.18.38 baseline diff (the stay-current gate, 2026-07-06)

Diffed the running 6.18.37 metal's `err/crit` set (captured before the in-place upgrade) against the 6.18.38
metal's (captured after reboot). **Identical — 22 distinct / 29 total on both, zero new lines.** The `01`
SIGNAL-READOUT was also symbol-for-symbol identical 6.18.37→6.18.38 (no GB10 symbol changed). A clean
point-bump: nothing new to explain. (Both are the metal, which carries the MediaTek firmware, so neither shows
the three benign WiFi/BT lines the minimal *image* logs — that delta is the packaging split documented above,
unchanged.)

**Gate result: PASS** — `err/crit(6.18.38) == err/crit(6.18.37)`.

## Driver 610.43.02 → 610.43.03 baseline diff (the stay-current gate, 2026-07-16)

Diffed the 6.18.38 metal's `err/crit` set on driver 610.43.02 (the 2026-07-06 baseline) against the same
metal after the in-place driver bump to 610.43.03 (new open `.ko` set + `.run` userspace + rebuilt
initramfs; kernel unchanged). **Identical — 22 distinct lines on both, zero new.** The open-module source
delta for the bump is one upstream commit: version headers + a DisplayPort connector fix
(`dp_connectorimpl.cpp`), dormant on this compute-only image (`nvidia-drm.modeset=0`). GSP firmware rides
the driver — `610.43.03` after the bump, loaded clean.

**Gate result: PASS** — `err/crit(610.43.03) == err/crit(610.43.02)`, same kernel `6.18.38`.

## kernelorg 6.18.38 → CLK `6.18.38-clk` + firmware `0x02009b0b` — the re-baseline (2026-07-17)

Two variables moved at once — deliberately, both release-defining: the kernel lineage (the CLK default)
and the platform firmware (UEFI `0x0200980f` → `0x02009b0b`, EC `0x03000302` → `0x03000508`, via stock
fwupd/LVFS). Census on the metal: **22 → 19 distinct `err/crit` lines.**
- **GONE (6):** `ARM FF-A: failed to register FFA RxTx buffers`, the `PCI: OF: of_root node is NULL`
  class, and the `NVDA8800:00` platform-device `-16` pair with both `cma __cma_alloc` failures — the
  L4/L8/L9 ledger classes, **resolved by the new SoC/UEFI firmware**. The platform got quieter.
- **NEW (3):** the MT7925 WiFi/BT firmware-missing class (`Bluetooth hci0` ×2 + `mt7925e hardware init
  failed`) — the known-benign L6 radio class, surfacing on the metal under the CLK config's radio
  probing. #56 (the radio blacklist) was queued to remove all three — *superseded: #64's firmware fix
  made #56 moot; the radios initialize instead of failing (see the 6.18.39 section below).*

**Gate result: PASS** — every direction-change explained; no unexplained new line.

## 6.18.38-clk → 6.18.39-clk (metal in-place upgrade, 2026-07-23)

The `.39` bump (#69) via the kernel-rpm path (#59). Census on the metal: **19 → 18 distinct `err/crit`
lines** (baselines: `/root/dmesg-638clk-baseline.txt` → `/root/dmesg-639clk-baseline.txt`).
- **GONE (3):** the whole MT7925 radio class (`mt7925e hardware init failed` + `Bluetooth hci0`
  firmware ×2) — **fixed by #64 rpm-pure**: `mt7xxx-firmware`/`wireless-regdb` installed, the kernel
  decompresses the `.xz` blobs (`FW_LOADER_COMPRESS_ZSTD` also enabled for the `.zst` era). The WM
  firmware loads at ~6s; `wlP9s9` exists. #56 (radio blacklist) is thereby MOOT for the err/crit
  census — the radios now initialize instead of failing.
- **RETURNED (2):** the `NVDA8800:00` platform-device pair (`failed to claim resource 0` +
  `platform device creation failed: -16`) — ledger **L4, classified benign** (1 of ~30 NVDA Grace
  platform devices; non-critical to compute). It vanished after the 2026-07-17 firmware update and is
  back on this boot — the line is boot-to-boot intermittent at current firmware, not kernel-driven
  (same firmware both boots). Reclassified: L4 is *intermittent-benign*, not firmware-resolved.

**Gate result: PASS** — every direction-change explained; CUDA vectorAdd + a full vLLM serve-gate
passed on the same boot.

## 6.18.39-clk → 6.18.42-clk gate (2026-08-05, driver 610.43.03 → 610.57.04 in the same boot)

Census **21** err/crit vs the 6.18.39 baseline's 18. The +3 are one new class, attributed to **new
hardware, not the kernel or driver bump**: `xhci-hcd NVDA8000:02: Transfer event 26 for unknown stream
ring slot 1 ep 2` ×3, all inside the USB enumeration window (2.7–6.2 s) — the box gained two
USB-attached UAS SSDs on 2026-08-05 (the T9 archive drive and the SSK recovery drive; UAS stream-ring
chatter is a known benign quirk of that class). NVDA8800 resource-claim (intermittent-benign, L4) and
the EM cpu-capacity lines are known baseline classes, unchanged. Doctor PASS, CUDA PASS, and the serve
gate (GATE-PASS) all on the same boot.

## 6.18.42-clk → 6.18.66-clk gate (2026-12-06, Rocky 10.2 → 10.3 underneath, driver unchanged)

Two changes, gated one at a time on the metal. Rocky 10.3 went first (2026-12-05, `dnf update` with
`grub2*` held back, #104) on the unchanged 6.18.42-clk: doctor PASS and serve gate GATE-PASS, against a
control serve gate GATE-PASS on 10.2 the same day. Then the kernel: census **18** err/crit on
6.18.66-clk, **identical** to 6.18.42-clk's 18 on the same userspace the same day (EM cpu-capacity ×15,
the NVDA8800 pair, one empty line). The xhci stream-ring class from the 6.18.42 gate (×3) is absent on
both: no USB drives are attached. Doctor PASS, CUDA PASS, serve gate GATE-PASS, zero Xid and kdump
armed, all on the first 6.18.66 boot. The open module 610.57.04 built against 6.18.66 unchanged.

The first boot was a one-shot trial, because the box had no recovery stick: `set default=1` (the
6.18.42 fallback) in the ESP `grub.cfg` plus `next_entry=0` in the ESP `grubenv`, so a failed boot
would have returned to 6.18.42 on a power cycle with no console. GRUB cleared `next_entry` as
designed, and the default moved to 6.18.66 only after the gates passed.

## 6.18.66-clk, driver 610.57.04 → 620.85.02 gate (2026-12-06, kernel and Rocky 10.3 unchanged)

Census **18** err/crit on 620.85.02, **identical** to 610.57.04's 18 on the same kernel the same day (EM
cpu-capacity ×15, the NVDA8800 pair, one empty line). Doctor PASS, serve gate GATE-PASS on the
generation-3 serving image, zero Xid, kdump armed. Record:
`receipts/driver-bump-620.85.02-2026-12-06.txt`.

## Reboot messages (benign)

`watchdog: watchdog0: watchdog did not stop!` on reboot (#49) — **kept deliberately, cosmetic.** `watchdog0`
is the SBSA Generic Watchdog (`sbsa-gwdt`, ACPI GTDT-described — a platform device, not ours). It is
runtime-inactive (`RuntimeWatchdogUSec=0`); systemd's `RebootWatchdogUSec=10min` (the distro default) arms it
during reboot as a hung-shutdown safety net. The SBSA watchdog is `WDOG_HW_RUNNING` — once armed it cannot be
cleanly disarmed — so the shutdown's stop attempt logs "did not stop!". The reboot completes in seconds, long
before the 10-min timeout, so it **never fires destructively** (`bootstatus=0`). Present on metal and USB alike
(platform + systemd default). We keep it — the RebootWatchdog is a real hung-shutdown safety net.
**Watch:** a non-zero `bootstatus`, or an unexpected mid-run reset, means it actually fired — revisit then.
