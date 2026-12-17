#!/bin/bash
# Build the Advan X1 vendor kernel: Image, Image.gz and every module.
#
# Same process as advan-x1-android-mainline's CI:
#   configure (defconfig + fragments + symbol asserts) -> make Image Image.gz
#   modules -> stage every built .ko, strip debug -> kernel.config + kernelrelease
#
# Difference from that repo is content only: the platform defconfig is MTK's
# (k61v1_64_bsp_k510) and it needs the module fragment before its own `=m` set
# means anything, because it ships without CONFIG_MODULES.
#
# Outputs in $OUT:
#   Image, Image.gz, kernel.config, kernelrelease.txt, ack_sha.txt
#   modules/            every built .ko, debug-stripped, flat
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$REPO/out}"
JOBS="${JOBS:-$(nproc)}"
EXTRA_CONFIGFRAGS="${EXTRA_CONFIGFRAGS:-}"
CC_LAUNCHER="${CC_LAUNCHER:-}"

# shellcheck source=/dev/null
. "$REPO/config/device.env"
# shellcheck source=/dev/null
. "$REPO/scripts/toolchain-env.sh"

STRIP="$(command -v llvm-strip || true)"
[ -n "$STRIP" ] || { echo "FATAL: llvm-strip not on PATH"; exit 1; }

mkdir -p "$OUT"
cd "$REPO"

echo "== configure: $DEFCONFIG =="
make ARCH="$ARCH" O="$OUT" LLVM=1 CC="${CC_LAUNCHER}clang" HOSTCC=clang "$DEFCONFIG"

# MGK defconfig has no CONFIG_MODULES, so its own `=m` lines collapse to `=y`.
# Enable modules (config/*.configfrag) and then re-apply the defconfig's `=m` set.
grep -E '^CONFIG_[A-Z0-9_]+=m$' "arch/arm64/configs/$DEFCONFIG" > "$OUT/.defconfig-modules.frag" || true
MERGE_FRAGS=("$REPO"/config/*.configfrag "$OUT/.defconfig-modules.frag")
if [ -n "$EXTRA_CONFIGFRAGS" ]; then
	# shellcheck disable=SC2206
	MERGE_FRAGS+=($EXTRA_CONFIGFRAGS)
fi
scripts/kconfig/merge_config.sh -m -O "$OUT" "$OUT/.config" "${MERGE_FRAGS[@]}"
make ARCH="$ARCH" O="$OUT" LLVM=1 CC="${CC_LAUNCHER}clang" HOSTCC=clang olddefconfig

echo "== verify config =="
for sym in CONFIG_MODULES=y CONFIG_MODULE_UNLOAD=y CONFIG_ARM64=y \
	CONFIG_MTK_CLKBUF=m CONFIG_MTK_QOS_FRAMEWORK=m CONFIG_MTK_AEE_AED=m; do
	grep -qx "$sym" "$OUT/.config" || { echo "FATAL: $sym missing from .config"; exit 1; }
done
echo "config ok: $(grep -cE '^CONFIG_[A-Z0-9_]+=y$' "$OUT/.config") =y, $(grep -cE '^CONFIG_[A-Z0-9_]+=m$' "$OUT/.config") =m"

echo "== compile: Image Image.gz modules (-j$JOBS) =="
make -j"$JOBS" ARCH="$ARCH" O="$OUT" LLVM=1 CC="${CC_LAUNCHER}clang" HOSTCC=clang \
	Image Image.gz modules

KVER="$(make -s ARCH="$ARCH" O="$OUT" LLVM=1 kernelrelease)"
echo "$KVER" > "$OUT/kernelrelease.txt"
echo "kernelrelease: $KVER"

echo "== stage modules (all, stripped) =="
rm -rf "$OUT/modules"
mkdir -p "$OUT/modules"
find "$OUT" -name '*.ko' -print0 |
	while IFS= read -r -d '' ko; do
		base="$(basename "$ko")"
		cp -f "$ko" "$OUT/modules/$base"
		"$STRIP" --strip-debug "$OUT/modules/$base"
	done
echo "staged $(find "$OUT/modules" -name '*.ko' | wc -l) modules"

cp -f "$OUT/arch/arm64/boot/Image" "$OUT/Image"
cp -f "$OUT/arch/arm64/boot/Image.gz" "$OUT/Image.gz"
cp -f "$OUT/.config" "$OUT/kernel.config"
printf '%s\n' "$ACK_SHA" > "$OUT/ack_sha.txt"

( cd "$OUT" && sha256sum Image Image.gz kernel.config kernelrelease.txt ack_sha.txt > sha256sums.txt )
echo "== build done: $OUT =="
