# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

# windows-clangcl-xwin.cmake - shared body of the "Windows from Linux/macOS"
# toolchains.
#
# Builds Windows (MSVC ABI) addons on a non-Windows host with clang-cl and
# lld-link, against the MSVC CRT and Windows SDK downloaded by xwin
# (https://github.com/Jake-Shadle/xwin). Do not pass this file to CMake
# directly; use one of the wrappers, which set IDA_WIN_ARCH and include it:
#
#   -DCMAKE_TOOLCHAIN_FILE=<ida-cmake>/toolchains/x64-windows-clangcl.toolchain.cmake
#   -DCMAKE_TOOLCHAIN_FILE=<ida-cmake>/toolchains/arm64-windows-clangcl.toolchain.cmake
#
# Inputs:
#   XWIN_DIR  the xwin output (-DXWIN_DIR=..., else $ENV{XWIN_DIR}, else ~/xwin).
#             Either a plain `xwin splat` (crt/ + sdk/) or a
#             `xwin splat --use-winsysroot-style` tree (VC/ + Windows Kits/).
#             It must contain the target architecture:
#               xwin --accept-license --arch x86_64,aarch64 splat --output ~/xwin
#             Debug builds also need the debug CRT: add --include-debug-libs.

if(NOT IDA_WIN_ARCH MATCHES "^(x64|arm64)$")
    message(FATAL_ERROR
        "windows-clangcl-xwin.cmake: IDA_WIN_ARCH must be x64 or arm64 "
        "(got '${IDA_WIN_ARCH}'). Use x64-windows-clangcl.toolchain.cmake or "
        "arm64-windows-clangcl.toolchain.cmake instead of this file.")
endif()

set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_VERSION 10.0)

if(IDA_WIN_ARCH STREQUAL "x64")
    set(CMAKE_SYSTEM_PROCESSOR AMD64)
    set(_xwin_triple "x86_64-pc-windows-msvc")
    set(_xwin_arch_dirs x86_64 x64)     # plain splat, then --preserve-ms-arch-notation
else()
    set(CMAKE_SYSTEM_PROCESSOR ARM64)
    set(_xwin_triple "aarch64-pc-windows-msvc")
    set(_xwin_arch_dirs aarch64 arm64)
endif()

# --- the xwin sysroot ---
if(NOT XWIN_DIR)
    if(DEFINED ENV{XWIN_DIR} AND NOT "$ENV{XWIN_DIR}" STREQUAL "")
        set(XWIN_DIR "$ENV{XWIN_DIR}")
    else()
        set(XWIN_DIR "$ENV{HOME}/xwin")
    endif()
endif()
set(XWIN_DIR "${XWIN_DIR}" CACHE PATH "xwin output directory (MSVC CRT + Windows SDK)")
# try_compile projects re-run this file; hand them the same inputs.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES XWIN_DIR IDA_WIN_ARCH)

set(_xwin_splat_hint
    "Create it with:\n"
    "    xwin --accept-license --arch x86_64,aarch64 splat --output ${XWIN_DIR}\n"
    "(add --include-debug-libs for Debug builds. "
    "xwin downloads the MSVC CRT and Windows SDK under Microsoft's license terms.)")

# Resolve the CRT and SDK directories for either layout. The directories are
# passed explicitly (rather than clang-cl's /winsysroot) because xwin names the
# library arch dirs x86_64/aarch64 unless --preserve-ms-arch-notation is given.
function(_xwin_newest OUT GLOB_EXPR)
    file(GLOB _found LIST_DIRECTORIES TRUE "${GLOB_EXPR}")
    if(_found)
        list(SORT _found COMPARE NATURAL ORDER DESCENDING)
        list(GET _found 0 _found)
    endif()
    set(${OUT} "${_found}" PARENT_SCOPE)
endfunction()

if(EXISTS "${XWIN_DIR}/VC/Tools/MSVC")
    _xwin_newest(_xwin_msvc "${XWIN_DIR}/VC/Tools/MSVC/*")
    _xwin_newest(_xwin_sdk_inc "${XWIN_DIR}/Windows Kits/10/Include/*")
    get_filename_component(_xwin_sdk_ver "${_xwin_sdk_inc}" NAME)
    set(_xwin_crt_inc "${_xwin_msvc}/include")
    set(_xwin_crt_lib "${_xwin_msvc}/lib")
    set(_xwin_sdk_lib "${XWIN_DIR}/Windows Kits/10/Lib/${_xwin_sdk_ver}")
elseif(EXISTS "${XWIN_DIR}/crt/include" AND EXISTS "${XWIN_DIR}/sdk/include")
    set(_xwin_crt_inc "${XWIN_DIR}/crt/include")
    set(_xwin_crt_lib "${XWIN_DIR}/crt/lib")
    set(_xwin_sdk_inc "${XWIN_DIR}/sdk/include")
    set(_xwin_sdk_lib "${XWIN_DIR}/sdk/lib")
else()
    set(_xwin_crt_inc "")
endif()
if(NOT EXISTS "${_xwin_crt_inc}" OR NOT EXISTS "${_xwin_sdk_lib}")
    message(FATAL_ERROR "XWIN_DIR='${XWIN_DIR}' is not an xwin splat. " ${_xwin_splat_hint})
endif()

# --- the LLVM tools ---
# Distro packages often ship only versioned names (clang-cl-20, lld-link-20).
# The newest versioned clang-cl wins (the MSVC STL needs a recent Clang), and
# the other tools are taken from the same LLVM version where possible: ThinLTO
# bitcode from one LLVM cannot be read by an older lld-link.
set(_llvm_versions 22 21 20 19 18 17 16 15)
set(_llvm_hints
    /opt/homebrew/opt/llvm/bin    # Homebrew, Apple silicon
    /usr/local/opt/llvm/bin       # Homebrew, Intel
    /opt/homebrew/opt/lld/bin
    /usr/local/opt/lld/bin)
