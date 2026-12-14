disable_rtti()

file(GLOB_RECURSE SOURCES *.cpp *.h)

new_library_shared(mod_mysql "${SOURCES}" "")
target_include_directories(mod_mysql PRIVATE ${MARIADB_CLIENT_INCLUDE_DIRS})
target_link_libraries(mod_mysql mariadbclient)
set_target_properties(mod_mysql PROPERTIES FOLDER modules)

# Don't re-export the statically linked client library's symbols from the module
if(UNIX)
	target_link_options(mod_mysql PRIVATE "-Wl,--exclude-libs,ALL")
endif()
if(WIN32 AND NOT MSVC)
	# Export only what is marked dllexport (RegisterModule/UnregisterModule)
	target_link_options(mod_mysql PRIVATE "-Wl,--exclude-all-symbols")
endif()
