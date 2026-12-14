# gtac_mysql

MySQL module for GTA Connected

## Client library

The module links [MariaDB Connector/C](https://mariadb.com/docs/connectors/mariadb-connector-c/) 3.4.12 (LGPL-2.1) statically, so no `libmysql.dll` / `libmysql.so` needs to be shipped with the server. It is built from source in `Projects/mariadb-connector-c` as part of the normal CMake build.

It connects to current MySQL (8.0, 8.4, 9.x) and MariaDB (10.x, 11.x, 12.x) servers, with all their default authentication methods compiled in: `caching_sha2_password`, `sha256_password`, `mysql_native_password`, `client_ed25519` and `parsec`.

TLS is used when the server offers it (server certificates are not verified, the same as libmysql's default). Linux uses the system OpenSSL 3 (`libssl.so.3`, `libcrypto.so.3`), and Windows uses the built-in Schannel.

## Building

- Linux: `./Linux_x64.sh`
- Windows, from Linux (no Windows machine needed): `cross/build-windows.sh` cross-builds `dist/mod_mysql_x86.dll` and `dist/mod_mysql_x64.dll` with llvm-mingw in Docker. MinGW-built modules work with GTAC because the server only talks to a module through its two exported C functions and plain interface classes. The DLLs use the Universal C Runtime, which is part of Windows 10 and later.
- Windows, with Visual Studio: the `.bat` scripts as before.

### Local changes to Connector/C

- `plugins/auth/caching_sha2_pw.c`: `is_connection_secure()` checks for an active TLS session (`pvio->ctls`) instead of `options.use_ssl`, so the password is never sent in cleartext when TLS was requested but the server doesn't support it.
