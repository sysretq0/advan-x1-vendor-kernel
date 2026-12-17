#!/bin/bash
# Put the pinned AOSP clang first on PATH, using config/device.env as the source
# of truth for the revision (r416183b for this 5.10 vendor tree).
#
#   GOOGLE_CLANG=1 -> fetch/use AOSP prebuilt clang (x86_64 hosts only, default)
#   GOOGLE_CLANG=0 -> use host clang instead
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
[ -f "$REPO/config/device.env" ] && . "$REPO/config/device.env"

HOST_ARCH="$(uname -m)"
if [ -z "${GOOGLE_CLANG:-}" ]; then
	if [ "$HOST_ARCH" = "x86_64" ]; then GOOGLE_CLANG=1; else GOOGLE_CLANG=0; fi
fi
export GOOGLE_CLANG

if [ "$GOOGLE_CLANG" != "0" ]; then
	CLANG_VERSION="${CLANG_VERSION:-r416183b}"
	export CLANG_VERSION
	CLANG_DIR="$("$REPO/scripts/setup-google-clang.sh")"
	export PATH="$CLANG_DIR/bin:$PATH"
	export CLANG_DIR
	echo "toolchain: $CLANG_DIR/bin/clang ($(clang --version 2>/dev/null | head -n 1))"
else
	echo "toolchain: host clang [$HOST_ARCH] ($(clang --version 2>/dev/null | head -n 1))"
fi
