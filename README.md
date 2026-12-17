# Advan X1 — vendor kernel (MT6789 / Helio G99)

The kernel side of the Advan X1, compiled entirely from source, targeting the
**stock vendor userspace** that is already on the device (the same stack the
LineageOS 24 build reuses). No kernel-side prebuilts: every driver is built
here. Prebuilts stay limited to vendor userspace (camera and friends).

This is Phase 1 of a three-phase plan:

1. **kernel from source, existing userspace** ← this repo
2. userspace pieces rebuilt from source, one at a time
3. full control, own kernel upgrades

The upstream AOSP README is kept as [`README.kernel.md`](README.kernel.md).

## What is in here

| layer | source |
|---|---|
| core | ACK `android12-5.10-lts` **5.10.276** (`d5c0b800f`) |
| vendor | MediaTek BSP via **mp01** (Minimal Phone) `5.10.233`, `k61v1_64_bsp_k510`, `alps-mp-s0.mp1-V17.88` |
| board | stock device DTB taken **raw from `vendor_boot`** (the base DTB, *not* the dtbo-merged tree) + ODM modules from the stock images |

Provenance and the module-by-module transfer analysis: [`docs/PROVENANCE.md`](docs/PROVENANCE.md).

## Why these two donors

The stock device is GKI-shaped: Google GKI core in `boot`, MediaTek drivers as
modules in `vendor_dlkm` + `vendor_boot`. mp01 was verified from its shipped
firmware to be the **same BSP and the same KMI** as this device:

```
mp01  : 5.10.233-android12-9-gdeb4d30d3489          module_layout 0x7c24b32d   alps-mp-s0.mp1-V17.88
advan : 5.10.233-android12-9-00060-gbb5c47aa4fec    module_layout 0x7c24b32d   ...k61v1.64.bsp_P27
```

174 / 178 `vendor_dlkm` modules and 165 / 178 `vendor_boot` modules match by
name. The 17 that do not are the ODM board drivers (`chipone-tddi`,
`panel-fhdp-icnl9922-…`, `sc854x_charger`, `upm6910_charger`, `cw2217_battery`,
`tcpc_rt1711h`, `st21nfc`, `snd-soc-fs1599`, `gf_tee`, `mtk_pep50`,
`mcDrvModule`, `hardware_info`, `resmon_sys`, `prize_*`) and are listed in
`config/device.env` as stock passthroughs until each is sourced.

[`advan-x1-mainline`](https://github.com/sysretq0/advan-x1-mainline) — the
non-Android mainline port, where nearly everything already works — is the
behavioural oracle: for any subsystem, "does it behave the way mainline proves
on this board" is the acceptance test, not guesswork.

## Building

Same process as `advan-x1-android-mainline` CI:

```
scripts/build-kernel.sh     # defconfig + fragments + asserts -> Image, Image.gz, modules
scripts/make-artifacts.sh   # add mt6789-advan-x1.dtb, stage modules, checksums
```

Runner deps are the same four packages that repo uses:
`device-tree-compiler libelf-dev kmod ccache`. Clang is the pinned AOSP
`r639965` (Clang 24.0.1), fetched by `scripts/setup-google-clang.sh` in
`PRUNE_FOR_KERNEL=1` (slim) mode and cached per revision.

## Artifacts

The tarball matches `fetch-kernel.sh`'s expected layout exactly, so the device
tree consumes it unchanged:

| file | what |
|---|---|
| `Image`, `Image.gz` | kernel built from this tree |
| `mt6789-advan-x1.dtb` | stock base DTB (decompiled, no dtbo overlays), compiled from `dts/base_id0_rev0.dts` |
| `vendor_dlkm/*.ko` | **every** built module, `llvm-strip --strip-debug` |
| `kernel.config`, `kernelrelease.txt`, `ack_sha.txt`, `sha256sums.txt` | config, release, core SHA, checksums |
| `kernel/` | **LOS 24 kernel-repo layout**: `Image.gz`, `dtb/mt6789.dtb`, `modules_dlkm/*.ko`, `modules_ramdisk/*.ko`, `modules.load`, `modules.load.vendor_ramdisk`, `modules.load.recovery` (lists filtered to what we build) |

boot.img / vendor_boot.img / vendor_dlkm.img are built by the ROM tree. AOSP
recovery is built there too, with the same steps the mainline tree uses —
`m bootimage vendorbootimage` — landing the recovery ramdisk in `vendor_boot`
(`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true`), with its modules taken
from `modules.load.recovery` → `modules_ramdisk/`.

## Status

- the MTK vendor layer builds as modules against a 5.10.276 core
- 154 modules come out of the config (98 MTK); all are staged and stripped
- 17 stock ODM modules still have no source (panel, chargers, gauge, TCPC, NFC,
  amp, Goodix TEE, `mtk_pep50`, `prize_*`) — listed in `config/device.env`

Known drift to respect: this device ships `mtk_pep50`; mp01 ships
`mtk_pep`/`pep40`/`pep45`. Charging / power delivery is the one subsystem where
being one BSP release newer changes a userspace-visible API, so that one gets
ported from this device's own behaviour, not from mp01.

## Merge policy

The vendor layer was merged onto the 5.10.276 core with an explicit, logged
policy (see [`docs/merge-decisions.tsv`](docs/merge-decisions.tsv) and
[`docs/merge-debt.tsv`](docs/merge-debt.tsv)):

- MTK-owned paths → vendor side
- core files → upstream 5.10.276, unless the vendor side carries MTK hunks
- of 161 real conflicts, 127 resolved automatically, 34 taken as vendor with
  upstream fixes recorded as debt in `docs/merge-debt.tsv`
