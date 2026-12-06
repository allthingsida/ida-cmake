# Copyright (c) 2019-2026 Elias Bachaalany
# SPDX-License-Identifier: LicenseRef-Human-Origin-Source-1.0
#
# This file is licensed under the Human-Origin Source License v1.0.
# See LICENSE.

# =================================================================
# Qt Support for IDA SDK
# =================================================================
# Provides Qt6 building and auto-detection for IDA plugins.
#
# Features:
#   - build_qt target: Builds Qt6 from source with QT_NAMESPACE=QT
#   - Auto-detection: Finds Qt6 in ${CMAKE_BINARY_DIR}/qt-install/
#   - Cross-platform: Windows, Linux, macOS
#
# Usage:
#   cmake -B build -DIDA_CMAKE_ENABLE_QT_BUILD=ON  # Opt in to building Qt from source
#   cmake --build build --target build_qt          # Build Qt (once, ~1-2 hours)
#   cmake -B build                                  # Reconfigure (finds Qt)
#   cmake --build build                             # Build with Qt support
# =================================================================

# Building Qt from source is an expensive, rarely-needed operation (~1-2 hours,
# ~2GB download+build). It is OFF by default, so the `build_qt` target and its Qt6
# ExternalProject are not even created for the ~99% of builds that never compile Qt.
# Enable it only when you actually need to build Qt:
#   cmake -B build -DIDA_CMAKE_ENABLE_QT_BUILD=ON
# Auto-detection of an already-built Qt (below) ALWAYS runs, so a plugin can still
# opt in to Qt (find_package(Qt6)) without this flag once Qt has been built once.
option(IDA_CMAKE_ENABLE_QT_BUILD "Build Qt6 from source (creates the build_qt target)" OFF)

# =================================================================
# Qt version: match the Qt that IDA itself ships
# =================================================================
# IDA 9.2-9.4 ship Qt 6.8.2; IDA 9.5 ships Qt 6.12.0 (Qt6Core.dll 6.12.0, MSVC 2022).
# A plugin must be compiled against the same Qt major.minor as IDA. This module runs
# before ida_check_sdk_version(), so read IDA_SDK_VERSION from pro.h directly.
set(_ida_qt_sdk_version 0)
if(EXISTS "${IDASDK}/include/pro.h")
    file(STRINGS "${IDASDK}/include/pro.h" _ida_qt_pro_line
        REGEX "^#define[ \t]+IDA_SDK_VERSION[ \t]+[0-9]+")
    if(_ida_qt_pro_line)
        string(REGEX REPLACE ".*IDA_SDK_VERSION[ \t]+([0-9]+).*" "\\1"
            _ida_qt_sdk_version "${_ida_qt_pro_line}")
    endif()
endif()
if(_ida_qt_sdk_version GREATER_EQUAL 950)
    set(_ida_qt_default_version "6.12.0")
else()
    set(_ida_qt_default_version "6.8.2")
endif()

set(IDA_QT_VERSION "" CACHE STRING
    "Qt version (empty: match the IDA SDK, i.e. 6.12.0 for IDA 9.5+ and 6.8.2 for 9.2-9.4)")
if(IDA_QT_VERSION)
    set(QT_VERSION "${IDA_QT_VERSION}")
else()
    set(QT_VERSION "${_ida_qt_default_version}")
endif()

# SHA256 of qt-everywhere-src-<version>.tar.xz (from download.qt.io *.sha256)
set(_ida_qt_sha256_6.8.2  "659d8bb5931afac9ed5d89a78e868e6bd00465a58ab566e2123db02d674be559")
set(_ida_qt_sha256_6.12.0 "98ff4f44bac6ec3e1e62ee2a4316ae0e3d15badb015d753cc0268a20db52f165")
string(REGEX MATCH "^[0-9]+\\.[0-9]+" _ida_qt_major_minor "${QT_VERSION}")
set(QT_SOURCE_URL "https://download.qt.io/archive/qt/${_ida_qt_major_minor}/${QT_VERSION}/single/qt-everywhere-src-${QT_VERSION}.tar.xz")
set(QT_SOURCE_SHA256 "${_ida_qt_sha256_${QT_VERSION}}")
set(QT_INSTALL_PREFIX "${CMAKE_BINARY_DIR}/qt-install" CACHE PATH "Qt installation directory")
message(STATUS "IDA Qt version: ${QT_VERSION} (IDA SDK ${_ida_qt_sdk_version})")

# On Windows, link Qt plugins against the Qt import libraries that the IDA SDK ships
# (lib/<arch>_win_qt: the 9.0-9.3 and 9.5 SDKs; not the GitHub 9.4 release). Those are
# built with QT_NAMESPACE=QT and match IDA's
# own Qt DLLs, so a stock (non-namespaced) Qt of the same version is enough to supply
# the headers and moc: no Qt build is needed. See ida_qt_use_sdk_import_libs() below.
option(IDA_QT_USE_SDK_IMPORT_LIBS
    "Windows: link Qt plugins against the IDA SDK's Qt import libraries when the Qt found is not namespaced" ON)

