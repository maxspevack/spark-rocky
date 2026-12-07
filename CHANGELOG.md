# Changelog

All notable changes to **spark-rocky**. Format follows [Keep a Changelog](https://keepachangelog.com).
Releases are GPG-signed Live-USB images served at `gs://spark-rocky`, tagged `spark-rocky-live-<date>` and
published as GitHub Releases. Soft-launched and **unsupported** — a personal-repo release, provided as-is.

The release invariant is **served == tag == HEAD** (enforced by `scripts/07-verify-release.sh`, #35): the
bytes in the bucket match the git tag they were built from. Each release below names the kernel release it
ships (`uname -r`).

## [Unreleased]

### Added
- **Driver 620.85.02: the pin crosses from the 610 new-feature branch to the 620 LTS branch
  (2026-12-06, #83).** 610 had shipped nothing since 2026-08-03. The crossing A/B priced 620.85.02
  at 0.989× of 610.57.04 on the 0.8B lane and 595.112.13 at parity; the runbook's order named 595
  first and the decision was 620, the newest branch and an LTS one. Built on the box, the metal
  upgraded in place: doctor PASS, serve gate GATE-PASS on the generation-3 image, err/crit census
  unchanged at 18, zero Xid — `receipts/driver-bump-620.85.02-2026-12-06.txt`. The released image
  still carries 610.57.04; the image boot gate for this pin is owed until the box has a recovery
  stick.
- **64 KiB pages pass on 620.85.02 (2026-12-06, #65).** The runbook's step-4 reproducer, run at the
  bump on a 64k test kernel: a 5 GiB allocation, the page at 4 GiB − 64 KiB, 45 and 90 GiB
  allocations and a real vLLM serve with a 93.69 GiB KV cache, zero Xid. The same source with its
  single-submap path compiled out faults at 4 GiB − 64 KiB, the July signature. NVIDIA
  stopped splitting large DMA mappings in the 620 series (`nv-dma.c`, their Bug 6419127); the
  header guard #1269 describes is unchanged and no longer used to split. Same receipt. Admission
  followed the same day, in its own change (next entry).
- **620.85.02 admitted to `DRIVER_64K_SAFE`; the pin stays 4k (2026-12-06, #65).** The battery ran
  again on a 64 KiB-page build of the pinned kernel commit (`a48cbfc9`, the first 64k build of it):
  5, 45 and 90 GiB allocations, the page at 4 GiB − 64 KiB, a serve with a 94.48 GiB KV cache, zero
  Xid; the control build faulted at 4 GiB − 64 KiB — `receipts/64k-admission-620.85.02.txt`. The
  suite now requires such a receipt for every entry on the list (the reproducer's own lines from a
  64k run, and a control that faulted), and with a 64k pin it requires the receipt to name the
  pinned kernel commit. `580.173.02` left the list: it passed in July 2026 but no raw output was
  kept. Nothing ships 64k. The flip is no longer one line: a 4k and a 64k build of one kernel
  version share a release string, so the page size crosses by reinstall or at a kernel bump, and
  the image boot gate needs a recovery stick. NVIDIA/open-gpu-kernel-modules#1269 was closed by
  us on 2026-12-07.
- **64k against 4k, measured on a correct stack: a wash (2026-12-06, #65).** A-B-A on the 0.8B
  lane, 104 cells a leg, driver and kernel commit held constant: 64k at median 0.995× of 4k, the
  two 4k legs agreeing at 0.998, all three throttle-clean within 3–4 °C of the limit —
  `receipts/reproduce-Qwen3.5-0.8B-64k-vs-4k-2026-12-06.txt`. The June 2026 result (+2.3%) was a
  35B model on a stack carrying the defect; that model was not re-run. This is the measurement
  #65 has carried since #81 was folded into it. What it means for the direction is on #65.
- **The ≥4 GiB reproducer is in the repo, and the doctor has a detector for the class (#65).**
  `scripts/bigalloc2.cu` and `scripts/bigalloc-trial.sh` (builds it, gates on a 1 GiB health
  check, prints one identifying line per trial and any kernel-log line the trial caused).
  `validate.sh` gains a device-memory check, one 5 GiB `cudaMalloc` written end to end. On a
  driver built with the defect, the doctor's 8 GiB managed-memory check passed and the new check
  faulted in GiB 3: the managed check had been described as the detector since July and never
  was one.
- **Serving generation 3: dgx-vllm mirror tag `2026120501` (adopted 2026-12-06, #102).** vLLM
  0.35.0rc1.dev58, FlashInfer 0.7.6, torch 2.14.0, triton 3.8.0, transformers 5.24.1; digest
  `sha256:a7d15d04…eda45`, pinned in `config/serving-images.env` with the gen-2 coordinates kept on
  record. Validated on the 0.8B lane: serve gate GATE-PASS, then the 104-cell matrix at median
  1.07–1.08× gen 2 measured the same day (prefill about +14%, decode about +2%; the two gen-2 runs
  agree to 0.2%) and 1.08× the published entry — `receipts/reproduce-Qwen3.5-0.8B-gen3-2026-12-06.txt`,
  recipe `recipes/qwen3.5-0.8b-arena-2026120501.yaml`. The promoted recipes still name the gen-2
  tag; each moves with its own receipt. Known delta: vLLM now sizes an extensible KV cache after
  warmup, and Nemotron under the promoted recipe got 10–12 GiB where gen 2 gave 18.8 GiB.
- **Driver-branch crossing A/B, the #83 runbook's step 0 (2026-12-06).** The orphan tripwire fired
  on the 610 branch (no release since 2026-08-03). Same box, kernel, serving image, recipe and
  matrix, driver the only variable: 595.112.13 (production branch) at median 0.998–1.001× of
  610.57.04, 620.85.02 (LTS branch) at 0.989×, against a noise floor of 0.2% between two 610 runs —
  `receipts/reproduce-Qwen3.5-0.8B-driver-AB-610-vs-620-vs-595-2026-12-06.txt`. The #1269 header
  guard is unchanged on every candidate, which that receipt first read as "64k stays closed";
  the reproducer disproved that for 620.85.02 the same day and the receipt is corrected. This
  entry is the measurement; the pin move has its own entry.
- **The GB10 fused-MoE config, retested on gen 3 (2026-12-06, #8).** At kernel level the shelf
  config is worth +2.2% geomean over the default on vLLM 0.35 / triton 3.8, under the +3% ship
  rule; a control leg on the August image reproduces +3.6% the same day, so the runtime moved, not
  the box. vLLM 0.35 still requests the file by the same name, warns without it, and reads it from
  `VLLM_TUNED_CONFIG_FOLDER` — `receipts/moe-config-retest-gen3-2026-12-06.txt`. The file stays on
  the shelf, bound to its August receipt; `tuning/README.md` carries the caveat.
- **Kernel `6.18.66-clk` on Rocky 10.3 (drift-check 2026-12-05; metal validated 2026-12-06).** CLK pin
  moved to `ciq-6.18.y` tip `a48cbfc9` (6.18.42 → 6.18.66). The aarch64 config delta is small:
  `LIVEPATCH` on, `GPU_BUDDY` and `CXL_RAS` added, `DRM_LIB_RANDOM` gone, the FIPS version string moved.
  Driver stays 610.57.04; its open module builds against 6.18.66 unchanged. Gated on the metal one
  change at a time (Rocky 10.3, then the kernel): doctor PASS, serve gate GATE-PASS, err/crit census
  identical to 6.18.42 — `docs/build/dmesg-baseline.md`. The metal's `grub2` is held at the 10.2
  build (#104).
- **The tuning shelf: GB10 kernel configs, receipt-bound, auto-distributed (#8, 2026-08-12).**
  `tuning/vllm/` carries the fused-MoE config vLLM requests by name on a GB10 Nemotron serve
  (decode keys M=1,2,4,8, each re-race-validated; **+3.5% geomean over the default heuristic at
  kernel level**, receipt `moe-config-kernel-AB-2026-08-12.txt`). The Mamba
  `selective_state_update` config (13 keys, graph-free regeneration) was generated the same day
  and is held off the shelf pending its own kernel-level A/B (`tuning/README.md`). `registry.yaml`
  declares `tuning_subpath`, so sparkrun delivers the shelf to every consumer's registry checkout
  (registries added before this entry: re-add once — see `tuning/README.md`). It does **not** reach
  a Nemotron serve: at 0.3.1 and at 0.4.2 `sparkrun run` skips the copy to the local tuning cache
  for a recipe without `mods`, so nothing sets `VLLM_TUNED_CONFIG_FOLDER`; a recipe with `mods`
  gets the cache, the mount and the variable (#101; receipts `tuning-onserve-gap-2026-08-12.txt`
  and `tuning-onserve-retest-2026-12-06.txt`, the second with the cause and both controls).
  Admission mirrors PROMOTIONS:
  `tuning/TUNING.tsv` byte-binds every config to a committed receipt, CI-enforced both directions
  (`ledger_check` name-glob parameterized for it). The stock tuner cannot produce these configs
  on unified memory at this shape — the methodology and the four findings behind it are receipted
  in `moe-tune-gb10-decode-keys-2026-08-12.txt`; upstream filings (vLLM configs + tuner issue,
  Triton compiler-crash family, spark-arena registry PR) follow through the review gate.
- **The repo is a sparkrun registry (#88, 2026-08-10; namespace ratified in #90).** `sparkrun
  registry add https://github.com/maxspevack/spark-rocky` → `sparkrun run @spark-rocky/<recipe>`.
  Two tiers: `recipes/spark-rocky/` (official — admission requires a committed receipt in
  `receipts/` **plus** a byte-binding row in `PROMOTIONS.tsv`, CI-enforced in both directions) and
  `recipes/spark-rocky-experimental/` (hidden staging, resolvable by name). Everything at the
  `recipes/` root stays deliberately unserved (verbatim spark-arena mirrors, byte-guarded by
  `MIRRORS.tsv` — republishing their bytes under our namespace would misattribute them). The
  guarantee split is stated honestly: the registry is the convenient unpinned channel; the
  receipts are the pinned one. Registry mechanics proven end to end: the mods-resolution question
  answered at the sparkrun source level with a clean-host PASS (#91, qwen3.6-board promoted on
  it), and the full consumer loop receipted on the GB10 — registry add from the public URL with
  no trust grant, by-name resolution, serve to health 200, one real completion on the pinned
  runtime, clean teardown (#95, `receipts/registry-serve-nemotron-3-super-nvfp4-mtp-2026-08-10.txt`). A weekly CI
  cron keeps the ledger byte-checks running on a dormant repo.
- **sparkrun pin 0.3.1 → 0.4.2 (2026-12-06, #102).** Tag `v0.4.2` (593e3920), installed from PyPI;
  our #233 and #234 are in its ancestry. The registry gate (`registry add` from the public URL,
  `show` by name) passes from a clean home at both versions, and a real serve of the 120B recipe
  came ready under 0.4.2's own readiness wait (966 s cold). 0.4.x adds per-registry trust, and a
  registry added by URL starts untrusted: the 120B recipe (no hooks, no mods) served without a
  prompt, and the promoted 0.8B recipe (it has `mods`) served under `--trust` (HTTP-ready in
  264 s). Whether 0.4.2 applied that recipe's mod was not checked.
- **`scripts/install-sparkrun.sh` — the pinned harness install, verified end to end (#92, 2026-08-10).**
  One command from a bare host to the pinned sparkrun (`SPARKRUN_VERSION`, env-sourced from
  `config/serving-images.env` — no version literal in code, CI-enforced), self-verifying the
  installed version against the pin. Docs route through it; the superseded git-pin install form
  is gone (#93).
- **The Nemotron recipe is live in spark-arena's experimental registry, and the arena-v2 receipt
  is committed.** Upstream recipe-registry#19 merged 2026-08-07 (M5 complete, #82 closed): the
  recipe spark-arena.com serves for Nemotron-3-Super-120B NVFP4 MTP is ours. The full arena-v2
  profile run on that merged recipe is receipted in-repo (2026-08-10,
  `receipts/arena-v2-nemotron-3-super-nvfp4-mtp-1x-2026-08-10.*`): 28 cells, headline tg128
  d0/c1 = 25.34 ± 2.57 t/s on the shipped stack — statistically tied with board-best single-node
  (23.71 t/s at run time, inside this run's spread; N=3). The receipt states its own limits —
  templog capture failed, so no per-cell throttle verdicts — and the board submission itself is
  #87, pending arena account auth.
- **kdump armed on the metal, and it survives kernel bumps (#62, 2026-08-06).** `crashkernel=` persists via a
  metal-only cmdline-extras file consumed by `upgrade-metal.sh`, which also extracts and verifies
  the raw kdump `Image` on every kernel bump — a panic now yields a vmcore instead of a mystery,
  and a vmcore's *absence* is an affirmative not-a-panic discriminator (load-bearing in the #62
  GSP-crash case file).
- **Driver-bump hardening in `upgrade-metal.sh` (2026-08-06):** the CDI spec regenerates on every driver bump
  (a stale `/etc/cdi/nvidia.yaml` pinned to the old driver breaks every GPU container —
  hardware-proven 2026-08-06; the regeneration step was removed 2026-12-06, see Fixed), and the drift sensor is branch-aware (`DRIVER_BRANCH`-scoped
  matching plus the #83 orphan tripwire).
- **`docs/benchmark/` rewritten by reader question (#96, 2026-08-10):** router + fast path / proof /
  reproduce / ledger, with the consumption path (the registry) visible from the benchmark story.
  The README front door resolved its FIXME pass the same day: the "zero patches" claim scoped to
  **zero SOURCE patches** (CI-enforced, sabotage-calibrated) with configuration deltas owned
  honestly.
- **Console autologin gated on BEHAVIOR, not the file (#97, 2026-08-11).** The metal was installed
  2026-06-10; the 04 autologin bake landed 2026-06-12; `upgrade-metal.sh` carries no rootfs config —
  so nine releases shipped a drop-in the hardware never received while every gate verified the file
  in the image. `validate.sh` §7 now demands the outcome (a root session on tty1, honest boot-race
  note, file-presence demoted to a diagnosis aid) on every 05b boot-gate pass. Metal fixed live; behavior
  PASS on four observations (the apply-time getty restart + three cold boots); docs restored to the autologin claim with `root`/`rocky` as fallback.
- **qwen3.5-0.8b promoted to the official registry tier (#94, 2026-08-11).** The v1-form variant
  cannot serve under sparkrun 0.3.1 (its rendered command ends in a dangling backslash — verified
  through the pinned library); the v2 re-expression keeps flag semantics verbatim and promotes with
  its byte-binding PROMOTIONS.tsv row and a sparkrun serve receipt (health 200, real completion on
  the pinned gen-2 build, failed first attempt recorded honestly). The suite's YAML parse gate now
  covers BOTH registry tiers.
- **nvidia-persistenced + the `/dev/nvidia-uvm` node baked into the image (#98, 2026-08-11).**
  CDI container launches (sparkrun's path) stat host device nodes before any hook runs, and the
  `nvidia_uvm` module loading at boot does not create the node — `nvidia-modprobe` does. On the
  metal this failed the first CDI serve that didn't ride a legacy `--gpus all` container's node
  creation (#94's receipt carries the incident); the image shared the gap. 04 now bakes the metal's
  proven unit + drop-in byte-identically (also the #62 GSP mitigation riding the image for the
  first time); `validate.sh` gates both as behavior on the booted artifact. The end-to-end
  fresh-image gate (boot → install-sparkrun → registry serve health 200) remains #98.
- **Driver branch policy decided and mechanized (#83, Max-signed 2026-08-06).** Posture: stay on the
  610/NFB line deliberately; treat "no formal support commitment" as a sensor problem. Three
  mechanisms are the policy: the drift sensor's **orphan tripwire** (pinned branch quiet ~120 days
  while siblings ship → WARN + drift exit, files the weekly issue; falsification-tested against
  dead branch 590), the **#1269 ≥4 GiB reproducer at every driver bump** (build.md step 2a — a
  quietly-shipped fix becomes `DRIVER_64K_SAFE` admission evidence the day we touch it), and the
  **branch-transition runbook** (`docs/build/branch-transition.md`) whose mandatory step 0 is the
  crossing A/B on then-live candidates — 595-vs-610 is deliberately NOT pre-priced. 580 remains the
  contingency of record (−10.4%, receipt 2026-07-31). The unsourced "Jun 2028" LTSB date is removed
  from the branch table (NVIDIA publishes no per-branch dates).
- **The booted-artifact gate is a script and a mandatory release step (#86, `scripts/05b-boot-gate.sh`).**
  What ran by hand three times on 2026-08-05 is now mechanism: flash the candidate to the recovery
  stick (target resolved by identity — the one unmounted USB disk — never by device letter), arm it
  (WiFi profile + ssh key + a self-return unit so a dark boot recovers the metal unattended), BootNext
  via the #47-pinned ESP GUID, run the doctor on the booted image over its own radio, return to the
  metal, verdict. Refuses a busy box (shared-box arbitration) and a box not on the metal. Six
  `make test` invariants hold its rules; `docs/build/build.md` step 2b makes it blocking: no
  `BOOT-GATE: PASS`, no signature.

### Fixed
- **`upgrade-metal.sh` died on a driver bump (found 2026-12-06, the first since the step was added
  on 2026-08-06).** It regenerated the static CDI spec before the reboot; `nvidia-ctk` needs NVML,
  and NVML refuses while the loaded module is the previous driver. The run stopped after the
  userspace swap and before the initramfs rebuild. The step is gone rather than moved:
  nvidia-container-toolkit 1.20.2 writes `/run/cdi/nvidia.yaml` at every module load, which makes
  a static `/etc/cdi/nvidia.yaml` redundant and the only copy that can go stale. The static spec
  was removed from the metal, and every GPU launch since ran on the generated one: nine boots,
  two kernels, two drivers. The doctor now requires at least one spec and fails on any spec that
  does not name the running driver.
- **`upgrade-metal.sh`: an interrupted or failed run no longer leaves the metal in between
  (2026-12-06).** Four repairs, proven together by a round trip on the metal through the script
  itself (620.85.02 → 610.57.04 → 620.85.02: `UPGRADE-METAL-OK` both ways, doctor PASS and
  `rpm -V` clean after each reboot). The dispatch decides "driver change" from three witnesses,
  the userspace library on disk, the userspace rpm record and the `.ko` on disk, so a
  half-finished bump is finished by a re-run; before, the library alone decided and the re-run
  was refused as "nothing to upgrade". The
  kernel, kmod and userspace rpms go through one function (install, reinstall of an identical
  build, or downgrade on a rollback, with every repository disabled) that checks the record
  afterwards, and the kmod step checks that the `.ko` now on disk is the pinned version. The
  initramfs is built beside the old one, checked (size, zstd magic, the pinned driver's GSP
  firmware inside) and only then moved into place, the old one kept as `.prev`; before, dracut
  wrote over the only copy. A page-size change at an unchanged kernel release is refused: the
  two builds share a release string.
- **The metal's driver-userspace rpm record went stale on every driver bump (#77).**
  `upgrade-metal.sh` installed userspace with the `.run` and left the previous
  `nvidia-driver-userspace` record in place; the metal carried a 610.43.03 record over 610.57.04
  files from August to December 2026 while the doctor's "rpm-owned" check passed. The script now
  lays 02c's rpm over the `.run` install (checked before anything is changed), and the doctor
  compares the rpm's version with the running driver.
- **The doctor reported the driver from the file on disk, and its exit status said nothing.**
  It read the version with `modinfo`, which answers from the `.ko` whether or not it is loaded;
  it now reads the loaded module. It now exits non-zero on a FAIL, so `validate.sh && next` stops.
- **`check-throttle.sh` dropped decimal GPU temperatures.** 620-series drivers report them
  (`41.44`), and the summary printed `max temp=NAC`. The verdict was unaffected; it reads
  slowdown and T.Limit. Suite test added. The same day `templog.sh` and the check's T.Limit
  parser were found to do the same to a decimal T.Limit; both now keep the dot.
- **A stale build tree of the other page size passed the build-environment gate.** The gate
  compared kernel release strings, and a 4k and a 64k build have the same one. It now reads the
  page-size symbol from the built config, and `05` reads it from the config inside the image.
- **The CLK kernel build could not run from 2026-08-06 to 2026-12-06.** The 2026-08-06 change that
  fetches the CLK source as git objects never installed git in the build container, so `01` died at
  the fetch (`git: command not found`). No build ran in that window, so nothing shipped broken. `01`
  now installs `git-core` and fails closed without it; a suite invariant holds both.
- **The image shipped no time sync (#103, 2026-12-05).** Neither chrony nor systemd-timesyncd was
  installed, so the clock free-ran on the RTC: the metal was 3.8 s off after 45 days of uptime. `04`
  now installs chrony and enables `chronyd` fail-closed, `05` gates the release on both, and
  `validate.sh` gates the outcome on the booted artifact (a synchronized clock, when a default
  route exists). The metal got the same fix by hand the same day.
- **The test suite's exit gate had been fail-open since 2026-08-06.** Thirteen invariants were
  appended *after* the `RESULT` tally and exit line — their FAILs printed, the suite exited 0
  regardless. Repaired 2026-08-10 and sabotage-verified in both directions, and the class is now enforced
  rather than remembered: a tail guard fails the suite if anything sits after the gate.
- **A signature bypass in `flash.sh` (fixed 2026-08-06):** gpg reports VALIDSIG on a clearsigned CHECKSUM even with
  unsigned text *prepended*, and `flash.sh` verified the signature but parsed the container — so a
  hostile mirror (a documented arg), bucket write, or proxy could choose both the image name and
  its expected sha past a "Good signature", with the unvalidated name feeding a root `curl -o`.
  Reproduced end to end against the live 20260805 artifact. Now only the `--decrypt`-extracted
  signed body is parsed, the name is validated as a filename, and the release gates bind to the
  signed bytes. The same commit closed a Python-injection path in `drift-check.sh` (third-party
  JSON was interpolated into a `python3 -c` string on the box that holds the signing key).

## [spark-rocky-live-20260805] — 2026-08-05 · `6.18.42-clk` (4k pages) — WiFi works, and the artifact boots before it ships

### Added
- **Kernel `6.18.42-clk` + open driver `610.57.04` (drift-check 2026-08-05).** CLK pin moved to
  `ciq-6.18.y` tip `2ce61a3b` (6.18.39 → 6.18.42); driver taken from NVIDIA's same-day four-branch
  release wave of 2026-08-03 (610.57.04 / 595.91.07 / 580.178.04 / 595.44.x — the security-bundle
  signature), `.run` sha TOFU-pinned with the embedded `--check` verified. **#1269 verified NOT fixed
  in 610.57.04** — the unguarded `#else` arm is intact — but NVIDIA's own comment now tracks an internal
  "Bug 5401803" migrating DMA submaps to `sg_chain()`, re-architecting away the mechanism the defect
  lives in. `DRIVER_64K_SAFE` unchanged: 610.57.04 has not earned 64k admission.
- **The booted-artifact gate — this is the first release validated as a booted image before publishing.**
  The candidate was flashed to the standing recovery drive, booted one-shot via `efibootmgr -n`
  (BootNext, self-reverting; #47's pinned ESP GUID keeps the firmware entry stable across re-flashes),
  and validated **over its own WiFi radio**: the doctor ran end-to-end on the booted artifact — CUDA
  kernel, 8 GiB managed memory, boot hygiene, and validate.sh section 6 with a 16-AP scan. Four releases
  shipped a dead radio because no gate ever booted the artifact we published; this gate ends that class.
  Formalization as a permanent release step is tracked in the repo issues.
- **`write-usb` accepts USB-SSD targets behind an explicit opt-in + a mounted-check.** The `RM=1` guard
  refused the first real recovery drive (a 256 GB SSK portable SSD — USB SSDs present as fixed disks).
  `TRAN=usb` stays mandatory; `RM=0` now requires `WRITE_USB_ALLOW_NONREMOVABLE=1` **and** zero mounted
  filesystems on the target, so a mounted archive drive is structurally untargetable even with the
  override set. Live-exercised both ways (refusal and 267 MB/s write) on the box.
- **`gcc` + `python3-devel` explicit in the rootfs** — torch-inductor JIT compiles against `Python.h`
  at serve time; the image now carries what the serving stack needs without a post-boot dnf.
- **The 64k/driver trade, measured and documented (#65, #80, #81).** 64 KiB pages and the current NVIDIA
  driver branches are mutually exclusive on this hardware: a mis-scoped `CONFIG_ARM64_4K_PAGES` guard leaves
  the 64k DMA-submap size 2 MiB-misaligned, so every GPU mapping ≥ 4 GiB carries an unusable page just below
  each 4 GiB boundary. Root-caused, reduced to a ~10-second reproducer, and reported upstream as
  [NVIDIA/open-gpu-kernel-modules#1269](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1269)
  with a one-hunk patch. Alignment proven causal by a non-monotone sweep (65488 faults between two passing
  values). 580.x is clean; 590/595/610 all fault.
- **WiFi is usable for the first time — the image shipped a radio it could not drive (#84).** Base
  `NetworkManager` has no WiFi support on RHEL-lineage: the device plugin is in `NetworkManager-wifi`
  (`libnm-device-plugin-wifi.so`) and association needs `wpa_supplicant`. Neither is a hard `Requires`, and
  `02` runs with `install_weak_deps=False`, so neither was ever installed. NM reported `wlP9s9`
  `unavailable` and scans returned nothing, through four releases (20260706–20260723). **#64 shipped the
  mt7925 firmware and was validated as "radio inits at boot, link up" — both kernel-side events that were
  true the entire time the radio was unusable.** Firmware without userspace is not WiFi support.
  `04` now installs both packages behind two fail-closed guards and sets `wifi.powersave=2`.
- **The #64 miss encoded as tests, and the tests proven to fail (#84).** `05` gains five fail-closed
  release gates checking mt7925 firmware **and** both packages **and** the device plugin **and** the
  powersave default — firmware and userspace verified together, since either alone is useless.
  `validate.sh` gains section 6, whose runtime gate is that NM can *manage* the radio (`state !=
  unavailable`) and that **a scan returns at least one AP**; link-up is explicitly not accepted. 11 new
  `make test` invariants (142 → 153). Functionally stripping the fix produces 11 failures — verified, after
  a first version of the invariants passed with the fix removed because they matched strings in their own
  comments (the tautological-test class from the #70 audit).
- **WiFi powersave off by default, measured (#84, 2026-08-03).** Controlled A/B on the metal with wired held
  down throughout: gateway RTT **3.82 ms** powersave-off vs **15.72 ms** powersave-on, confirm leg 3.72 ms —
  a reproducible ~4.2× penalty, wrong for a headless box driven over SSH.
- **64k locked in as the committed direction, held by a fail-closed gate (#65, #81).**
  `config/versions.env` now declares `DRIVER_64K_SAFE` — the driver versions *proven* correct under
  `CONFIG_ARM64_64K_PAGES` on this hardware — and `05` **refuses to package a 64k image on any driver not on
  that list**. The shipping `610.43.03` is deliberately absent (it carries the #1269 defect); `580.173.02` is
  present and measured. Effect: flipping `PAGE_SIZE=64k` today aborts at packaging instead of shipping a
  faulting appliance, and when #1269 lands the whole change is two reviewable lines. Verified on all three
  real combinations (`4k`/610 packages, `64k`/610 refuses, `64k`/580 packages); four `make test` invariants
  hold it, including one that fails if the shipping driver is ever added to the safe list without earning it.
  A driver earns a place only by passing a ≥ 4 GiB allocation test on this hardware.
- **`expandable_segments` priced: it is free (#81, 2026-07-31).** 104-cell A/B at 4k against the default
  allocator, both legs throttle-CLEAN: median **0.999×** (decode 1.002×, prefill 0.996×, 8 cells faster /
  7 slower). So it is the right recommendation for PyTorch users on 64k, and still not an appliance default —
  it protects only PyTorch-allocator memory; llama.cpp / TensorRT-LLM / custom CUDA ≥ 4 GiB still fault.
- **Driver-only A/B receipt: the 580 fallback is rejected on evidence.** 64k *does* work on `580.173.02`
  with no patch and no workaround (real vLLM serve, 91.38 GiB KV cache, zero Xid) — but 580 measured
  **0.896× (−10.4%) full-matrix median** against 610.43.03 at identical 4k page size, 94/104 cells slower and
  none faster, throttle-CLEAN both legs. Trading ~8 points of median throughput for a +2.3% page-size win is
  a net loss. Receipt `reproduce-Qwen3.5-0.8B-driver-AB-580-vs-610-2026-07-31.txt` + matrix CSV.
- **First community-registry contribution filed (#75, 2026-07-27):**
  [spark-arena/community-recipe-registry#12](https://github.com/spark-arena/community-recipe-registry/pull/12)
  — the Nemotron-3-Super-120B single-node recipe (board-best lineage, nst=3, the
  `gpu-memory-utilization` 0.88 engine-init fix) + README — **merged 2026-08-04**, the first upstream
  recipe contribution. The experimental-tier conversion was filed 2026-08-05 as
  [spark-arena/recipe-registry#19](https://github.com/spark-arena/recipe-registry/pull/19), gate-proven
  end-to-end against the registry's current `:latest` (vLLM 0.26.1rc1) and sparkrun 0.2.40/0.3.0/0.3.1. The registry
  had no recipe for this model; the recipe pins the tested dgx-vllm tag and links the committed
  receipts.
- **The frontier result (#74, 2026-07-25):** Qwen3.6-35B-A3B-NVFP4 + MTP decomposed by a five-probe
  grid, every probe throttle-CLEAN — checkpoint format is worth **+48%** (`nvidia/` ModelOpt vs the
  compressed-tensors quant swap; different vLLM NVFP4 kernel path) and `num_speculative_tokens` 2→3
  another **+19%**: fresh-serve probe (N=3) **109.1 `tg128 (c1)`**. The
  cutlass MoE backend is oracle-rejected for both quant formats on the pinned build (evidence on #74).
  Winner config committed: `recipes/qwen3.6-35b-a3b-nvfp4-mtp-nst3-2026072302.yaml` (since superseded by the board-lineage receipt config — see Removed). The full v2
  matrix on the winner beats the first cut in 24/28 cells — indicative only (throttle-gated); the
  receipt landed via the chunked protocol (next bullet).
- `docs/benchmark/reproduce-pipeline.md`: the 35B-class **two-step sparkrun flow** and three sparkrun
  0.2.40 defects found live (#74): the one-shot's too-short readiness wait, `stop --all` leaking serve
  containers, and **resume-state returning a prior run's numbers on repeat measurements** (`--fresh`
  does not clear it; clear `~/.cache/sparkrun/benchmarks/` before every measured run).
- **The frontier receipt (#74, 2026-07-25)**: all 28 official v2 cells on the **board's own recipe
  lineage** (its top two vLLM entries, both verified single-node; marlin MoE + async-scheduling +
  nst=3/triton draft) with **zero throttle samples** — the first receipt through the chunked protocol;
  both sustained attempts had been discarded THROTTLED. Headline `tg128 (c1)` N=5 = 100.1 ± 6.2;
  two clean serves at means 100.1 (N=5) and 118.3 (N=3) vs the board's single-node field 102–119 —
  overlapping ranges, statistically indistinguishable from the field. Receipt `reproduce-Qwen3.6-35B-A3B-NVFP4-mtp-2026-07-25.txt` + matrix CSV; recipe committed
  (`recipes/qwen3.6-35b-a3b-nvfp4-board-2026072302.yaml` — the published v1 form fails under sparkrun
  0.2.40, `{{…}}` escaping; the variant is a syntax-only conversion).

- **The flagship result (#73, 2026-07-25/26)**: Nemotron-3-Super-120B-A12B-NVFP4 single-node.
  Premise corrected with evidence — the board-best 23.71 "no-MTP" entry runs MTP nst=1 in its own
  recipe; the true no-MTP baseline (16.48 ± 0.002) reproduced; MTP worth +41–56%.
  Headline receipt `tg128 (c1)` N=5 = **23.57 ± 1.74 CLEAN — statistically tied with board-best
  single-node**; 14/28 official cells receipt-grade, the other 14 = the **measured per-cell cooling
  boundary** (a 120B's deep cells throttle on this box — all but the five heaviest re-attempted
  as single cells from cooled starts and still throttled; every trace archived).
  Two receipts + matrix CSV + the receipt config recipe
  (`recipes/nemotron-3-super-120b-a12b-nvfp4-mtp-nst3-2026072302.yaml`). Campaign cost one silent
  hard hang after ~10 h at the thermal edge (no oops/panic captured; evidence → #62; required a
  physical power cycle).

### Changed
- **The 610 "EOL Aug 2026" claim is retracted.** It appears nowhere in NVIDIA's lifecycle documentation:
  New Feature Branches carry **no formal support period at all** (Production ≈ 1 year, LTSB ≈ 3 years),
  and 610 is demonstrably active (610.57.04, 2026-08-03). The docs and the branch table now state the
  real exposure — an NFB can stop without notice — instead of a phantom date. Driver branch policy stays
  an open decision, unforced by any clock.
- **sparkrun pin: fork-commit "0.3.0-alpha" → published PyPI `0.3.1`.** The 2026-07-27 alpha commit-pin
  (`5371f74`) turned out to PREDATE the #225 IB existence-guard (`df8e840`, 2026-07-14) it was adopted
  for, and its self-reported "0.3.0" masqueraded as the release — a live gate failure was nearly
  reported upstream as a released-regression before the wheel/tag/ancestry checks killed the premise.
  Lesson encoded: verify the fix you pin FOR is an ancestor of the commit you pin, and a version string
  is not a release identity.
- `docs/build/platform-deltas.md` page-size section rewritten as a **trade** rather than a reversal: the
  branch table now carries measured relative performance, the three routes to 64k are priced (580 rejected,
  `expandable_segments` the only live candidate, the patch unshippable under zero-patch), and the June 2026
  64k perf win is caveated as having been measured on a stack carrying the defect.
- **The 64k re-measure has no result, and the docs say so.** A 64k leg on a correct-by-workaround stack ran
  the full matrix on 2026-07-31 and **throttled** (4 slowdown samples, −2 °C headroom, 87 °C peak); the #43
  gate discarded it rather than report it. 64k's *magnitude* stays plausible-and-unproven; the redo needs the
  chunked protocol (#81). Recorded in `platform-deltas.md` and `scoreboard.md` chapter 3 — a discarded
  measurement is a published fact here, not a silence.
- **Every reported benchmark number carries its measurement date.** `proof.md` and `scoreboard.md` parity
  tables gained an explicit *measured* column (2026-06-10 baselines, 2026-07-24 gen-2 re-proof), and
  `proof.md` states the rule: an undated figure in this repo is a bug, and the receipt is the resolution.
- README and `docs/build/software-stack.md` note that 610 is a preview branch (EOL Aug 2026) carrying the
  defect, and that the 580 fallback costs 10.4%.
- **Benchmark docs restructured as the story** (`proof.md` → `scoreboard.md` chapters 1/2/3): parity
  (the host is invisible) → the frontier (current meta, in the band — config moved the numbers, never
  the host) → discipline (the #43 throttle gate, the GB10's sustained-sweep cooling ceiling, the
  chunked receipt protocol, the ~6% warm-box penalty).
- **sparkrun default 0.2.40 → 0.3.0-alpha (2026-07-27)**, commit-pinned from the fork mirror
  (`serving-images.env` `SPARKRUN_VERSION`/`SPARKRUN_COMMIT`): the maintainer converges fixes on the
  0.3.x line (the #225 IB guard, the v1 `{{…}}`-escaping fix, the resume `--fresh` path); defect
  status re-verified against the alpha in `reproduce-pipeline.md`.
- **Docs currency pass (2026-07-27, full-corpus review):** gen-2 serving coordinates in
  `software-stack.md` (the runtime confound recorded as closed-2026-07-24, #71), the `01`→`04`
  pipeline table corrected to the clk default + rpm reality, README "What's proven" carries the two
  frontier receipts, `platform-deltas.md` L5 closed by evidence (parity receipts answer the EAS
  question; #41 precedent), the chunked receipt protocol documented
  (`reproduce-pipeline.md` + `scripts/README.md`), prose version-pins removed in favor of
  pin-file references, stale `.38-clk` examples and the purged-receipt citation replaced with the
  gen-2 receipt.

### Removed
- Superseded / non-story benchmark artifacts (git history retains everything): the June target-backlog
  snapshot table (rows were closed/superseded issues), the caveated `.38-clk` receipt + CSV (its
  question is answered by the throttle-CLEAN gen-2 receipt on the shipped `.39-clk`), and the
  LFM2.5-350M single-cell row + receipt + recipe + published-raw (single-cell, below the parity bar).
- `recipes/qwen3.6-35b-a3b-nvfp4-mtp-nst3-2026072302.yaml` — the intermediate probe-winner config,
  superseded same-day by the board-lineage receipt config above (probe intermediate, never backed a
  receipt).

## [spark-rocky-live-20260724] — 2026-07-24 · `6.18.39-clk` (4k pages) — benchmark provenance

**The benchmark-provenance release: parity re-proven on a runtime anyone can pull byte-identically.**
Kernel, driver, and platform firmware are unchanged and remain upstream-latest (`6.18.39-clk` ·
610.43.03 · LVFS-current, all drift rows MATCH); the payload delta is a fresh Rocky 10.2 userspace at
build time and the serving/benchmark stack maturing around the image.

### Added
- **Serving pins, generation 2** (#71): the benchmark runtime now pins a **permanent dated
  [`spark-arena/dgx-vllm`](https://github.com/spark-arena/dgx-vllm) mirror tag + digest**
  (`config/serving-images.env`; vLLM 0.23.1, FlashInfer 0.6.15) — the "spark-arena pins no vLLM
  version" confound is closed from our side. The June digests stay as the receipt-era baseline.
- **Parity holds on the current runtime**: full 104-cell 0.8B matrix on `6.18.39-clk` + the pinned
  image — **median 1.010× vs published** (decode 1.010×, prefill 1.011×), throttle-check CLEAN
  (`receipts/reproduce-Qwen3.5-0.8B-gen2-2026-07-24.txt`). The June prefill deficit (0.75–0.93×) is
  thereby proven **vLLM-version drift, not the host**; #18 narrowed to one localized residual.
- **The board's own harness validated on this host** (#72): sparkrun 0.2.40 end-to-end — registry
  recipes, serve orchestration, the official spark-arena-v2 profile through llama-benchy 0.4.0,
  `arena --local-test` account-free. Divergences documented (`docs/benchmark/sparkrun-harness.md` — since merged into `docs/benchmark/reproduce-pipeline.md`);
  one real upstream bug found and filed with root cause:
  [spark-arena/sparkrun#225](https://github.com/spark-arena/sparkrun/issues/225).
- **Drift sensor `SERVING` row** (#24/#71): the mirror-tag pin's age is watched (INFO under 31 days,
  DRIFT past a month) — validated locally and in a live Actions run.

### Changed
- **`serve-gate.sh` drops page caches in preflight**: on unified memory `cudaMemGetInfo` reports
  `MemFree`, so a large image pull before the gate starved vLLM's startup check (hit live during #71).
  The gate is now deterministic regardless of what ran before it.
- **Docs currency pass**: all index/benchmark docs reflect the above; the gen-2 recipe variant is
  committed (`recipes/qwen3.5-0.8b-arena-2026072302.yaml`); `THIRD_PARTY.md` is the supply-chain map
  (prose-pin rule, test-enforced) with the spark-arena ecosystem forked and mirror-synced.

## [spark-rocky-live-20260723] — 2026-07-23 · `6.18.39-clk` (4k pages) — everything as RPMs

**The release-engineering release: every byte on the box answers to `rpm -qf`.** The kernel, the open
NVIDIA modules, the driver userspace + GSP firmware, and the WiFi firmware are all dnf-installable
packages — built by the pipeline or pulled from Rocky — vended next to the image and bound into the
signed CHECKSUM. Plus a stay-current kernel bump and two full-repo review passes.

### Changed
- **Kernel `6.18.38-clk` → `6.18.39-clk`** (`CLK_COMMIT` → `ceb41d6`, the drift sensor's trigger, #69).
  A routine 6.18.y stable bump: the `01` SIGNAL-READOUT is symbol-for-symbol identical to `.38`;
  serve-gated on the metal. Parity remains benched on `.38-clk` (#61) + the June stock host.
- **The kernel ships as an RPM** (#59): built in one `binrpm-pkg` invocation (`Release=1`
  deterministic), dnf-installed into the image and onto the metal — **`rpm -q kernel` is truthful on
  the booted box**; NEVRA in the manifest + provenance stamp; served from the bucket, CHECKSUM-bound,
  `07-verify`-enforced. NEVRA note: rpm forbids dashes in `Version`, so `6.18.39-clk` sanitizes to
  `kernel-6.18.39_clk-N` in the package name only; uname/module paths//boot names keep the true `-clk`.
- **The NVIDIA stack is RPM-owned** (#77): `kmod-nvidia-open-<kver>` (the open `.ko` set + the boot
  auto-load config; kver in the Name for kernel-style coexistence) and `nvidia-driver-userspace`
  (the `.run` payload incl. GSP firmware, packaged from the ground-truth path-diff of the actual
  install — self-regenerating per driver bump). glvnd comes from Rocky's `libglvnd-*` rpms, not the
  installer (rpm itself caught the first attempt's file conflict on the metal — working as designed).
- **MT7925 WiFi/BT firmware, rpm-pure** (#64): stock Rocky `mt7xxx-firmware` + `wireless-regdb`, with
  `FW_LOADER_COMPRESS_ZSTD` enabled (the actual root cause — the "platform early-probe quirk" was a
  misdiagnosis); the radios initialize at boot (dmesg census 19 → 18, the radio-failure class gone).
- The doctor gains the 8 GiB managed-memory check (#63) and the three rpm-ownership checks; the full
  #70 audit landed (33 findings fixed, a 559 GB metal debris purge, build-speed work: single-invocation
  binrpm, dnf-cache mounts, per-stage timing); two independent full-repo reviews (scripts + docs)
  fixed 1 doc-CRITICAL + 22 MAJORs — incl. fail-closed config asserts on the two documented mines,
  a no-eval `07-verify` with a pinned signature fingerprint, and a single-release vend gate in `06`.

### Validated
- Metal in-place upgrade via the dnf/rpm path (`6.18.38-clk` → `6.18.39-clk`), rebooted: `rpm -q`
  truthful for kernel + kmod + userspace, doctor PASS (incl. vectorAdd + the full-8-GiB managed-memory
  round-trip), dmesg gate PASS (19 → 18, every delta explained), **vLLM serve-gate GATE-PASS** (#67).
- The image: rootfs fully rpm-owned with fail-closed verifies at every install; `IMAGE-VERIFY-OK`.

### Notes
- Supersedes [spark-rocky-live-20260717b]. Same `served == tag == HEAD` gate (`07-verify`, #35), now
  also binding the three served rpms.

## [spark-rocky-live-20260717b] — 2026-07-17 · `6.18.38-clk` (4k pages) — 64k reverted

> **Correction (2026-07-22):** the "kernel regression from `6.18.37`" root cause below was **falsified** —
> the exact June stack (kernel `6.18.35` + 64k + driver `.02` + June firmware), fully restored, still
> faults. Kernel/driver/firmware exonerated; it is a CUDA-level large-allocation fault under 64k, hunt
> deferred ([#68](https://github.com/maxspevack/spark-rocky/issues/68)). The 4k revert stands as the
> resolution. Entry below preserved as written.

**Page size reverted to 4k; this is a correctness fix over 20260717.** A kernel regression from `6.18.37`
on faults the **vLLM serve** under 64k pages — a GPU Xid 31 MMU fault in the ~90 GB KV-cache allocation
([#65](https://github.com/maxspevack/spark-rocky/issues/65)). It shipped undetected in four 64k releases
because validation only ran `vectorAdd`, which never touches the large-allocation path. `6.18.38`/4k serves
clean; the CLK kernel and driver are otherwise unchanged from 20260717.

### Changed
- **`PAGE_SIZE=64k` → `4k`** ([#66](https://github.com/maxspevack/spark-rocky/issues/66)). uname stays
  `6.18.38-clk`; `getconf PAGESIZE` is now `4096`. The 64k concurrent-serving win (measured on the
  then-working `6.18.35`) is real but currently unreachable — parked behind the regression, restored once
  `6.18.35→.37→.38` is bisected and fixed upstream ([#68](https://github.com/maxspevack/spark-rocky/issues/68)).
- Docs reframed (`platform-deltas`, README, `proof`, `software-stack`, `build`, `running`, `scoreboard`):
  64k is a reverted tuning choice, not the current default.

### Validated
- Isolated by same-box single-variable A/B on the GB10 (see #65): `6.18.34`/4k, `6.18.38`/4k both **serve**;
  `6.18.38`/64k **faults**; `6.18.35`/64k served in June. Kernel source, driver, and firmware all controlled
  out. This release's image was **serve-gated** — the pinned `vllm-node` brought up on it, `/health` 200 with
  the KV cache allocated, before signing ([#67](https://github.com/maxspevack/spark-rocky/issues/67)).

### Notes
- Supersedes [spark-rocky-live-20260717], which ships the 64k serve regression and is withdrawn. Same
  `served == tag == HEAD` gate (`07-verify`, #35).

## [spark-rocky-live-20260717] — 2026-07-17 · `6.18.38-clk` (64k pages) — the CLK release · **SUPERSEDED (#65: 64k serve regression)**

**The shipped kernel is now the CIQ Linux Kernel.** `KERNEL_SOURCE=clk` is the default, pinned to the
public GPL [`ctrliq/kernel-src-tree`](https://github.com/ctrliq/kernel-src-tree) `ciq-6.18.y` @ `b1a607d`,
built unmodified with its own aarch64 config — and the kernel says so itself: `uname -r` → **`6.18.38-clk`**
(the lineage suffix, `.el9`-style), the GRUB menu reads `Rocky + 6.18.38-clk (GB10)`, and the provenance
stamp carries `kernel_source=clk` + the exact commit. Stock kernel.org stays one pin-flip away
(`KERNEL_SOURCE=kernelorg`) — it is where the parity receipts were recorded, and both trees run the GB10
with zero patches carried by this repo.

### Changed
- **CLK default + lineage identity.** The kernel release is derived (`make kernelrelease`) and propagates
  through the fail-closed `build.env` handoff into every stage — modules dir, vermagic, vmlinuz name, GRUB,
  and the `05` stamps (`kernel_source=`, `clk_commit=`). The uname doctrine is refined, not reversed:
  lineage rides uname; config properties (64k) never do.
- **The refresh trigger is CLK, not kernel.org.** `drift-check` fires on `ciq-6.18.y` moving past
  `CLK_COMMIT`; kernel.org is demoted to an INFO row (context for how far CLK trails upstream).
- **Fully current at cut time, verified zero-pending** (image and metal): Rocky 10.2 userspace current
  (`dnf check-update` = 0 in the image rootfs and on the box) and **platform firmware current via stock
  fwupd/LVFS — UEFI `0x02009b0b` + EC `0x03000508` applied**, `fwupdmgr get-updates` clean. The new SoC
  firmware resolved six long-standing platform `err/crit` lines (see `docs/build/dmesg-baseline.md`).
- **#60 fixed:** the ESP GUID pin + backup-GPT relocation moved from sgdisk (fail-open: gdisk uninstallable
  on the metal, three silently-unpinned flashes) to **sfdisk, fail-closed, read-back-verified**.
- **Secure Boot posture documented** (`running.md`/`install.md`/`build.md`): SB must be disabled (unsigned
  custom kernel; signing machinery deliberately neutralized for reproducibility); the release's trust
  anchor is the GPG-signed artifact, not boot-chain attestation.

### Validated
- The CLK path was validated end-to-end on the GB10 before the flip (the 2026-07-17 overnight session,
  #52/#54): boot, open driver 610.43.03 loaded, CUDA, and an 8 GiB `cudaMallocManaged` round-trip —
  which also proved `DEVICE_PRIVATE` is **not load-bearing** on the coherent GB10 (`pageableMemoryAccess=1`).
- This release's image: built clean (the `MODULE_SIG_ALL` fix in-pipeline), metal upgraded in place to
  `6.18.38-clk` (kernelorg `6.18.38` kept as the GRUB fallback), rebooted on the new firmware: `nvidia-smi`
  + GSP live, CUDA `vectorAdd` PASS, dmesg census **22 → 19** with every direction-change explained.
- Parity receipts remain recorded on the stock-mainline host, qualified in `proof.md`/`software-stack.md`;
  benchmark validation of the CLK default is queued as #61.

### Notes
- Supersedes [spark-rocky-live-20260716]. Same `served == tag == HEAD` integrity gate (`07-verify`, #35).

## [spark-rocky-live-20260716] — 2026-07-16 · `6.18.38` (64k pages)

A stay-current release (#58): same thesis — Rocky 10.2 + a stock upstream 6.18 kernel + the open NVIDIA
driver, **zero carried patches**, 64k pages — with the driver moved to the latest upstream point release and
the `.run` brought under the same pinned-hash discipline as the kernel tarball.

### Changed
- **NVIDIA open driver → `610.43.03`** (from `610.43.02`; upstream published 2026-07-07). The open-module
  source delta is one upstream commit: version headers + a DisplayPort connector fix (`dp_connectorimpl.cpp`),
  dormant on this compute-only image (`nvidia-drm.modeset=0`). GSP firmware rides the driver → `610.43.03`.
  Kernel stays `6.18.38` (still the latest 6.18.y longterm at cut time); Rocky `10.2` + `CUDA_VER=13-0`
  unchanged.
- **The driver `.run` is now hash-pinned** (`DRIVER_SHA256` in `versions.env`), closing the asymmetry with
  `KERNEL_SHA256`: NVIDIA publishes no signed checksums for the `.run`, so the pin is trust-on-first-download
  (TLS + the `.run`'s embedded `--check` self-test, both verified at bump time) — and `02b`/`02c` fail closed
  on any mismatch, so every rebuild consumes byte-identical driver input. `make test` grows 56 → 60 (pin
  format + both consumer gates).
- Parity receipts remain benched on `610.43.02` — a driver point bump does not re-run the matrix; the
  receipt-vs-shipped coordinates are qualified in `proof.md` / `software-stack.md` (the same treatment as
  "benched on 6.18.34").

### Validated
- On the GB10 metal: the new `.ko` set (vermagic `6.18.38`) + `.run` userspace + a rebuilt initramfs were
  installed in place (the `610.43.02` modules + `.run` staged as an offline rollback), rebooted; `nvidia-smi`
  reports driver + GSP `610.43.03`, CUDA `vectorAdd` PASS. The `610.43.02 → 610.43.03` `dmesg` baseline-diff
  gate was clean — identical `err/crit` set, zero new lines ([`docs/build/dmesg-baseline.md`](docs/build/dmesg-baseline.md)).

### Notes
- Supersedes [spark-rocky-live-20260706]. Same `served == tag == HEAD` integrity gate (`07-verify`, #35).

## [spark-rocky-live-20260706] — 2026-07-06 · `6.18.38` (64k pages)

A stay-current release (#57/#26): same thesis — Rocky 10.2 + a stock upstream 6.18 kernel + the open NVIDIA
driver 610.43.02, **zero carried patches**, 64k pages — moved to the latest upstream point release, and the
Rocky 10.2 userspace refreshed.

### Changed
- **Kernel → upstream `6.18.38`** (from `6.18.37`), via the documented stay-current mechanism: bump `KVER` + a
  `KERNEL_SHA256` taken from kernel.org's **GPG-signed `sha256sums.asc`** (verified against the kernel.org
  autosigner key `B886 8C80 BA62 A1FF FAF5 FDA9 632D 3A06 589D A6B1`; sha `ac26e508…`), then rebuild.
  `olddefconfig` carried the GB10 `.config` forward; the `01` SIGNAL-READOUT diffed **symbol-for-symbol
  identical to `6.18.37`** — every GB10 enablement symbol unchanged, `CONFIG_ARM64_64K_PAGES=y` preserved
  (`uname -r` = `6.18.38`, `getconf PAGESIZE` = `65536`).
- **Rocky 10.2 userspace refreshed** to the current package set (it floats — `02` installs current packages at
  `ROCKY_RELEASEVER=10`). Driver stays `610.43.02`, CUDA pin stays `13-0` (both upstream-current).

### Validated
- Boot-validated on the GB10: the NVMe metal was upgraded in place to 6.18.38 (`upgrade-metal.sh`, non-destructive,
  6.18.37 kept as the GRUB fallback) + a userspace `dnf update`, rebooted, and `proof-of-life` PASS (open driver
  auto-loads, `nvidia-smi`, CUDA `vectorAdd`). The `6.18.37 → 6.18.38` `dmesg` baseline-diff gate was clean — no
  new `err/crit` line beyond the documented platform baseline ([`docs/build/dmesg-baseline.md`](docs/build/dmesg-baseline.md)).

### Notes
- Supersedes [spark-rocky-live-20260629]. Same `served == tag == HEAD` integrity gate (`07-verify`, #35).

## [spark-rocky-live-20260629] — 2026-06-29 · `6.18.37` (64k pages)

A stay-current release (#55/#26): same thesis — Rocky 10.2 + a stock upstream 6.18 kernel + the open NVIDIA
driver 610.43.02, **zero carried patches**, 64k pages — moved forward to the latest upstream point release,
with the build's CUDA pin made explicit and the boot `dmesg` baseline documented.

### Changed
- **Kernel → upstream `6.18.37`** (from `6.18.35`), via the documented stay-current mechanism: bump `KVER` + a
  `KERNEL_SHA256` taken from kernel.org's **GPG-signed `sha256sums.asc`** (verified against the kernel.org
  autosigner key `B886 8C80 BA62 A1FF FAF5 FDA9 632D 3A06 589D A6B1`), then rebuild. `olddefconfig` carried the
  GB10 `.config` forward; the `01` SIGNAL-READOUT was diffed symbol-for-symbol against `6.18.35` — **every GB10
  enablement symbol holds the same value, nothing dropped** — and `CONFIG_ARM64_64K_PAGES=y` is preserved
  (`uname -r` stays the plain `6.18.37`, `getconf PAGESIZE` = `65536`).
- **Rocky 10.2 userspace refreshed** to the current package set (it floats — `02` installs current packages at
  `ROCKY_RELEASEVER=10`). The NVIDIA open driver stays at `610.43.02` (verified upstream-latest).
- **CUDA pinned explicitly.** The image's proof-of-life CUDA compiler (`02`'s `nvcc` + `cudart`) is now a
  reviewable `CUDA_VER=13-0` pin in `config/versions.env` instead of a package-name hardcode that silently
  rotted. The value is held at `13.0` — identical to the digest-pinned serving-container CUDA (#28), so the
  parity narrative is unchanged. (This is *not* the parity CUDA; that lives in the serving containers and is out
  of scope for a Live-USB release.) `drift-check.sh`'s header is corrected to state CUDA is pinned, not floating.

### Added
- [`docs/build/dmesg-baseline.md`](docs/build/dmesg-baseline.md) — the GB10 boot `err/crit` census, each line
  root-caused and marked benign, so future builds diff against it instead of re-litigating. It records the
  `6.18.35 → 6.18.37` baseline-diff gate: identical except three WiFi/BT firmware-missing lines, which are a
  `linux-firmware` subpackage-split artifact (unused radios on a wired box), **not** a kernel regression.

### Notes
- Supersedes [spark-rocky-live-20260617]. Same `served == tag == HEAD` integrity gate (`07-verify`, #35).

## [spark-rocky-live-20260617] — 2026-06-17 · `6.18.35` (64k pages)

The 64k-page, state-of-the-art release. Same thesis (Rocky 10.2 + a stock upstream 6.18 kernel + the open
NVIDIA driver, zero carried patches), now with an opinionated page-size choice and a hardened, audited build.

### Changed
- **Page size is now 64k** (`CONFIG_ARM64_64K_PAGES`) — the opinionated default for the GB10 concurrent
  AI-serving workload (a measurable win on concurrent + deep-context cells; rationale + data in
  [`docs/build/platform-deltas.md`](docs/build/platform-deltas.md)). Pinned as `PAGE_SIZE=64k` in
  `config/versions.env` and **fail-closed gated** in `05` on the `.config` symbol (a 64k pin cannot ship a 4k
  image). The page size is a config + provenance-stamp property; `uname -r` stays the plain, standard
  `6.18.35` (no `-64k` suffix — the kernel carries no `LOCALVERSION`), and `getconf PAGESIZE` reports `65536`.
  Build 4k by flipping the one pin.
- `validate.sh` is now a **self-contained** box doctor — it compiles + runs its own CUDA proof (no dependency
  on a sibling script, no misleading "not present" message) and drops the runtime issue-URL.
- `05` asserts **every** image-defining property (page size, boot-hygiene cmdline, mlx5 blacklist,
  swap/firstboot masks, baked scripts); `04` now verifies the boot-hygiene + debug hatch in-build too, so a
  direct-flash is gated, not only the release artifact.
- Docs reorganized into three stories — [`docs/use`](docs/use), [`docs/build`](docs/build),
  [`docs/benchmark`](docs/benchmark).

### Fixed
- **#44** — the build silently shipped a **gzip** initramfs. Root cause: `04`'s chroot had no working
  `/etc/resolv.conf` (a `--installroot` rootfs ships none), so the chroot `dnf` couldn't resolve the Rocky
  mirror and failed silently under the old `|| true` — `zstd` was never installed and dracut fell back to gzip
  (exit 0; the size-only check passed). Fixed three ways: `04` copies the host resolv.conf into the chroot,
  hard-gates `zstd` presence before dracut, and verifies the initramfs is zstd by its magic bytes.
- **Debug hatch** — `04` read `config/debug-authorized_keys` via `$W/config` instead of `$HERE/../config`, so
  any build with `W=` ≠ repo root silently skipped baking `/root/spark-rocky-debug-enable.sh`. Fixed to the
  script-relative path; `04` now verifies the enabler was baked.
- `proof-of-life.sh` no longer masks an `nvcc` compile failure behind a `tail` pipe; `install-baremetal.sh`
  matches the USB by removable-disk (not a hardcoded `/dev/sda2`) and aborts on a failed rsync instead of
  installing grub onto a half-copied NVMe.
- **mlx5 / boot hygiene (#30)** — the unused ConnectX driver coldplug-loaded at ~2 s in the `--no-hostonly`
  initramfs, *before* the rootfs blacklist applied (so the doctor flagged it and dmesg carried its init).
  `04` now omits mlx5 from the initramfs (`--omit-drivers`); the rootfs blacklist keeps it off afterward.
- **#45 autologin** — the console blanked and autologin restarted once before holding, because fbcon deferred
  taking the console until ~1 min in (after getty started). `fbcon=nodefer` makes fbcon take the console
  immediately, before getty — no mid-session switch.

### Added
- `tests/run-tests.sh` + `make test` + CI now check **behavioral invariants** (the suffix-drop stays done,
  the debug-hatch path is script-relative, `zstd` is gated, the doctor is self-contained, `versions.env` is
  well-formed) — not just `bash -n`. The class of regression that produced this release's bugs now fails CI.
- `scripts/flash.sh` — one command: download → verify the GPG signature against the pinned key fingerprint →
  guarded write to a USB (refuses any non-removable disk).
- `scripts/run-benchmark-matrix.sh` — the canonical ~104-cell `llama-benchy` matrix behind the parity claim,
  encoded once; auto-arms `templog` so every sweep is traced.
- `scripts/drift-check.sh` + `.github/workflows/drift-check.yml` (#24) — the upstream drift sensor: a weekly
  GitHub Actions job opens a `pin-drift` issue when `KVER`/`DRIVER_VER` fall behind. Detect-and-signal only.
- vLLM serving images pinned by digest (#28); `proof.md` states the stock-host coordinates + the
  CUDA-held-constant rigor.

### Removed
- The `#25` fail-closed thermal watchdog — the wrong tool for an attended, single-party, self-throttling box,
  and broken on the GB10 (no absolute slowdown-temp spec). `templog` (passive trace) is kept; the legitimate
  "don't trust a throttled run" requirement is re-filed as post-hoc detection (#43).
- Garbage-collected dead weight: the 8 one-time `scripts/bringup/` artifacts, the 362 KB stock-DGX
  `config/dgx-6.17-nvidia.config` baseline, and two orphan `data/` recipe duplicates.

## [spark-rocky-live-20260612] — 2026-06-12 · `6.18.35` (4k)

The first signed, reproducible Live-USB release: **Rocky Linux 10.2 + a stock upstream 6.18.35 kernel (4k
pages) + the open NVIDIA driver 610.43.02, zero carried patches**, reproducing published single-host
spark-arena.com benchmarks at parity.

### Added
- The `01`→`06` build/sign pipeline (kernel → rootfs → CUDA/docker → open module → image → sign), runnable
  on the Spark; the GB10 `.config` + the pinned `versions.env`.
- A bootable, non-destructive Live USB: boot it, run `/root/validate.sh` (kernel + open driver + a real CUDA
  kernel → PASS/FAIL); install to the NVMe is a separate, deliberate step.
- Boot hardened to ~80s: `nvidia-drm.modeset=0` (kills the `WQ_UNBOUND` flood + console blackout), console
  autologin, `mlx5_core` blacklist, `systemd-firstboot` mask, pre-built `ld.so.cache`, and the first-boot
  login fixes (machine-id, getty).
- A locked-image maintainer debug hatch (dedicated key; `05` refuses to sign a DEBUG image).
- The proof: four single-host models reproduced at parity, with the controlled-experiment (changed-vs-held-
  constant) framing and committed receipts.
- Release integrity: GPG-signed `CHECKSUM` (ed25519, fp `71C1 6676 F9D4 0A4C E0C6 EB66 08B1 4BC3 9831 1101`),
  served at `gs://spark-rocky`, with the `served == tag == HEAD` gate (#35).

[spark-rocky-live-20260717b]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260717b
[spark-rocky-live-20260717]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260717
[spark-rocky-live-20260716]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260716
[spark-rocky-live-20260706]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260706
[spark-rocky-live-20260629]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260629
[spark-rocky-live-20260617]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260617
[spark-rocky-live-20260612]: https://github.com/maxspevack/spark-rocky/releases/tag/spark-rocky-live-20260612
