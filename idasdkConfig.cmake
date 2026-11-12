# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

# idasdkConfig.cmake
# CMake package configuration for IDA SDK

# Set IDASDK directory. A -DIDASDK=<path> cache variable takes precedence over
# the IDASDK environment variable (bootstrap.cmake already applies this when used).
if(NOT DEFINED IDASDK OR IDASDK STREQUAL "")
    if(DEFINED ENV{IDASDK})
        set(IDASDK "$ENV{IDASDK}")
    else()
        message(FATAL_ERROR "IDASDK not set. Pass -DIDASDK=<path> or set the IDASDK environment variable.")
    endif()
endif()

# Auto-detect GitHub SDK layout (files under src/) for the no-bootstrap path,
# so -DIDASDK may point at either the SDK root or its src/ directory.
if(NOT EXISTS "${IDASDK}/include/pro.h" AND EXISTS "${IDASDK}/src/include/pro.h")
    set(IDASDK "${IDASDK}/src")
endif()

# Set IDABIN directory (default to $IDASDK/bin if not specified)
if(NOT DEFINED IDABIN)
    if(DEFINED ENV{IDABIN})
        set(IDABIN "$ENV{IDABIN}")
    else()
        set(IDABIN "${IDASDK}/bin")
    endif()
endif()

# Normalize paths
file(TO_CMAKE_PATH "${IDASDK}" IDASDK)
file(TO_CMAKE_PATH "${IDABIN}" IDABIN)

# Export ida-cmake directory for use by templates and projects
set(IDA_CMAKE_DIR "${CMAKE_CURRENT_LIST_DIR}" CACHE PATH "Path to ida-cmake directory")

# Always use EA64 (64-bit addressing)

# Include our CMake modules
include(${CMAKE_CURRENT_LIST_DIR}/cmake/platform.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/cmake/compiler.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/cmake/targets.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/cmake/utilities.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/cmake/QtSupport.cmake)

# Handle macOS universal binary library merging
if(IDA_UNIVERSAL_BINARY)
    # Map CMake architectures to IDA SDK architecture names
    set(_ida_arch_map_arm64 "arm64")
    set(_ida_arch_map_x86_64 "x64")

    # Create universal libraries for each IDA library. IDA 9.5+ SDKs ship
    # text-based stubs (lib<name>.tbd) that already declare every arch: link
    # one directly (lipo cannot merge them). Older SDKs ship per-arch .dylib
    # files, which are lipo-merged.
    foreach(_lib_basename "ida" "idalib")
        set(_arch_libs "")
        set(_tbd_lib "")
        foreach(_arch ${CMAKE_OSX_ARCHITECTURES})
            set(_ida_arch "${_ida_arch_map_${_arch}}")
            if(NOT _ida_arch)
                message(FATAL_ERROR "Unsupported architecture for universal binary: ${_arch}")
            endif()

            set(_lib_dir "${IDASDK}/lib/${_ida_arch}_${IDA_PLATFORM_NAME}_64")
            if(NOT EXISTS "${_lib_dir}")
                set(_lib_dir "${IDASDK}/lib/${_ida_arch}_${IDA_PLATFORM_NAME}_${IDA_COMPILER}_64")
            endif()
            if(NOT _tbd_lib AND EXISTS "${_lib_dir}/lib${_lib_basename}.tbd")
                set(_tbd_lib "${_lib_dir}/lib${_lib_basename}.tbd")
            endif()
            set(_lib_path "${_lib_dir}/lib${_lib_basename}.dylib")

            if(EXISTS "${_lib_path}")
                list(APPEND _arch_libs "${_lib_path}")
            elseif(NOT EXISTS "${_lib_dir}/lib${_lib_basename}.tbd")
                message(WARNING "Library not found for ${_arch}: ${_lib_path}")
            endif()
        endforeach()

        if(_tbd_lib)
            message(STATUS "Using universal ${_lib_basename} stub: ${_tbd_lib}")
            set(IDA_${_lib_basename}_UNIVERSAL_LIB "${_tbd_lib}" CACHE INTERNAL "")
        elseif(_arch_libs)
            # Create output directory for merged libraries
            set(_merged_lib_dir "${CMAKE_BINARY_DIR}/ida-universal-libs")
            file(MAKE_DIRECTORY "${_merged_lib_dir}")

            set(_merged_lib "${_merged_lib_dir}/lib${_lib_basename}.dylib")

            # Use lipo to create universal library
            execute_process(
                COMMAND lipo -create ${_arch_libs} -output "${_merged_lib}"
                RESULT_VARIABLE _lipo_result
                ERROR_VARIABLE _lipo_error
            )

            if(_lipo_result EQUAL 0)
                message(STATUS "Created universal ${_lib_basename} library: ${_merged_lib}")
                # Store the merged library path
                set(IDA_${_lib_basename}_UNIVERSAL_LIB "${_merged_lib}" CACHE INTERNAL "")
            else()
                message(FATAL_ERROR "Failed to create universal ${_lib_basename} library: ${_lipo_error}")
            endif()
        endif()
    endforeach()

    # Set library paths to use the merged universal libraries
    set(IDA_LIB_PATH "${IDA_ida_UNIVERSAL_LIB}")
    set(IDALIB_PATH "${IDA_idalib_UNIVERSAL_LIB}")
