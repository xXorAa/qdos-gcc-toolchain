# QDOS GCC toolchain

Build and install a cross-development toolchain for Sinclair QL programs
targeting QDOS. The build combines GCC 2.95.3 configured for the `qdos` target,
the QDOS C library and headers, c68-libcurse, QDOS GCC extra tools, QMAC
Portable, XTC68, `qltools` for QL floppy disks, `qlzip` for ZIP archives with
QDOS metadata, `qxltool` for QXL/WIN disk images, and the sQLux emulator.
The Linux installation also includes [make-q68-image](https://github.com/xXorAa/make-q68-image)
for creating Q68 and QL-SD SD card images.

## Requirements

- A Unix-like build host with a POSIX shell, Git, a host GCC, and Make
- Meson, Ninja, CMake, and gperf
- SDL2 development files for sQLux and Python 3 to run its MCP launcher
- The bzip2 development library for the Linux `qlzip` build
- The zlib development library for the Linux `qxltool` build
- Network access to GitHub and Codeberg to fetch the component sources
- Permission to use `sudo` if the installation directory requires elevated access

## Build and install

Run the build script from the root of a fresh checkout. It downloads component
sources and creates build directories in the current directory.

```sh
./build-toolchain.sh
```

The default installation prefix is `/usr/local/qdos`. To choose another
location, pass an absolute path as the first argument. The script installs
without `sudo` when you can write to and access the prefix, or its nearest
existing parent if the prefix has yet to be created.

```sh
./build-toolchain.sh /opt/qdos
```

The script fetches each component on every run. It uses the `mcp-bridge`
branch for sQLux and the default branch for the other components.
On a rebuild, it force-checks out the fetched commit in each existing component
clone, discarding local tracked edits. It recreates `build-native` before each
build and also recreates `build-mingw` when building with `--mingw`.

The build installs `libcurses.a` under `share/qdos/lib` and `curses.h` and
`term.h` under `share/qdos/include` for both Linux and Windows toolchains.

## Cross-compile for Windows with MinGW-w64

On Linux, install the `x86_64-w64-mingw32` C and C++ compilers and binutils,
and the static zlib, SDL2, and libiconv development libraries for that target.
From a fresh checkout at a path without spaces, run:

```sh
./build-toolchain.sh --mingw
```

The script builds a Linux toolchain under `build-native` to generate the QDOS
libraries, then installs the 64-bit Windows executables, QDOS libraries, and
headers under `./qdos-windows`. To select a different output directory, pass an
absolute path after `--mingw`. Wine is optional for testing the Windows tools.
The Windows build of `qlzip` has ZIP encryption disabled.
sQLux's MCP bridge is available in the Linux build.

Copy the entire installation directory to Windows and add its `bin` directory
to `PATH`. For example, to compile and link a C program for QDOS:

```powershell
qdos-gcc.exe -m68000 hello.c -o hello
```

This writes the QDOS executable `hello.exe`.

## Build with local component changes

Set `QDOS_SOURCE_ROOT` to the directory containing sibling checkouts named
`gcc-2.95.3`, `qdos-gcc-extra-tools`, `libc-4.24.5`, `libcurse`, `qmac-portable`,
`qltools`, `qlzip`, `qxltool`, `sQLux`, and `xtc68`. Use an sQLux checkout with
the MCP bridge and initialized submodules. Run the script from a fresh
toolchain checkout or an empty build directory. The toolchain build script uses
GNU tar to copy these checkouts, including local edits and untracked files
that Git does not ignore. For a Linux installation, also include a sibling
checkout named `make-q68-image`.

```sh
QDOS_SOURCE_ROOT=/path/to/toolchain-checkouts /path/to/build-toolchain.sh --mingw
```

## Use the toolchain on Linux

Add the installed tools to your shell's `PATH`. Adjust the path if you used a
custom prefix.

```sh
export PATH="/usr/local/qdos/bin:$PATH"
qdos-gcc --version
```

`make-q68-image` uses its bundled FatFs library to create SD card images.
To create an image with a FAT32 partition, run:

```sh
make-q68-image 1G qlsd.img /path/to/image-files
```

Pass a second directory to add a FAT16 partition populated from that directory.

## Run sQLux through MCP

The Linux install provides `bin/sqlux`, `bin/sqlux-mcp`, and
`bin/sqlux-mcp.py`. Configure your MCP client to launch the stdio server with
the directory containing your `sqlux.ini`, ROMs, and device images.

```sh
/usr/local/qdos/bin/sqlux-mcp.py --cwd /path/to/ql-data /usr/local/qdos/bin/sqlux -f sqlux.ini
```
