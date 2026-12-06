# ida-cmake - CMake Build System for the IDA SDK

CMake build system for developing IDA Pro addons (plugins, loaders, processor modules and standalone idalib apps) using the IDA SDK.

>For IDA 9.1 and below, please check the [9.1](https://github.com/allthingsida/ida-cmake/tree/9.1) branch.

> **Relationship to the IDA SDK's bundled CMake.** Since IDA SDK 9.4, the SDK ships its own CMake layout (under the SDK's `cmake/` folder) that is *based on* ida-cmake — see the SDK's `cmake/ACKNOWLEDGMENTS.md`, which credits this project. ida-cmake is independent and self-contained: it does not use, require, or depend on the SDK's bundled copy. Install ida-cmake in its own `$IDASDK/ida-cmake` directory and it drives the build entirely on its own.

## Two Ways to Use ida-cmake

ida-cmake provides **two approaches** for building IDA addons:

1. **Convenience Functions** (Recommended) - Simple one-liners like `ida_add_plugin()`
2. **Standard CMake** - Traditional `add_library()`/`add_executable()` with the provided interface targets

Both approaches are fully supported. Choose based on your preference!

> This dual approach follows the same pattern used by major projects like Qt (`qt_add_executable()`), LLVM (`add_llvm_library()`), and CUDA (`cuda_add_library()`) - providing convenience functions while maintaining full standard CMake compatibility.

## Quick Start

### 1. Prerequisites

