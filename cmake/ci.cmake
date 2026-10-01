# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

# ci.cmake - Build all ida-cmake templates for CI validation
# Usage: cmake -P cmake/ci.cmake
#
# Environment:
#   IDASDK           - Path to IDA SDK (required, ida-cmake must be at $IDASDK/ida-cmake)
#   IDA_CI_ARCH      - Windows host only: x64 (default) or ARM64
#   IDA_CI_TOOLCHAIN - optional CMake toolchain file; builds with Ninja + Release
#                      instead of the host defaults (e.g. the Linux -> Windows
#                      toolchains/x64-windows-clangcl.toolchain.cmake)
#   IDA_CI_BUILD_DIR - optional root for the build trees (default: build-ci/
#                      inside ida-cmake)

cmake_minimum_required(VERSION 3.27)

# Get script directory (ida-cmake root)
get_filename_component(IDA_CMAKE_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)

# Validate IDASDK
if(NOT DEFINED ENV{IDASDK})
    message(FATAL_ERROR "IDASDK environment variable not set")
endif()
set(IDASDK "$ENV{IDASDK}")

message(STATUS "===========================================")
message(STATUS "ida-cmake CI - Building all templates")
message(STATUS "===========================================")
message(STATUS "IDA_CMAKE_ROOT: ${IDA_CMAKE_ROOT}")
message(STATUS "IDASDK: ${IDASDK}")

# Detect generator and build type args. On Windows the target architecture can
# be overridden via the IDA_CI_ARCH environment variable (x64 or ARM64) to
# exercise Windows-on-ARM cross-builds; it defaults to x64. A toolchain file
# (IDA_CI_TOOLCHAIN) takes precedence over both host branches.
set(_CI_TOOLCHAIN "$ENV{IDA_CI_TOOLCHAIN}")
if(_CI_TOOLCHAIN)
    get_filename_component(_CI_TOOLCHAIN "${_CI_TOOLCHAIN}" ABSOLUTE)
    if(NOT EXISTS "${_CI_TOOLCHAIN}")
        message(FATAL_ERROR "IDA_CI_TOOLCHAIN does not exist: ${_CI_TOOLCHAIN}")
    endif()
    set(GENERATOR_ARGS -G Ninja -DCMAKE_BUILD_TYPE=Release
        "-DCMAKE_TOOLCHAIN_FILE=${_CI_TOOLCHAIN}")
    set(BUILD_ARGS "")
    message(STATUS "Toolchain: ${_CI_TOOLCHAIN}")
elseif(WIN32)
    set(_CI_ARCH "$ENV{IDA_CI_ARCH}")
    if(NOT _CI_ARCH)
        set(_CI_ARCH "x64")
    endif()
    set(GENERATOR_ARGS -A ${_CI_ARCH})
    set(BUILD_ARGS --config Release)
    message(STATUS "Target architecture: ${_CI_ARCH}")
else()
    set(GENERATOR_ARGS -DCMAKE_BUILD_TYPE=Release)
    set(BUILD_ARGS "")
endif()

# Templates to build (relative to templates/)
set(TEMPLATES
    plugin
    plugin-vanilla
    plugin-no-bootstrap
    loader
    procmod
    idalib
    idalib-vanilla
)

set(_CI_BUILD_ROOT "$ENV{IDA_CI_BUILD_DIR}")
if(NOT _CI_BUILD_ROOT)
    set(_CI_BUILD_ROOT "${IDA_CMAKE_ROOT}/build-ci")
endif()
message(STATUS "Build root: ${_CI_BUILD_ROOT}")

set(FAILED_TEMPLATES "")
set(PASSED_TEMPLATES "")

foreach(TEMPLATE ${TEMPLATES})
    set(TEMPLATE_DIR "${IDA_CMAKE_ROOT}/templates/${TEMPLATE}")
    set(BUILD_DIR "${_CI_BUILD_ROOT}/${TEMPLATE}")

    message(STATUS "")
    message(STATUS "-------------------------------------------")
    message(STATUS "Building: ${TEMPLATE}")
    message(STATUS "-------------------------------------------")

    # Clean build directory
    file(REMOVE_RECURSE "${BUILD_DIR}")
    file(MAKE_DIRECTORY "${BUILD_DIR}")

    # Special handling for plugin-no-bootstrap (needs CMAKE_PREFIX_PATH)
    if(TEMPLATE STREQUAL "plugin-no-bootstrap")
        set(EXTRA_ARGS -DCMAKE_PREFIX_PATH=${IDA_CMAKE_ROOT})
    else()
        set(EXTRA_ARGS "")
    endif()

    # Configure
    execute_process(
        COMMAND ${CMAKE_COMMAND}
            -S ${TEMPLATE_DIR}
            -B ${BUILD_DIR}
            ${GENERATOR_ARGS}
            ${EXTRA_ARGS}
        RESULT_VARIABLE CONFIG_RESULT
        OUTPUT_VARIABLE CONFIG_OUTPUT
        ERROR_VARIABLE CONFIG_ERROR
    )

    if(NOT CONFIG_RESULT EQUAL 0)
        message(STATUS "FAILED: ${TEMPLATE} (configure)")
        message(STATUS "Output: ${CONFIG_OUTPUT}")
        message(STATUS "Error: ${CONFIG_ERROR}")
        list(APPEND FAILED_TEMPLATES "${TEMPLATE}")
        continue()
    endif()

    # Build
    execute_process(
        COMMAND ${CMAKE_COMMAND}
            --build ${BUILD_DIR}
            ${BUILD_ARGS}
        RESULT_VARIABLE BUILD_RESULT
        OUTPUT_VARIABLE BUILD_OUTPUT
        ERROR_VARIABLE BUILD_ERROR
    )

    if(NOT BUILD_RESULT EQUAL 0)
        message(STATUS "FAILED: ${TEMPLATE} (build)")
        message(STATUS "Output: ${BUILD_OUTPUT}")
        message(STATUS "Error: ${BUILD_ERROR}")
        list(APPEND FAILED_TEMPLATES "${TEMPLATE}")
        continue()
    endif()

    message(STATUS "PASSED: ${TEMPLATE}")
    list(APPEND PASSED_TEMPLATES "${TEMPLATE}")
endforeach()

# Summary
message(STATUS "")
message(STATUS "===========================================")
message(STATUS "CI Summary")
message(STATUS "===========================================")

list(LENGTH PASSED_TEMPLATES PASSED_COUNT)
list(LENGTH FAILED_TEMPLATES FAILED_COUNT)

message(STATUS "Passed: ${PASSED_COUNT}")
foreach(T ${PASSED_TEMPLATES})
    message(STATUS "  - ${T}")
endforeach()

if(FAILED_COUNT GREATER 0)
    message(STATUS "Failed: ${FAILED_COUNT}")
    foreach(T ${FAILED_TEMPLATES})
        message(STATUS "  - ${T}")
    endforeach()
    message(FATAL_ERROR "CI failed: ${FAILED_COUNT} template(s) failed to build")
endif()

message(STATUS "")
message(STATUS "All templates built successfully!")
