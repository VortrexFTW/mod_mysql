# gtac_mysql

MySQL module for GTA Connected

## Client library

The module links [MariaDB Connector/C](https://mariadb.com/docs/connectors/mariadb-connector-c/) 3.4.12 (LGPL-2.1) statically, so no `libmysql.dll` / `libmysql.so` needs to be shipped with the server. It is built from source in `Projects/mariadb-connector-c` as part of the normal CMake build.

It connects to current MySQL (8.0, 8.4, 9.x) and MariaDB (10.x, 11.x, 12.x) servers, with all their default authentication methods compiled in: `caching_sha2_password`, `sha256_password`, `mysql_native_password`, `client_ed25519` and `parsec`.

TLS is used when the server offers it (server certificates are not verified, the same as libmysql's default).

## Building

`cross/build-all.sh` cross-builds every platform in Docker (no Windows machine or ARM hardware needed) into `dist/`:

| Target | Output | Needs |
|---|---|---|
| `linux-amd64` | `mod_mysql_amd64.so` | glibc 2.34+ (e.g. Ubuntu 22.04, Debian 12) |
| `linux-arm64` | `mod_mysql_arm64.so` | glibc 2.34+ (e.g. Raspberry Pi OS 12) |
| `windows-x86` | `mod_mysql_x86.dll` | Windows 10+ |
| `windows-x64` | `mod_mysql_x64.dll` | Windows 10+ |

Each module is a single self-contained file. Linux builds link OpenSSL statically; Windows builds use Schannel. Pass target names to build only some, e.g. `cross/build-all.sh linux-arm64`.

MinGW-built Windows modules work with GTAC because the server only talks to a module through its two exported C functions and plain interface classes.

Native builds still work: `./Linux_x64.sh` (uses the system OpenSSL), or the `.bat` scripts with Visual Studio.

### Local changes to Connector/C

- `plugins/auth/caching_sha2_pw.c`: `is_connection_secure()` checks for an active TLS session (`pvio->ctls`) instead of `options.use_ssl`, so the password is never sent in cleartext when TLS was requested but the server doesn't support it.
