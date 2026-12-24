# SPDX-License-Identifier: GPL-3.0-or-later
# The core of KeePassXC without its windows. See README.md
find_package(Qt6 REQUIRED COMPONENTS Concurrent Gui)
find_package(ZLIB REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(BOTAN REQUIRED IMPORTED_TARGET botan-3)

file(GLOB_RECURSE KEEPASSXC CONFIGURE_DEPENDS keepassxc/*.cpp keepassxc/*.c keepassxc/*.h)
add_library(engine STATIC ${KEEPASSXC} shim/ChallengeResponseKey.cpp)
set_target_properties(engine PROPERTIES AUTOMOC ON)
target_include_directories(engine PUBLIC shim keepassxc keepassxc/zxcvbn)
target_compile_options(engine PRIVATE -w) # its warnings are for its own project
target_compile_definitions(engine PRIVATE QT_NO_DEBUG_OUTPUT QT_NO_WARNING_OUTPUT) # they name entries, and logs are kept
target_link_libraries(engine PUBLIC Qt6::Concurrent Qt6::Gui PkgConfig::BOTAN ZLIB::ZLIB)
