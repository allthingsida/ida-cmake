# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

# Linux/macOS host -> Windows x64 target, with clang-cl + lld-link + an xwin
# sysroot. See windows-clangcl-xwin.cmake for the inputs (XWIN_DIR).
#
#   cmake -G Ninja -B build-win-x64 \
#       -DCMAKE_TOOLCHAIN_FILE=<ida-cmake>/toolchains/x64-windows-clangcl.toolchain.cmake

set(IDA_WIN_ARCH x64)
include("${CMAKE_CURRENT_LIST_DIR}/windows-clangcl-xwin.cmake")