- CMake 3.27 or later
- IDA SDK 9.2, 9.3, 9.4, or 9.5 (set `IDASDK` environment variable, or pass `-DIDASDK=<path>` per build)
- Visual Studio 2022 (Windows) / GCC/Clang (Linux/macOS)
- Optional, to build Windows addons on Linux/macOS: Clang 19+ and xwin (see
  [Windows Addons from Linux or macOS](#windows-addons-from-linux-or-macos-x64-and-arm64))

> **Selecting an SDK per build:** `-DIDASDK=<path>` takes precedence over the `IDASDK`
> environment variable, so you can build against an alternate SDK (e.g. a 9.4 working
> copy) without changing your global environment:
> ```bash
> cmake -B build -DIDASDK=/path/to/idasdk94
> ```

### 2. Setup

<u>Windows</u>

```batch
# Set environment variable (Windows)
set IDASDK=C:\idasdk92
git clone https://github.com/allthingsida/ida-cmake.git %IDASDK%/ida-cmake
```

<u>Linux/macOS</u>

```bash
# Set environment variable (Linux/macOS)
export IDASDK=/path/to/idasdk92

# Clone ida-cmake into your SDK folder
git clone https://github.com/allthingsida/ida-cmake.git $IDASDK/ida-cmake
```

> **Alternative:** For advanced users who prefer not to include bootstrap.cmake directly, see [`templates/plugin-no-bootstrap/`](templates/plugin-no-bootstrap/) for the `CMAKE_PREFIX_PATH` approach that allows ida-cmake to be installed anywhere.

### 3. Create Your First Plugin

#### Option A: Using Convenience Functions (Recommended)

Create a `CMakeLists.txt`:

```cmake
cmake_minimum_required(VERSION 3.27)
project(myplugin)
set(CMAKE_CXX_STANDARD 17)

# Include IDA SDK bootstrap
include($ENV{IDASDK}/ida-cmake/bootstrap.cmake)
find_package(idasdk REQUIRED)

# Add plugin with one simple function
ida_add_plugin(myplugin
    SOURCES main.cpp
)
```

#### Option B: Using Standard CMake

If you prefer vanilla CMake, use our interface targets directly. See [`templates/plugin-vanilla/`](templates/plugin-vanilla/) for a complete example:

```cmake
# Standard CMake approach
add_library(myplugin SHARED main.cpp)
target_link_libraries(myplugin PRIVATE idasdk::plugin)

# Plus platform-specific settings (see template for details)
```

Build (same for both approaches):

```bash
cmake -B build
cmake --build build --config Release
```

Your plugin will be automatically deployed to `$IDABIN/plugins/`.

## API Reference

### Core Functions

#### `ida_add_plugin(name ...)`
Creates an IDA plugin target.

```cmake
ida_add_plugin(myplugin
    SOURCES main.cpp utils.cpp
    LIBRARIES Boost::filesystem  # Optional: additional libraries
    INCLUDES ${CMAKE_SOURCE_DIR}/include  # Optional: additional includes
    DEFINES MY_DEBUG=1  # Optional: preprocessor definitions
    OUTPUT_NAME custom_name  # Optional: override output filename
    DEBUG_ARGS "-t"  # Optional: debugging arguments
)
```

#### `ida_add_loader(name ...)`
Creates an IDA file loader.

```cmake
ida_add_loader(myloader
    SOURCES loader.cpp
    DEBUG_ARGS "-c -A -Tmyloader C:/samples/input.bin"  # Optional: force this loader on a sample
)
```

#### `ida_add_procmod(name ...)`
Creates an IDA processor module.

```cmake
ida_add_procmod(myproc
    SOURCES ana.cpp emu.cpp out.cpp
    DEBUG_ARGS "-c -A -pmyproc C:/samples/firmware.bin"  # Optional: force this processor
)
```

#### Debugging options (plugins, loaders, processor modules)

All three accept the same options to launch IDA under the debugger:

| Option | Meaning | Default |
|---|---|---|
| `DEBUG_ARGS` | IDA command line | (none) |
| `DEBUG_PROGRAM` | Program to start, e.g. `${IDABIN}/idat.exe` for text mode | `${IDABIN}/ida.exe` (`ida` on Linux/macOS) |
| `DEBUG_WORKING_DIR` | Working directory | the project's source directory |

Any of them turns on Visual Studio's debugger settings for the target (`LocalDebuggerCommand`,
`...CommandArguments`, `...WorkingDirectory`, every configuration). A `.vscode/launch.json` and `tasks.json` are
generated once per source directory, for the first such target (an existing `launch.json` is never overwritten).
`ida_add_idalib(TYPE EXECUTABLE)` takes `DEBUG_ARGS` and `DEBUG_WORKING_DIR` and debugs the executable itself.

#### `ida_add_idalib(name ...)`
Creates a target using IDA as a library. Can build executables, shared libraries, or static libraries. For vanilla CMake approach, see [`templates/idalib-vanilla/`](templates/idalib-vanilla/).

```cmake
# Executable (default)
ida_add_idalib(myapp
    SOURCES main.cpp
    TYPE EXECUTABLE  # Optional, default
)

# Shared library
ida_add_idalib(mylib
    SOURCES lib.cpp
    TYPE SHARED
)

# Static library
ida_add_idalib(mystatic
    SOURCES static.cpp
    TYPE STATIC
)
```

## Qt Plugin Support

A Qt plugin must be compiled against the same Qt version as IDA, built with `QT_NAMESPACE=QT`.
ida-cmake picks the version from the SDK:

| IDA SDK | IDA's Qt |
|---|---|
| 9.2 – 9.4 | 6.8.2 |
| 9.5 | 6.12.0 |

Override with `-DIDA_QT_VERSION=<x.y.z>` if needed.

**Windows: no Qt build needed when the SDK ships Qt import libraries.** The IDA SDKs 9.2, 9.3 and 9.5
(and 9.0) ship import libraries for IDA's own (namespaced) Qt DLLs in `lib/<arch>_win_qt`; the GitHub
`ida-sdk` 9.4 release does not. Point CMake at a **stock** Qt of the same version (from the Qt online
installer, e.g. `C:\Qt\6.12.0\msvc2022_64` for 9.5, `C:\Qt\6.8.2\msvc2022_64` for 9.2/9.3) for headers and `moc`:

```bash
cmake -B build -DCMAKE_PREFIX_PATH=C:/Qt/6.12.0/msvc2022_64
cmake --build build --config Release
```

`ida_add_plugin(... TYPE QT ...)` then compiles the plugin with `QT_NAMESPACE=QT` and links
`Qt6::<component>` against the SDK's import libraries, so the plugin binds to IDA's Qt DLLs. A Qt that is
already namespaced is used as is. Transitive Qt modules are redirected too. A module the SDK has no import
library for (e.g. `Qt6OpenGL.lib` before 9.5) draws a warning and fails to link if the plugin uses it. A stock
Qt cannot be used without this route: its global `qstrlen`/`qstrdup` clash with IDA's `pro.h`. Turn this off with `-DIDA_QT_USE_SDK_IMPORT_LIBS=OFF`; for your own targets call
`ida_qt_use_sdk_import_libs(<target> Core Gui Widgets ...)`.

**Otherwise (older SDKs, Linux, macOS): build a namespaced Qt from source.** Opt in, then build once:

```bash
cmake -B build -DIDA_CMAKE_ENABLE_QT_BUILD=ON
cmake --build build --target build_qt  # One-time: ~1-2 hours, ~2GB
cmake -B build                          # Reconfigure to detect Qt
cmake --build build --config Release    # Build with Qt support
```

Qt installs to `build/qt-install/` and is auto-detected for future builds. Qt plugins are skipped if Qt is unavailable.

**Using Qt in your plugin:**
```cmake
ida_add_plugin(my_qt_plugin
    TYPE QT
    QT_COMPONENTS Core Gui Widgets
    SOURCES main.cpp
)
```

`TYPE QT` finds the components, enables AUTOMOC/AUTOUIC/AUTORCC and applies the SDK import libraries above.

**External Qt:** Set `CMAKE_PREFIX_PATH` or `Qt6_DIR` to a Qt installation of IDA's version built with
`QT_NAMESPACE=QT`. A standard (non-namespaced) Qt works only through the SDK import libraries above
(Windows, SDKs that ship them).

> **Note:** The `build_qt` target requires Ninja. If unavailable, edit `cmake/QtSupport.cmake` and change `CMAKE_GENERATOR Ninja` to `CMAKE_GENERATOR "NMake Makefiles"`.

## IDA 9.x Plugin Metadata

IDA Pro 9.0+ supports organizing plugins in subfolders with `ida-plugin.json` metadata files. This feature is **optional** and **opt-in**.

### Using Metadata (Optional)

To deploy a plugin with metadata:

**1. Create an `ida-plugin.json` file** in your project:

```json
{
  "IDAMetadataDescriptorVersion": 1,
  "plugin": {
    "name": "My Plugin",
    "entryPoint": "myplugin",
    "categories": ["collaboration-and-productivity"],
    "logoPath": "logo.png",
    "idaVersions": ">=9.0",
    "description": "Brief description of your plugin's functionality",
    "version": "1.0.0"
  }
}
```

**Required fields:** `IDAMetadataDescriptorVersion`, `name`, `entryPoint`, `categories`, `description`, `version`  
**Optional fields:** `logoPath`, `idaVersions`

**Available categories:**
- `disassembly-and-processor-modules`
- `file-parsers-and-loaders`
- `decompilation`
- `debugging-and-tracing`
- `deobfuscation`
- `collaboration-and-productivity`
- `integration-with-third-parties-interoperability`
- `api-scripting-and-automation`
- `ui-ux-and-visualization`
- `malware-analysis`
- `vulnerability-research-and-exploit-development`
- `other`

**2. Specify the metadata file** in your CMakeLists.txt:

```cmake
ida_add_plugin(myplugin
    SOURCES main.cpp
    METADATA_JSON ida-plugin.json
)
```

**3. Build normally.** Your plugin will deploy to `$IDABIN/plugins/myplugin/` with metadata.

> **Note:** If the specified JSON file doesn't exist, ida-cmake will automatically generate a template for you to customize.

### Deployment Structure

**Without metadata (traditional - default):**
```
$IDABIN/plugins/myplugin.dll
```

**With metadata (IDA 9.x - opt-in):**
```
$IDABIN/plugins/myplugin/
├── myplugin.dll
└── ida-plugin.json
```

### Multi-Plugin Projects with Metadata

Each plugin gets its own subfolder to avoid conflicts:

```cmake
ida_add_plugin(plugin1
    SOURCES plugin1.cpp
    METADATA_JSON plugin1-metadata.json
)

ida_add_plugin(plugin2
    SOURCES plugin2.cpp
    METADATA_JSON plugin2-metadata.json
)
```

Deploys to:
```
$IDABIN/plugins/
├── plugin1/
│   ├── plugin1.dll
│   └── ida-plugin.json
└── plugin2/
    ├── plugin2.dll
    └── ida-plugin.json
```

See [Hex-Rays documentation](https://docs.hex-rays.com/user-guide/plugins/plugin-submission-guide) for the complete metadata format specification.


## Interface Targets (For Standard CMake Users)

If you prefer standard CMake commands, ida-cmake provides interface targets:

- **`idasdk::plugin`** - For IDA plugins
- **`idasdk::loader`** - For file loaders
- **`idasdk::procmod`** - For processor modules
- **`idasdk::idalib`** - For standalone idalib applications

These targets automatically handle all SDK configuration (includes, defines, libraries, platform settings) through CMake's transitive properties. See [`templates/plugin-vanilla/`](templates/plugin-vanilla/) for a complete working example.

## Configuration Options

ida-cmake provides several CMake options to customize the build:

### `IDACMAKE_ENABLE_DEBUGGER`

Enable debugger module support targets (disabled by default).

```bash
cmake -B build -DIDACMAKE_ENABLE_DEBUGGER=ON
```

When enabled, provides these additional targets for building custom debugger plugins:
- **`idasdk::dbg`** - Base debugger module support
- **`idasdk::dbg::pc`** - PC architecture debugger support
- **`idasdk::dbg::arm`** - ARM architecture debugger support

Most users don't need these targets unless developing custom debugger plugins.

## Project Templates

Ready-to-use templates are available in `$IDASDK/ida-cmake/templates/`:

- `plugin/` - Basic plugin template (convenience functions)
- `plugin-pch/` - Plugin with precompiled header support (faster builds)
- `plugin-vanilla/` - Plugin using standard CMake commands
- `plugin-no-bootstrap/` - Plugin using CMAKE_PREFIX_PATH approach (no bootstrap include)
- `loader/` - File loader template
- `procmod/` - Processor module template
- `idalib/` - IDA as library template (convenience functions)
- `idalib-vanilla/` - IDALib using standard CMake commands

Copy a template to start your project:

```bash
cp -r $IDASDK/ida-cmake/templates/plugin/* my-plugin/
cd my-plugin
cmake -B build
cmake --build build
```

## Platform-Specific Notes

### macOS Universal Binaries

macOS universal binaries (combining arm64 and x86_64) are **fully supported**: IDA 9.5+ SDKs ship multi-arch link stubs (`.tbd`) that are linked directly; older SDKs ship per-arch `.dylib` files that are merged with `lipo`.

**How it works:** When you set `CMAKE_OSX_ARCHITECTURES` to multiple architectures, ida-cmake automatically:
1. Detects the IDA SDK link libraries for each architecture
2. With `.tbd` stubs (SDK 9.5+), links the stub as is; with `.dylib` files, merges them into universal libraries using `lipo` at configure time
3. Links your addon against the resulting universal libraries

**Usage:**

```bash
# Build universal binary (single command!)
cmake -B build -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64"
cmake --build build --config Release

# Verify the output is universal
lipo -info build/myplugin.dylib
# Should show: Architectures in the fat file: myplugin.dylib are: x86_64 arm64
```

**Single-architecture builds:** Either omit `CMAKE_OSX_ARCHITECTURES` (auto-detects host) or specify one architecture:
```bash
cmake -B build -DCMAKE_OSX_ARCHITECTURES=arm64  # or x86_64
```

**Technical details:** SDKs up to 9.4 provide architecture-specific libraries (e.g. `lib/arm64_mac_64/libida.dylib` and `lib/x64_mac_64/libida.dylib`; `*_mac_clang_64` in older SDKs). ida-cmake uses `lipo` to merge these into universal libraries stored in `build/ida-universal-libs/`, which are then linked to your addon. SDK 9.5 replaces them with text-based stubs (`libida.tbd`, `libidalib.tbd`) that already declare both architectures, so no merge is needed. On every macOS build, ida-cmake links `lib<name>.tbd` when present and falls back to `lib<name>.dylib`.

### Windows on ARM (ARM64)

Windows ARM64 addons are supported and require **IDA SDK 9.4 or later** (earlier SDKs
do not ship Windows ARM64 import libraries, `lib/arm64_win_64/`).

**Cross-compiling on an x64 host** (Visual Studio's ARM64 toolchain, installable via the
VS Installer):

```bash
cmake -B build-arm64 -A ARM64 -DIDASDK=/path/to/idasdk94
cmake --build build-arm64 --config Release
```

ida-cmake detects the ARM64 target from `-A ARM64` (or a native ARM64 host) and links
against the SDK's `arm64_win_64` libraries automatically.

**Deployment when cross-compiling:** to avoid installing an ARM64 binary into an x64 IDA
(where it could not load), cross-built addons are **not** auto-deployed — they are written
to `<build>/ida-addons/<arch>/` instead. Force deployment (e.g. when `IDABIN` points at a
matching ARM64 IDA) with `-DIDA_FORCE_DEPLOY=ON`. Native builds deploy as usual.

### Windows Addons from Linux or macOS (x64 and ARM64)

Windows addons (x64, and ARM64 with SDK 9.4+) can be built on a Linux or macOS host with
clang-cl and lld-link, against an MSVC CRT and Windows SDK downloaded by
[xwin](https://github.com/Jake-Shadle/xwin). The output is a regular MSVC-ABI binary with
the static CRT, the same as a Visual Studio build.

**Prerequisites:**

- **Clang 19 or newer** with lld and the LLVM tools (`clang-cl`, `lld-link`, `llvm-lib`,
  `llvm-rc`, `llvm-mt`). On Debian/Ubuntu: `apt install clang-20 lld-20 llvm-20`; on macOS:
  `brew install llvm lld`. Versioned names such as `clang-cl-20` are found automatically;
  the newest one wins, and the other tools are taken from the same LLVM version.
  The current MSVC STL refuses older Clang ("STL1000: expected Clang 19.0.0 or newer").
- **Ninja** (`apt install ninja-build` / `brew install ninja`).
- **An xwin splat** with the architectures you target:

  ```bash
  cargo install xwin   # or a release binary from the xwin GitHub page
  xwin --accept-license --arch x86_64,aarch64 splat --output ~/xwin
  ```

  Add `--include-debug-libs` if you build Debug. xwin downloads the CRT and SDK from
  Microsoft under Microsoft's license terms; ida-cmake ships none of it.

**Usage:** pick the toolchain file for the target architecture. `XWIN_DIR` defaults to
`~/xwin` and can be set as an environment variable or `-DXWIN_DIR=...`.

```bash
# x64
cmake -G Ninja -B build-win-x64 -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TOOLCHAIN_FILE=$IDASDK/ida-cmake/toolchains/x64-windows-clangcl.toolchain.cmake
cmake --build build-win-x64

# ARM64
cmake -G Ninja -B build-win-arm64 -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TOOLCHAIN_FILE=$IDASDK/ida-cmake/toolchains/arm64-windows-clangcl.toolchain.cmake
cmake --build build-win-arm64
```

Like any cross build, the addons are **not** deployed into the host IDA. They are written
to `<build>/ida-addons/<arch>/` (e.g. `build-win-x64/ida-addons/x64/myplugin.dll`), and
`-DIDA_FORCE_DEPLOY=ON` overrides that. Release builds use ThinLTO, clang-cl's equivalent
of `/GL`. To build all templates this way, run
`IDA_CI_TOOLCHAIN=<toolchain file> cmake -P cmake/ci.cmake`.

## Examples

### Multiple Plugins in One Project

```cmake
cmake_minimum_required(VERSION 3.27)
project(MyPlugins)

include($ENV{IDASDK}/ida-cmake/bootstrap.cmake)
find_package(idasdk REQUIRED)

ida_add_plugin(plugin1 SOURCES plugin1.cpp)
ida_add_plugin(plugin2 SOURCES plugin2.cpp)
```

For the standard CMake approach, see [`templates/plugin-vanilla/`](templates/plugin-vanilla/).

### Using External Libraries

```cmake
find_package(idasdk REQUIRED)
find_package(Boost REQUIRED COMPONENTS filesystem)

ida_add_plugin(advanced_plugin
    SOURCES main.cpp
    LIBRARIES
        Boost::filesystem
        ${Z3_LIBRARIES}
    INCLUDES
        ${Boost_INCLUDE_DIRS}
        ${Z3_INCLUDE_DIRS}
)
```
