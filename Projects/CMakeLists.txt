# MariaDB Connector/C (LGPL-2.1), built as a static client library and linked
# into mod_mysql. It speaks the libmysql API and supports every current
# authentication method of both MySQL and MariaDB servers:
#   caching_sha2_password, sha256_password (MySQL 8.0+ / 8.4 / 9.x)
#   mysql_native_password, client_ed25519, parsec (MariaDB 10.x / 11.x+)
# TLS uses OpenSSL on Linux and Schannel (built into Windows) on Windows.

set(WITH_UNIT_TESTS OFF CACHE BOOL "" FORCE)
set(WITH_CURL OFF CACHE BOOL "" FORCE)
set(WITH_DYNCOL OFF CACHE BOOL "" FORCE)
set(WITH_MYSQLCOMPAT OFF CACHE BOOL "" FORCE)
set(WITH_DOCS OFF CACHE BOOL "" FORCE)
set(WITH_MSI OFF CACHE BOOL "" FORCE)
set(WITH_SSL ON CACHE STRING "" FORCE)
set(WITH_EXTERNAL_ZLIB OFF CACHE BOOL "" FORCE)

# Match the old libmysql behaviour: use TLS when the server offers it, but do
# not reject servers with self-signed certificates (the MySQL/MariaDB default).
set(DEFAULT_SSL_VERIFY_SERVER_CERT OFF CACHE BOOL "" FORCE)

# Compile the authentication plugins into the library instead of loading them
# from a plugin directory at runtime, so nothing extra has to be shipped.
foreach(PLUGIN CACHING_SHA2_PASSWORD SHA256_PASSWORD CLIENT_ED25519 PARSEC DIALOG MYSQL_CLEAR_PASSWORD)
	set(CLIENT_PLUGIN_${PLUGIN} "STATIC" CACHE STRING "" FORCE)
endforeach()

# Not needed by the module
foreach(PLUGIN AUTH_GSSAPI_CLIENT REMOTE_IO REPLICATION MYSQL_OLD_PASSWORD ZSTD)
	set(CLIENT_PLUGIN_${PLUGIN} "OFF" CACHE STRING "" FORCE)
endforeach()

# Connector/C's bundled zlib looks for its headers under CMAKE_SOURCE_DIR
include_directories("${CMAKE_CURRENT_SOURCE_DIR}/mariadb-connector-c/external/zlib")

# Keep Connector/C's install rules (headers, libmariadb, plugins) out of our
# install tree: only the module itself is installed.
set(MOD_MYSQL_SKIP_INSTALL ON)
function(install)
	if(NOT MOD_MYSQL_SKIP_INSTALL)
		_install(${ARGV})
	endif()
endfunction()

add_subdirectory(mariadb-connector-c EXCLUDE_FROM_ALL)

set(MOD_MYSQL_SKIP_INSTALL OFF)

set(MARIADB_CLIENT_INCLUDE_DIRS
	"${CMAKE_CURRENT_SOURCE_DIR}/mariadb-connector-c/include"
	"${CMAKE_CURRENT_BINARY_DIR}/mariadb-connector-c/include")

add_subdirectory(mod_mysql)
