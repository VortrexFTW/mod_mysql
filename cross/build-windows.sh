#!/bin/bash
# Cross-builds the Windows modules (x86 and x64) with llvm-mingw in Docker,
# so no Windows machine or Visual Studio is needed.
# Usage: cross/build-windows.sh [windows-x86] [windows-x64]
# Output: dist/mod_mysql_x86.dll, dist/mod_mysql_x64.dll
#
# MariaDB Connector/C is linked in statically and uses Schannel for TLS, so each
# DLL is self-contained: no libmysql.dll, OpenSSL or MinGW runtime DLLs.
# MinGW-built modules work with GTAC because the server only talks to a module
# through its two exported C functions and plain interface classes.
set -euo pipefail

IMAGE=mstorsjo/llvm-mingw:latest
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

TARGETS=("$@")
if [ ${#TARGETS[@]} -eq 0 ]; then
	TARGETS=(windows-x86 windows-x64)
fi

# On the host: re-run this script inside the build container
if [ -z "${IN_BUILD_CONTAINER:-}" ]; then
	exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e IN_BUILD_CONTAINER=1 \
		-v "$ROOT:/src" "$IMAGE" bash /src/cross/build-windows.sh "${TARGETS[@]}"
fi

SRC=/src
DIST="$SRC/dist"
JOBS=$(nproc)
mkdir -p "$DIST"

for TARGET in "${TARGETS[@]}"; do
	case "$TARGET" in
		windows-x86) CROSS=i686-w64-mingw32-;   PROC=x86;   SUFFIX=x86 ;;
		windows-x64) CROSS=x86_64-w64-mingw32-; PROC=AMD64; SUFFIX=x64 ;;
		*) echo "Unknown target: $TARGET" >&2; exit 1 ;;
	esac

	BUILD="$SRC/cross/.build/$TARGET"
	rm -rf "$BUILD"

	echo "==> [$TARGET] configuring"
	cmake -S "$SRC" -B "$BUILD" -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_SYSTEM_NAME=Windows \
		-DCMAKE_SYSTEM_PROCESSOR="$PROC" \
		-DCMAKE_C_COMPILER="${CROSS}clang" \
		-DCMAKE_CXX_COMPILER="${CROSS}clang++" \
		-DCMAKE_RC_COMPILER="${CROSS}windres" \
		-DCMAKE_SHARED_LINKER_FLAGS="-static -s" \
		>/dev/null

	echo "==> [$TARGET] building"
	cmake --build "$BUILD" --target mod_mysql -j"$JOBS"

	OUT=$(find "$BUILD/Projects/mod_mysql" -maxdepth 1 -name "*mod_mysql*.dll")
	cp "$OUT" "$DIST/mod_mysql_$SUFFIX.dll"
	echo "==> [$TARGET] dist/mod_mysql_$SUFFIX.dll"
done
