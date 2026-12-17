# Provenance

How this tree was assembled, and what was verified rather than assumed.

## Stock device

| fact | value | where from |
|---|---|---|
| core | Google GKI `android12-5.10`, `5.10.233-android12-9-00060-gbb5c47aa4fec`, `SMP preempt mod_unload modversions aarch64` | `vermagic` of stock modules |
| KMI | `module_layout` = **0x7c24b32d** on all 356 stock modules | `__versions` of each `.ko` |
| BSP | `alps-mp-s0.mp1.rc-V16.29.1.s0mp1rc.k61v1.64.bsp_P27` | 5 string hits in stock `vendor.img` |
| platform config | `k61v1.64.bsp` (MT6789) | decoded from the BSP tag |
| layout | GKI core in `boot`; MTK drivers as modules in `vendor_boot` (178) + `vendor_dlkm` (178) | stock images |

MediaTek's Alps BSP is **not** publicly downloadable — it is licensed to
ODM/OEM partners. Public copies are the GPL-2.0 kernel/module source that OEMs
publish for compliance.

## mp01 (Minimal Phone, Z10) — verified from its shipped firmware

Source: `Z10_20251226_user_smr6.zip` from the minimalcompany.dev update post
(2.9 GB, A14). Parts used for comparison: `boot.img`, `vendor_boot.img`,
`vendor_dlkm.img`.

| fact | mp01 | Advan X1 stock |
|---|---|---|
| vermagic | `5.10.233-android12-9-gdeb4d30d3489` | `5.10.233-android12-9-00060-gbb5c47aa4fec` |
| `module_layout` | `0x7c24b32d` | `0x7c24b32d` |
| BSP tag | `alps-mp-s0.mp1-V17.88` | `alps-mp-s0.mp1.rc-V16.29.1…k61v1.64.bsp_P27` |
| platform defconfig | `k61v1_64_bsp_k510_defconfig` | `k61v1.64.bsp` |

→ same Alps project, same `k61v1` platform, same LTS sublevel, identical KMI;
mp01 is one point release newer.

## Module transfer matrix

`vendor_dlkm`: 174 / 178 shared.
- Advan-only: `chipone-tddi`, `flashlights-aw3641e-gpio`, `prize_camera`, `snd-soc-fs1599`
- mp01-only (drop): `flashlights-ocp81375`, `focaltech_touch`, `gt9886`, `gt9896s`,
  `lm3643`, `mt63xx-oc-debug`, `pwm_warmlight`, `richtek_spm_cls`,
  `snd-soc-oca72xxx`, `snd-soc-rt5512`, `snd-soc-tfa98xx`

`vendor_boot` ramdisk: 165 / 178 shared.
- Advan-only (13): `cw2217_battery`, `gf_tee`, `hardware_info`, `mcDrvModule`,
  `mtk_pep50`, `panel-fhdp-icnl9922-dsi-vdo-boe678-120hz`,
  `prize_common_node_temp`, `prize_sim_state`, `resmon_sys`, `sc854x_charger`,
  `st21nfc`, `tcpc_rt1711h`, `upm6910_charger`
- mp01-only (15): `aw9523b`, `cps_wls_charger`, `eta6947`, `focaltech_fp`,
  `mt6375-charger`, `mtk_pep`, `mtk_pep40`, `mtk_pep45`, `nxpnfc_i2c`,
  `panel-z10-eink-{i2c,vdo}`, `snd-soc-oca72xxx`, `tcpc_mt6375`, `tkcore`,
  `tkcore_drv`

The 17 Advan-only modules are the real work item and are listed in
`config/device.env` as stock passthroughs.

## How the vendor layer was merged

`v5.10.233` (kernel.org stable) was used as the merge point. The mp01 tree was
committed on top of it as "the vendor layer", the 5.10.276 tree was re-parented
onto the same base, and the two were merged — giving git a real common ancestor
instead of unrelated histories.

```
vendor layer vs pristine 5.10.233 : 11,872 files, +10,143,142 / -60,114
upstream 5.10.233 -> 5.10.276     :  8,467 files,   +520,583 / -126,944
naive file overlap                :  2,680 files
actual 3-way conflicts            :    161
```

Resolution, all logged:

- `docs/merge-decisions.tsv` — MTK-owned paths taken as vendor (drivers/misc/mediatek,
  gpu/mediatek, gpu/drm/mediatek, sound/soc/mediatek, dts/mediatek, and every
  `mtk*`/`mediatek*` file); core files taken as upstream unless the vendor side
  carried MTK hunks
- `docs/merge-debt.tsv` — the 34 remaining MTK-vendored core files, taken as
  vendor with upstream fixes recorded as debt. Re-merging any single one of them
  is a tracked, isolated job: `kernel/time/{timer,tick-broadcast,alarmtimer}.c`,
  `kernel/irq/irqdesc.c`, `kernel/printk/printk_ringbuffer.c`,
  `mm/{Kconfig,memcontrol.c}`, `include/linux/page-flags.h`,
  `include/trace/events/mmflags.h`, `fs/{coredump.c,f2fs/node.c,fuse/dev.c}`,
  `drivers/scsi/{scsi_lib.c,ufs/ufshcd.c}`, `drivers/usb/host/xhci-ring.c`,
  `drivers/dma-buf/heaps/system_heap.c`, plus the Kconfig/Makefile wiring set
  and the GKI build/ABI files

## What is deliberately NOT touched in milestone 1

The board DTB. It lives in `vendor_boot` and is stock-verified; the vendor
kernel consumes it as-is. Rebuilding DTS from source is a later step, not a
prerequisite for "our kernel, their userspace".
