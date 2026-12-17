#!/bin/bash
# Assemble the tarball the device tree consumes — same file set as
# advan-x1-android-mainline's ci-bringup release, so
# device/advan/x1_mainline/scripts/fetch-kernel.sh unpacks it unchanged:
#
#   Image  Image.gz  mt6789-advan-x1.dtb  vendor_dlkm/*.ko
#   kernel.config  kernelrelease.txt  ack_sha.txt  sha256sums.txt
#
# DTB: compiled from dts/base_id0_rev0.dts — the stock base DTB, decompiled,
# base tree only (no dtbo overlays). boot/vendor_boot/recovery images are built
# by the AOSP tree, not here.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$REPO/out}"
ART="${ART:-$OUT/artifacts}"

# shellcheck source=/dev/null
. "$REPO/config/device.env"

for f in Image Image.gz kernel.config kernelrelease.txt ack_sha.txt; do
	[ -f "$OUT/$f" ] || { echo "FATAL: $OUT/$f missing (run build-kernel.sh)"; exit 1; }
done
mkdir -p "$ART/vendor_dlkm"

echo "== board DTB (base DTB from source, no dtbo) =="
dtc -I dts -O dtb -o "$ART/mt6789-advan-x1.dtb" "$REPO/dts/base_id0_rev0.dts"
echo "dtb: $(stat -c%s "$ART/mt6789-advan-x1.dtb") B"

echo "== kernel + config =="
cp -f "$OUT/Image" "$OUT/Image.gz" "$OUT/kernel.config" \
	"$OUT/kernelrelease.txt" "$OUT/ack_sha.txt" "$ART/"

echo "== modules (all built, already stripped) =="
find "$OUT/modules" -maxdepth 1 -name '*.ko' -exec cp -f {} "$ART/vendor_dlkm/" \;
echo "modules staged: $(find "$ART/vendor_dlkm" -name '*.ko' | wc -l)"

echo "== LOS 24 kernel-repo layout (device/advan/X1-kernel) =="
# The stock-userspace tree reads KERNEL_PATH = <device tree>-kernel:
#   Image.gz, dtb/mt6789.dtb, modules_dlkm/*.ko, modules_ramdisk/*.ko,
#   modules.load, modules.load.vendor_ramdisk, modules.load.recovery
# AOSP recovery rides in vendor_boot (BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT),
# so its modules come from modules.load.recovery -> modules_ramdisk/.
KR="$ART/kernel"
rm -rf "$KR"
mkdir -p "$KR/dtb" "$KR/modules_dlkm" "$KR/modules_ramdisk"

cp -f "$OUT/Image.gz" "$KR/Image.gz"
cp -f "$ART/mt6789-advan-x1.dtb" "$KR/dtb/mt6789.dtb"

find "$OUT/modules" -maxdepth 1 -name '*.ko' -exec cp -f {} "$KR/modules_dlkm/" \;
ls "$KR/modules_dlkm" | sort > "$OUT/.built.lst"

for pair in modules.load modules.load.vendor_ramdisk modules.load.recovery; do
	grep -Fxf "$OUT/.built.lst" "$REPO/config/$pair" > "$KR/$pair" || true
	echo "$pair: $(wc -l < "$KR/$pair") of $(wc -l < "$REPO/config/$pair") entries buildable"
done

cat "$KR/modules.load.vendor_ramdisk" "$KR/modules.load.recovery" | sort -u > "$OUT/.ramdisk.lst"
while IFS= read -r ko; do
	[ -f "$KR/modules_dlkm/$ko" ] && cp -f "$KR/modules_dlkm/$ko" "$KR/modules_ramdisk/$ko"
done < "$OUT/.ramdisk.lst"
echo "modules_ramdisk: $(ls "$KR/modules_ramdisk" | wc -l)"

echo "== ODM gap list =="
python3 - "$REPO" "$ART" <<'PY'
import os, sys
repo, art = sys.argv[1], sys.argv[2]
want, started = [], False
for line in open(os.path.join(repo, 'config/device.env')):
    s = line.rstrip('\n')
    if s.startswith('MODULES_FROM_STOCK="'):
        started = True
        continue
    if started:
        if s.strip() == '"':
            break
        if s.strip():
            want.append(s.strip())
built = {p[:-3] for p in os.listdir(os.path.join(art, 'vendor_dlkm')) if p.endswith('.ko')}
missing = [m for m in want if m not in built]
print(f'built modules: {len(built)}')
print(f'stock-only ODM modules still to source: {len(missing)}')
for m in missing:
    print(f'  {m}')
PY

( cd "$ART" && sha256sum Image Image.gz mt6789-advan-x1.dtb kernel.config \
    kernelrelease.txt ack_sha.txt > sha256sums.txt
  find vendor_dlkm kernel -type f -print0 | sort -z | xargs -0 sha256sum >> sha256sums.txt )
echo "== artifacts in $ART =="