# =================================================================
# Auto-detect existing Qt installation
# =================================================================

if(EXISTS "${QT_INSTALL_PREFIX}/lib/cmake/Qt6")
    set(Qt6_DIR "${QT_INSTALL_PREFIX}/lib/cmake/Qt6" CACHE PATH "Qt6 CMake directory" FORCE)
    message(STATUS "Found IDA-built Qt6 at: ${Qt6_DIR}")
endif()

# =================================================================
# build_qt target: Build Qt6 from source (only when explicitly enabled)
# =================================================================
if(IDA_CMAKE_ENABLE_QT_BUILD)

include(ExternalProject)

# Where Qt's source and build trees go. Qt's build tree is deep: on Windows, generated
# object paths exceed MAX_PATH from a long build directory and cl fails with
# "C1083: Cannot open compiler generated file: '': Invalid argument". Use a short root there.
set(IDA_QT_BUILD_ROOT "${CMAKE_BINARY_DIR}" CACHE PATH
    "Directory for Qt's download, source and build trees (keep it short on Windows, e.g. C:/qtb)")
if(WIN32)
    string(LENGTH "${IDA_QT_BUILD_ROOT}" _ida_qt_root_len)
    if(_ida_qt_root_len GREATER 50)
        message(WARNING "build_qt: '${IDA_QT_BUILD_ROOT}' is ${_ida_qt_root_len} characters long. "
            "Qt's build tree may exceed the Windows path limit (cl error C1083). "
            "Reconfigure with -DIDA_QT_BUILD_ROOT=<short path>, e.g. C:/qtb")
    endif()
endif()

# Platform-specific Qt configure options
if(WIN32)
    set(QT_PLATFORM_OPTS
        -DCMAKE_C_COMPILER=cl
        -DCMAKE_CXX_COMPILER=cl
        -DQT_QMAKE_TARGET_MKSPEC=win32-msvc
    )
elseif(APPLE)
    set(QT_PLATFORM_OPTS
        -DCMAKE_OSX_ARCHITECTURES=x86_64$<SEMICOLON>arm64  # Universal binary
        -DCMAKE_OSX_DEPLOYMENT_TARGET=10.15
    )
else()
    set(QT_PLATFORM_OPTS
        # Linux defaults
    )
endif()

# QtNetwork: off for 6.8 (not needed by plugins). From Qt 6.12 on, qtbase's windeployqt
# links Qt6::Network, so configuring with network off fails ("Target windeployqt links to
# Qt6::Network but the target was not found"). IDA 9.5 ships Qt6Network.dll anyway.
# Pass ON explicitly: a qt-build cache left by an earlier configure keeps OFF otherwise.
if(QT_VERSION VERSION_LESS "6.12")
    set(_ida_qt_network_opt -DFEATURE_network=OFF)
else()
    set(_ida_qt_network_opt -DFEATURE_network=ON)
endif()

# Qt configure arguments
# Build only essential modules for IDA plugins (qtbase only)
set(QT_CONFIGURE_ARGS
    -DQT_BUILD_EXAMPLES=OFF
    -DQT_BUILD_TESTS=OFF
    -DQT_NAMESPACE=QT                    # IDA requirement!
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX=${QT_INSTALL_PREFIX}

    # Build only qtbase module (Core, Gui, Widgets, OpenGL)
    -DQT_BUILD_SUBMODULES=qtbase

    # Essential features for IDA plugins
    -DFEATURE_gui=ON
    -DFEATURE_widgets=ON
    -DFEATURE_opengl=ON

    # Disable unneeded features
    ${_ida_qt_network_opt}
    -DFEATURE_sql=OFF
    -DFEATURE_dbus=OFF
    -DFEATURE_concurrent=OFF
    -DFEATURE_printsupport=OFF
    -DQT_FEATURE_animation=OFF
    -DQT_FEATURE_pdf=OFF
    -DQT_FEATURE_assistant=OFF
    ${QT_PLATFORM_OPTS}
)

# Verify the source archive when its hash is known (the versions IDA ships)
if(QT_SOURCE_SHA256)
    set(_ida_qt_url_hash URL_HASH "SHA256=${QT_SOURCE_SHA256}")
else()
    set(_ida_qt_url_hash "")
    message(WARNING "build_qt: no known SHA256 for Qt ${QT_VERSION}; the download is not verified")
endif()