else()
    # Single architecture build - use standard library paths
    set(IDA_LIB_DIR "${IDASDK}/lib/${IDA_LIB_SUFFIX}")
    set(IDA_LIB_PATH "${IDA_LIB_DIR}/${IDA_LIB_NAME}")
    set(IDALIB_PATH "${IDA_LIB_DIR}/${IDALIB_NAME}")
endif()

# Create interface targets
if(NOT TARGET idasdk::plugin)
    add_library(idasdk::plugin INTERFACE IMPORTED)
    set_target_properties(idasdk::plugin PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${IDASDK}/include"
        INTERFACE_COMPILE_DEFINITIONS "__IDP__"
    )

    # Always use EA64
    target_compile_definitions(idasdk::plugin INTERFACE __EA64__)

    # Link to platform and compiler settings
    target_link_libraries(idasdk::plugin INTERFACE
        ida_platform_settings
        ida_compiler_settings
        "${IDA_LIB_PATH}")
endif()

if(NOT TARGET idasdk::loader)
    add_library(idasdk::loader INTERFACE IMPORTED)
    set_target_properties(idasdk::loader PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${IDASDK}/include;${IDASDK}/ldr"
        INTERFACE_COMPILE_DEFINITIONS "__LOADER__"
    )

    # Loaders inherit all settings from plugins
    target_link_libraries(idasdk::loader INTERFACE idasdk::plugin)
endif()

if(NOT TARGET idasdk::procmod)
    add_library(idasdk::procmod INTERFACE IMPORTED)
    set_target_properties(idasdk::procmod PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${IDASDK}/include;${IDASDK}/module"
        INTERFACE_COMPILE_DEFINITIONS "__IDP__"
    )

    # Processor modules inherit all settings from plugins
    target_link_libraries(idasdk::procmod INTERFACE idasdk::plugin)
endif()

# IDALib support
if(NOT TARGET idasdk::idalib)
    add_library(idasdk::idalib INTERFACE IMPORTED)
    set_target_properties(idasdk::idalib PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${IDASDK}/include"
        INTERFACE_COMPILE_DEFINITIONS "IDALIB_IMPL"
    )

    # Link to platform and compiler settings, plus BOTH idalib and ida libraries
    # Note: ida must come BEFORE idalib because both stubs export overlapping
    # symbols (qvector_reserve, qalloc_or_throw, qfree, etc.), but at runtime
    # only libida actually provides them. Wrong order causes two-level namespace
    # binding failures on macOS.
    target_link_libraries(idasdk::idalib INTERFACE
        ida_platform_settings
        ida_compiler_settings
        "${IDA_LIB_PATH}"
        "${IDALIB_PATH}")
endif()

# Debugger module support (optional, disabled by default)
option(IDACMAKE_ENABLE_DEBUGGER "Build debugger module support targets" OFF)

if(IDACMAKE_ENABLE_DEBUGGER)
    # Debugger module support - Base
    if(NOT TARGET idasdk::dbg)
        add_library(idasdk_dbg STATIC
            "${IDASDK}/dbg/debmod.cpp"
            "${IDASDK}/dbg/debmod.h")
        add_library(idasdk::dbg ALIAS idasdk_dbg)

        target_include_directories(idasdk_dbg PUBLIC
            "${IDASDK}/include"
            "${IDASDK}")

        # Always use EA64
        target_compile_definitions(idasdk_dbg PUBLIC __EA64__)

        # Link to platform and compiler settings only
        target_link_libraries(idasdk_dbg PUBLIC
            ida_platform_settings
            ida_compiler_settings)

        # Disable warnings for debmod
        ida_disable_warnings(idasdk_dbg)
    endif()

    # Debugger module support - PC architecture
    if(NOT TARGET idasdk::dbg::pc)
        add_library(idasdk_dbg_pc STATIC
            "${IDASDK}/dbg/pc_debmod.cpp"
            "${IDASDK}/dbg/pc_debmod.h"
            "${IDASDK}/dbg/pc_regs.cpp"
            "${IDASDK}/dbg/pc_regs.hpp")
        add_library(idasdk::dbg::pc ALIAS idasdk_dbg_pc)

        # Inherit from base debugger
        target_link_libraries(idasdk_dbg_pc PUBLIC idasdk::dbg)

        # Disable warnings
        ida_disable_warnings(idasdk_dbg_pc)
    endif()

    # Debugger module support - ARM architecture
    if(NOT TARGET idasdk::dbg::arm)
        add_library(idasdk_dbg_arm STATIC
            "${IDASDK}/dbg/arm_debmod.cpp"
            "${IDASDK}/dbg/arm_debmod.h"
            "${IDASDK}/dbg/arm_regs.cpp"
            "${IDASDK}/dbg/arm_regs.hpp")
        add_library(idasdk::dbg::arm ALIAS idasdk_dbg_arm)

        # Inherit from base debugger
        target_link_libraries(idasdk_dbg_arm PUBLIC idasdk::dbg)

        # Disable warnings
        ida_disable_warnings(idasdk_dbg_arm)
    endif()
endif()

# Detect SDK version
ida_check_sdk_version()

# Export package variables
set(idasdk_FOUND TRUE)
if(NOT DEFINED IDA_SDK_VERSION)
    set(idasdk_VERSION "unknown")
else()
    set(idasdk_VERSION "${IDA_SDK_VERSION}")
endif()
set(idasdk_INCLUDE_DIRS "${IDASDK}/include")
set(idasdk_LIBRARY_DIRS "${IDASDK}/lib")

# Include agent installation functionality
include(${CMAKE_CURRENT_LIST_DIR}/cmake/agent.cmake)
