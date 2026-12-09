# QDOS GCC toolchain

Build and install a cross-development toolchain for Sinclair QL programs
targeting QDOS. The build defaults to GCC 2.95.3 and also supports GCC 16.2.0
on Linux. It includes the QDOS C library and headers, c68-libcurse,
QDOS GCC extra tools, QMAC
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

The script fetches upstream sources on every run. It uses the `mcp-bridge`
branch for sQLux, the `qdos-gcc-16.2.0` branch for GCC 16, and the default
branch for the other components.
On a rebuild, it force-checks out the fetched commit in each existing component
clone, discarding local tracked edits. It recreates `build-native` before each
build and also recreates `build-mingw` when building with `--mingw`.

The build installs `libcurses.a` under `share/qdos/lib` and `curses.h` and
`term.h` under `share/qdos/include` for both Linux and Windows toolchains.

## Select the GCC version

Use `--gcc-version 16.2.0` to install GCC 16.2.0 as `qdos-gcc` on Linux.
Omit the option or pass `--gcc-version 2.95.3` for GCC 2.95.3.
Use separate installation prefixes if you want both compilers available.

```sh
JOBS=12 ./build-toolchain.sh --gcc-version 16.2.0 "$HOME/qdos-gcc16"
export PATH="$HOME/qdos-gcc16/bin:$PATH"
qdos-gcc --version
```

GCC 16 requires a host C++ compiler, the GMP, MPFR, and MPC development
libraries, Flex, and Bison. The socket library build also needs curl, unzip,
patch, and access to the [QL Socket download](https://sinclairql.net/djw/internet/index.html).
The script builds a freestanding GCC 16 `libgcc.a` in QDOS SROFF format, then
builds the QDOS C library, curses, and C68 socket library with GCC 16. It
installs `libsocket.a` under `share/qdos/lib` and the matching headers under
`share/qdos/include`.
GCC 16 supports 68000 C with software floating point. The target patch
disables LTO, exceptions, PIC, and separate function and data sections.

For older C projects such as Wander and QDOS IRC, use
`CC='qdos-gcc -std=gnu89'` when invoking Make. QDOS IRC also needs the SDK's
`libcurses.a` and `libsocket.a`. Check the QDOS linker diagnostics as well as
Make's exit status, since `qld` can return success after reporting link errors.

## Cross-compile for Windows with MinGW-w64

The MinGW build supports GCC 2.95.3. On Linux, install the
`x86_64-w64-mingw32` C and C++ compilers and binutils,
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