# Create initial cache file to completely block vcpkg
set(QT_INITIAL_CACHE_FILE "${CMAKE_BINARY_DIR}/qt-initial-cache.cmake")
file(WRITE "${QT_INITIAL_CACHE_FILE}" "
# Block vcpkg completely
unset(CMAKE_TOOLCHAIN_FILE CACHE)
unset(VCPKG_TARGET_TRIPLET CACHE)
unset(VCPKG_INSTALLED_DIR CACHE)
unset(VCPKG_MANIFEST_MODE CACHE)
unset(Z_VCPKG_ROOT_DIR CACHE)

# Explicitly set compilers
set(CMAKE_C_COMPILER \"${CMAKE_C_COMPILER}\" CACHE FILEPATH \"C compiler\" FORCE)
set(CMAKE_CXX_COMPILER \"${CMAKE_CXX_COMPILER}\" CACHE FILEPATH \"CXX compiler\" FORCE)
")

ExternalProject_Add(qt6_external
    PREFIX "${IDA_QT_BUILD_ROOT}/qt-prefix"
    URL ${QT_SOURCE_URL}
    ${_ida_qt_url_hash}
    SOURCE_DIR "${IDA_QT_BUILD_ROOT}/qt-src"
    BINARY_DIR "${IDA_QT_BUILD_ROOT}/qt-build"

    CMAKE_GENERATOR Ninja  # Qt requires Ninja on Windows for proper config tests
    CMAKE_CACHE_ARGS
        -C${QT_INITIAL_CACHE_FILE}  # Load initial cache to block vcpkg
    CMAKE_ARGS
        ${QT_CONFIGURE_ARGS}

    BUILD_COMMAND ${CMAKE_COMMAND} --build . --config Release --parallel
    INSTALL_COMMAND ${CMAKE_COMMAND} --install . --config Release

    EXCLUDE_FROM_ALL TRUE
)

# Create step targets but exclude them from ALL_BUILD
ExternalProject_Add_StepTargets(qt6_external download configure build install)
set_target_properties(qt6_external-download qt6_external-configure qt6_external-build qt6_external-install
    PROPERTIES EXCLUDE_FROM_ALL TRUE
)

# Custom target for user-friendly invocation
add_custom_target(build_qt
    COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target qt6_external
    COMMAND ${CMAKE_COMMAND} -E echo "========================================"
    COMMAND ${CMAKE_COMMAND} -E echo "Qt6 built successfully!"
    COMMAND ${CMAKE_COMMAND} -E echo "Installed to: ${QT_INSTALL_PREFIX}"
    COMMAND ${CMAKE_COMMAND} -E echo "========================================"
    COMMAND ${CMAKE_COMMAND} -E echo "Reconfiguring to detect Qt..."
    COMMAND ${CMAKE_COMMAND} ${CMAKE_SOURCE_DIR} -B ${CMAKE_BINARY_DIR}
    COMMAND ${CMAKE_COMMAND} -E echo "========================================"
    COMMAND ${CMAKE_COMMAND} -E echo "Ready! Run: cmake --build ${CMAKE_BINARY_DIR}"
    COMMAND ${CMAKE_COMMAND} -E echo "========================================"
    COMMENT "Building Qt ${QT_VERSION} with QT_NAMESPACE=QT (this will take 1-2 hours)..."
    VERBATIM
)

endif() # IDA_CMAKE_ENABLE_QT_BUILD

# =================================================================
# ida_qt_use_sdk_import_libs(<target> <component>...)
# =================================================================
# Windows only. When the Qt found by find_package(Qt6) is a stock build (Qt6::Core has
# no QT_NAMESPACE property) and the IDA SDK ships Qt import libraries
# (lib/<arch>_win_qt), make Qt6::<component> link against the SDK's import libraries
# and compile <target> with QT_NAMESPACE=QT. The stock Qt then only supplies headers
# and moc, and the plugin binds to IDA's own (namespaced) Qt DLLs. A namespaced Qt
# (e.g. one built by build_qt) is used as is. ida_add_plugin(TYPE QT) calls this.
function(ida_qt_use_sdk_import_libs TARGET)
    if(NOT WIN32 OR NOT IDA_QT_USE_SDK_IMPORT_LIBS OR NOT ARGN)
        return()
    endif()
    set(_libdir "${IDASDK}/lib/${IDA_ARCH}_win_qt")
    if(NOT EXISTS "${_libdir}")
        return()  # e.g. the GitHub ida-sdk 9.4 release ships no Qt import libraries
    endif()

    # Is the Qt we found already namespaced? Then its own libraries are right. Qt 6 records
    # the namespace on the Qt6::Core target (property QT_NAMESPACE, and QT_NAMESPACE=<ns> in
    # its INTERFACE_COMPILE_DEFINITIONS), not in qconfig.h.
    if(NOT TARGET Qt6::Core)
        return()
    endif()
    set(_core Qt6::Core)
    get_target_property(_aliased ${_core} ALIASED_TARGET)
    if(_aliased)
        set(_core "${_aliased}")
    endif()
    get_target_property(_ns ${_core} QT_NAMESPACE)
    if(_ns)
        return()
    endif()

    # The stock Qt must match IDA's Qt major.minor (headers, moc output, inline code)
    string(REGEX MATCH "^[0-9]+\\.[0-9]+" _want "${QT_VERSION}")
    string(REGEX MATCH "^[0-9]+\\.[0-9]+" _have "${Qt6_VERSION}")
    if(_want AND _have AND NOT _have VERSION_EQUAL _want)
        message(WARNING "${TARGET}: found Qt ${Qt6_VERSION}, but this IDA SDK ships Qt ${QT_VERSION}; "
            "point CMAKE_PREFIX_PATH or Qt6_DIR at a Qt ${_want}.x installation")
    endif()

    # Redirect every Qt DLL the plugin links, including transitive ones (Qt6::Widgets brings
    # Qt6::Gui and Qt6::Core), to the SDK's import library. A module the SDK has no import
    # library for (e.g. Qt6OpenGL before 9.5) keeps the stock one: harmless while unused, and
    # any use fails at link time (the plugin's QT:: symbols are not in a stock library).
    set(_todo ${ARGN})
    set(_seen "")
    set(_comps "")
    set(_missing "")
    while(_todo)
        list(POP_FRONT _todo _comp)
        if(_comp IN_LIST _seen OR NOT TARGET Qt6::${_comp})
            continue()
        endif()
        list(APPEND _seen ${_comp})
        set(_tgt "Qt6::${_comp}")
        get_target_property(_aliased ${_tgt} ALIASED_TARGET)
        if(_aliased)
            set(_tgt "${_aliased}")
        endif()
        get_target_property(_type ${_tgt} TYPE)
        if(_type STREQUAL "SHARED_LIBRARY")
            if(EXISTS "${_libdir}/Qt6${_comp}.lib")
                list(APPEND _comps ${_comp})
            else()
                list(APPEND _missing Qt6${_comp})
            endif()
        endif()
        get_target_property(_deps ${_tgt} INTERFACE_LINK_LIBRARIES)
        if(_deps)
            string(REGEX MATCHALL "Qt6::[A-Za-z0-9_]+" _deps "${_deps}")
            list(TRANSFORM _deps REPLACE "^Qt6::" "")
            list(APPEND _todo ${_deps})
        endif()
    endwhile()
    if(_missing)
        list(JOIN _missing ", " _missing)
        message(WARNING "${TARGET}: the IDA SDK ships no Qt import library for ${_missing} (${_libdir}); "
            "they stay on the stock Qt, so using them fails to link")
    endif()

    foreach(_comp IN LISTS _comps)
        set(_tgt "Qt6::${_comp}")
        get_target_property(_aliased ${_tgt} ALIASED_TARGET)
        if(_aliased)
            set(_tgt "${_aliased}")
        endif()
        set(_implib "${_libdir}/Qt6${_comp}.lib")
        get_target_property(_done ${_tgt} IDA_SDK_IMPORT_LIB)
        if(NOT _done)
            # Every configuration links the SDK's (release) import library: IDA's Qt DLLs
            # exist only in release form.
            set_target_properties(${_tgt} PROPERTIES IMPORTED_IMPLIB "${_implib}" IDA_SDK_IMPORT_LIB TRUE)
            get_target_property(_configs ${_tgt} IMPORTED_CONFIGURATIONS)
            foreach(_cfg IN LISTS _configs)
                set_target_properties(${_tgt} PROPERTIES IMPORTED_IMPLIB_${_cfg} "${_implib}")
            endforeach()
        endif()
    endforeach()

    target_compile_definitions(${TARGET} PRIVATE QT_NAMESPACE=QT)
    message(STATUS "${TARGET}: Qt ${Qt6_VERSION} headers/moc, linking the IDA SDK's Qt import libraries (${_libdir})")
endfunction()

# Help message (only when Qt isn't already available)
if(NOT Qt6_FOUND AND NOT TARGET Qt6::Core)
    message(STATUS "================================================================")
    if(IDA_CMAKE_ENABLE_QT_BUILD)
        message(STATUS "Qt6 not found. To build Qt plugins (qproject, qwindow):")
        message(STATUS "  cmake --build ${CMAKE_BINARY_DIR} --target build_qt")
    else()
        message(STATUS "Qt6 not found - Qt plugins (qproject, qwindow) are disabled.")
        message(STATUS "  To build Qt from source, reconfigure with -DIDA_CMAKE_ENABLE_QT_BUILD=ON")
    endif()
    message(STATUS "================================================================")
endif()
