# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

cmake_minimum_required(VERSION 3.27)
project(myloader)
set(CMAKE_CXX_STANDARD 17)

# Include IDA SDK bootstrap
include($ENV{IDASDK}/ida-cmake/bootstrap.cmake)
find_package(idasdk REQUIRED)

# Convert paths to native format
set(SAMPLE_FILE "${IDA_CMAKE_DIR}/samples/myff.bin")
file(TO_NATIVE_PATH "${SAMPLE_FILE}" SAMPLE_FILE)

# Add loader
ida_add_loader(myloader
    SOURCES
        loader.cpp
    # Debugging: F5 in Visual Studio (or VS Code) starts IDA with these arguments.
    # Common additions: -c (new database) -A (no dialogs) -T<loader description> (force this loader)
    DEBUG_ARGS
        "${SAMPLE_FILE}"
    # DEBUG_PROGRAM "${IDABIN}/idat.exe"              # optional: text-mode IDA (default: ida.exe)
    # DEBUG_WORKING_DIR "${CMAKE_CURRENT_SOURCE_DIR}"  # optional: this is the default
)