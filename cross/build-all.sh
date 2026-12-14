#!/bin/bash
# Cross-builds mod_mysql for every supported platform in Docker, so no Windows
# machine, Visual Studio or ARM hardware is needed.
# Usage: cross/build-all.sh [target...]
# Targets: linux-amd64 linux-arm64 windows-x86 windows-x64 (default: all)
# Output:  dist/mod_mysql_<arch>.so / .dll
#
# MariaDB Connector/C is linked in statically, so each module is one
# self-contained file:
#   Windows: TLS via Schannel; only Windows system DLLs are imported.
#   Linux:   OpenSSL, libstdc++ and libgcc are linked statically too; built on
#            Ubuntu 22.04, so it needs glibc 2.35 or newer.
# MinGW-built modules work with GTAC because the server only talks to a module
# through its two exported C functions and plain interface classes.
set -euo pipefail

#---------------------------------------------------------------------------
# Configuration
#---------------------------------------------------------------------------
ALL_TARGETS=(linux-amd64 linux-arm64 windows-x86 windows-x64)
WINDOWS_IMAGE=mstorsjo/llvm-mingw:latest
LINUX_IMAGE=mod_mysql-build-linux
OPENSSL_VER=3.5.10
OPENSSL_URL="https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VER/openssl-$OPENSSL_VER.tar.gz"
#---------------------------------------------------------------------------

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

TARGETS=("$@")
if [ ${#TARGETS[@]} -eq 0 ]; then
	TARGETS=("${ALL_TARGETS[@]}")
fi

# On the host: fetch sources, then re-run this script in the build container
if [ -z "${IN_BUILD_CONTAINER:-}" ]; then
	CACHE="$ROOT/cross/.cache"
	mkdir -p "$CACHE"
	if [[ " ${TARGETS[*]} " == *" linux-"* ]]; then
		if [ ! -f "$CACHE/openssl-$OPENSSL_VER.tar.gz" ]; then
			curl -fsSL -o "$CACHE/openssl-$OPENSSL_VER.tar.gz" "$OPENSSL_URL"
			curl -fsSL -o "$CACHE/openssl-$OPENSSL_VER.tar.gz.sha256" "$OPENSSL_URL.sha256"
		fi
		(cd "$CACHE" && sha256sum -c --quiet <(awk '{print $1"  openssl-'"$OPENSSL_VER"'.tar.gz"}' "openssl-$OPENSSL_VER.tar.gz.sha256"))
		docker build -q -t "$LINUX_IMAGE" -f "$ROOT/cross/Dockerfile.linux" "$ROOT/cross" >/dev/null
	fi

	for T in "${TARGETS[@]}"; do
		case "$T" in
			linux-*) IMAGE="$LINUX_IMAGE" ;;
			windows-*) IMAGE="$WINDOWS_IMAGE" ;;
			*) echo "Unknown target: $T" >&2; exit 1 ;;
		esac
		docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e IN_BUILD_CONTAINER=1 \
			-v "$ROOT:/src" "$IMAGE" bash /src/cross/build-all.sh "$T"
	done
	ls -la "$ROOT/dist"
	exit 0
fi

# In the build container: build one target
TARGET="${TARGETS[0]}"
SRC=/src
DIST="$SRC/dist"
JOBS=$(nproc)

case "$TARGET" in
	linux-amd64) OS=linux;   CROSS="";                   OSSL_TARGET=linux-x86_64;  PROC=x86_64;  SUFFIX=amd64 ;;
	linux-arm64) OS=linux;   CROSS=aarch64-linux-gnu-;   OSSL_TARGET=linux-aarch64; PROC=aarch64; SUFFIX=arm64 ;;
	windows-x86) OS=windows; CROSS=i686-w64-mingw32-;    PROC=x86;   SUFFIX=x86 ;;
	windows-x64) OS=windows; CROSS=x86_64-w64-mingw32-;  PROC=AMD64; SUFFIX=x64 ;;
	*) echo "Unknown target: $TARGET" >&2; exit 1 ;;
esac

WORK="$SRC/cross/.build/$TARGET"
BUILD="$WORK/build"
DEPS="$WORK/deps"
mkdir -p "$DIST" "$WORK"

CMAKE_ARGS=(
	-S "$SRC" -B "$BUILD" -G Ninja
	-DCMAKE_BUILD_TYPE=Release
	-DCMAKE_SYSTEM_PROCESSOR="$PROC"
)

if [ "$OS" = linux ]; then
	export CC="${CROSS}gcc" CXX="${CROSS}g++" AR="${CROSS}ar" RANLIB="${CROSS}ranlib"

	# OpenSSL, static and position independent, built once per target
	if [ ! -f "$DEPS/lib/libssl.a" ]; then
		echo "==> [$TARGET] OpenSSL $OPENSSL_VER"
		rm -rf "$WORK/openssl-$OPENSSL_VER"
		tar xzf "$SRC/cross/.cache/openssl-$OPENSSL_VER.tar.gz" -C "$WORK"
		(
			cd "$WORK/openssl-$OPENSSL_VER"
			./Configure "$OSSL_TARGET" no-shared no-module no-tests no-docs no-apps no-legacy \
				--prefix="$DEPS" --libdir=lib -fPIC >/dev/null
			make -j"$JOBS" build_libs >/dev/null
			make install_dev >/dev/null
		)
	fi

	CMAKE_ARGS+=(
		-DCMAKE_C_COMPILER="$CC"
		-DCMAKE_CXX_COMPILER="$CXX"
		-DOPENSSL_ROOT_DIR="$DEPS"
		-DOPENSSL_USE_STATIC_LIBS=TRUE
		-DCMAKE_SHARED_LINKER_FLAGS="-static-libstdc++ -static-libgcc -Wl,-z,defs"
	)
	if [ -n "$CROSS" ]; then
		CMAKE_ARGS+=(
			-DCMAKE_SYSTEM_NAME=Linux
			-DCMAKE_FIND_ROOT_PATH="$DEPS"
		)
	fi
else
	CMAKE_ARGS+=(
		-DCMAKE_SYSTEM_NAME=Windows
		-DCMAKE_C_COMPILER="${CROSS}clang"
		-DCMAKE_CXX_COMPILER="${CROSS}clang++"
		-DCMAKE_RC_COMPILER="${CROSS}windres"
		-DCMAKE_SHARED_LINKER_FLAGS="-static -s"
	)
fi

echo "==> [$TARGET] configuring"
rm -rf "$BUILD"
cmake "${CMAKE_ARGS[@]}" >/dev/null

echo "==> [$TARGET] building"
cmake --build "$BUILD" --target mod_mysql -j"$JOBS"

if [ "$OS" = linux ]; then
	cp "$BUILD/Projects/mod_mysql/libmod_mysql.so" "$DIST/mod_mysql_$SUFFIX.so"
	echo "==> [$TARGET] dist/mod_mysql_$SUFFIX.so"
else
	OUT=$(find "$BUILD/Projects/mod_mysql" -maxdepth 1 -name "*mod_mysql*.dll")
	cp "$OUT" "$DIST/mod_mysql_$SUFFIX.dll"
	echo "==> [$TARGET] dist/mod_mysql_$SUFFIX.dll"
fi