function(_xwin_find_tool VAR TOOL PREFERRED_VERSION)
    if(${VAR})
        return()
    endif()
    set(_names "")
    if(PREFERRED_VERSION)
        list(APPEND _names ${TOOL}-${PREFERRED_VERSION})
    endif()
    foreach(_v IN LISTS _llvm_versions)
        list(APPEND _names ${TOOL}-${_v})
    endforeach()
    list(APPEND _names ${TOOL})
    find_program(${VAR} NAMES ${_names} HINTS ${_llvm_hints})
    if(NOT ${VAR})
        message(FATAL_ERROR "windows-clangcl-xwin.cmake: ${TOOL} not found. "
            "Install clang, lld and llvm (e.g. `apt install clang-20 lld-20 llvm-20`).")
    endif()
endfunction()

_xwin_find_tool(_xwin_clang_cl clang-cl "")
get_filename_component(_xwin_clang_cl_name "${_xwin_clang_cl}" NAME)
set(_xwin_llvm_version "")
if(_xwin_clang_cl_name MATCHES "-([0-9]+)$")
    set(_xwin_llvm_version "${CMAKE_MATCH_1}")
endif()
_xwin_find_tool(_xwin_lld_link lld-link "${_xwin_llvm_version}")
_xwin_find_tool(_xwin_llvm_lib llvm-lib "${_xwin_llvm_version}")
_xwin_find_tool(_xwin_llvm_rc  llvm-rc  "${_xwin_llvm_version}")
_xwin_find_tool(_xwin_llvm_mt  llvm-mt  "${_xwin_llvm_version}")

set(CMAKE_C_COMPILER   "${_xwin_clang_cl}")
set(CMAKE_CXX_COMPILER "${_xwin_clang_cl}")
set(CMAKE_LINKER       "${_xwin_lld_link}" CACHE FILEPATH "Linker")
set(CMAKE_AR           "${_xwin_llvm_lib}" CACHE FILEPATH "Archiver")
set(CMAKE_RC_COMPILER  "${_xwin_llvm_rc}"  CACHE FILEPATH "Resource compiler")
set(CMAKE_MT           "${_xwin_llvm_mt}"  CACHE FILEPATH "Manifest tool")

# --- compile and link flags ---
set(_xwin_cflags "--target=${_xwin_triple}")
set(_xwin_lflags "")

foreach(_inc "${_xwin_crt_inc}" "${_xwin_sdk_inc}/ucrt" "${_xwin_sdk_inc}/um"
             "${_xwin_sdk_inc}/shared" "${_xwin_sdk_inc}/winrt")
    string(APPEND _xwin_cflags " /imsvc \"${_inc}\"")
endforeach()

unset(_xwin_arch)
foreach(_a IN LISTS _xwin_arch_dirs)
    if(EXISTS "${_xwin_crt_lib}/${_a}" AND EXISTS "${_xwin_sdk_lib}/um/${_a}")
        set(_xwin_arch "${_a}")
        break()
    endif()
endforeach()
if(NOT _xwin_arch)
    list(JOIN _xwin_arch_dirs "|" _xwin_arch_list)
    message(FATAL_ERROR "XWIN_DIR='${XWIN_DIR}' has no ${IDA_WIN_ARCH} libraries "
        "(looked for {${_xwin_arch_list}} under ${_xwin_crt_lib} and ${_xwin_sdk_lib}/um). "
        ${_xwin_splat_hint})
endif()
foreach(_lib "${_xwin_crt_lib}" "${_xwin_sdk_lib}/um" "${_xwin_sdk_lib}/ucrt")
    string(APPEND _xwin_lflags " /libpath:\"${_lib}/${_xwin_arch}\"")
endforeach()

# CMake probes the compiler in Debug by default, which links the debug CRT;
# a default xwin splat has none (it needs --include-debug-libs).
set(CMAKE_TRY_COMPILE_CONFIGURATION Release)

# CMAKE_<LANG>_FLAGS_INIT composes with CMake's own platform defaults and with
# $CFLAGS/$CXXFLAGS/$LDFLAGS when the cache entry is first created. But a cache
# entry the user already set (-DCMAKE_CXX_FLAGS=...) makes CMake skip _INIT,
# which would silently drop the target and the sysroot; in that case add them
# on top of the user's value with a normal variable that shadows the cache.
macro(_xwin_add_flags VAR FLAGS)
    set(${VAR}_INIT "${FLAGS}")
    if(DEFINED CACHE{${VAR}})
        string(FIND " $CACHE{${VAR}} " " ${FLAGS} " _xwin_seen)
        if(_xwin_seen EQUAL -1)
            string(STRIP "$CACHE{${VAR}} ${FLAGS}" ${VAR})
        endif()
    endif()
endmacro()

string(STRIP "${_xwin_lflags}" _xwin_lflags)
foreach(_lang C CXX)
    _xwin_add_flags(CMAKE_${_lang}_FLAGS "${_xwin_cflags}")
endforeach()
foreach(_kind EXE SHARED MODULE)
    _xwin_add_flags(CMAKE_${_kind}_LINKER_FLAGS "${_xwin_lflags}")
endforeach()

# Look for libraries and headers in the Windows sysroot only, never the host's.
# Programs come from the host; packages from both, so CMAKE_PREFIX_PATH entries
# such as ida-cmake itself still resolve.
set(CMAKE_FIND_ROOT_PATH "${XWIN_DIR}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE BOTH)
