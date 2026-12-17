# QDOS GCC toolchain

Build and install a cross-development toolchain for Sinclair QL programs
targeting QDOS. The build defaults to GCC 16.2.0 on Linux and retains GCC
2.95.3 as a legacy option. It includes the QDOS C library and headers,
c68-libcurse, AS68, GNU Binutils with SROFF support, `qltools` for QL floppy disks,
`qlzip` for ZIP archives with QDOS metadata, `qxltool` for QXL/WIN disk images,
portable QMAC/QLINK, and the sQLux emulator.
Linux and Windows installations include [make-q68-image](https://github.com/xXorAa/make-q68-image)
for creating Q68 and QL-SD SD card images.

## Requirements

- A Unix-like build host with a POSIX shell, Git, a host GCC, and Make
- Meson, Ninja, CMake, and gperf
- SDL3 development files for sQLux and Python 3 to run its MCP launcher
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
branch for sQLux, the `qdos-gcc-16.2.0` branch for GCC 16, and the `qdos-gcc`
branch for XTC68. It uses the default branch for the other components.
On a rebuild, it force-checks out the fetched commit in each existing component
clone, discarding local tracked edits. It recreates `build-native` before each
build and also recreates `build-mingw` when building with `--mingw`.

The build installs `libcurses.a` under `share/qdos/lib` and `curses.h` and
`term.h` under `share/qdos/include` for both Linux and Windows toolchains.
Linux installations for both GCC 2.95.3 and GCC 16.2.0 also include the
portable `qmac` assembler and `qlink` linker under `bin`.

## Select the GCC version

GCC 16.2.0 is the default and is installed as `qdos-gcc` on Linux. Pass
`--gcc-version 2.95.3` to select the legacy compiler.
Use separate installation prefixes if you want both compilers available.

```sh
JOBS=12 ./build-toolchain.sh "$HOME/qdos-gcc16"
export PATH="$HOME/qdos-gcc16/bin:$PATH"
qdos-gcc --version
```

GCC 16 requires a host C++ compiler, the GMP, MPFR, and MPC development
libraries, Flex, and Bison. It also needs the patched Binutils checkout at
`qdos-binutils-gdb` source, which the script fetches from the
`qdos-gcc-16.2.0` branch. It also fetches the socket library from
[qdos-socket](https://github.com/xXorAa/qdos-socket). The script builds GNU
`ld`, `ar`, and `ranlib` with SROFF BFD support, then
builds a freestanding GCC 16 `libgcc.a`, the QDOS C library, curses, and the
C68 socket library with GCC 16. AS68 assembles handwritten assembly, and the
GCC assembler driver invokes AS68 for compiler-generated assembly. It
installs `libsocket.a` under `share/qdos/lib` and the matching headers under
`share/qdos/include`.
The GCC makefiles for libc, curses, and sockets are named `Makefile.gcc`; the
toolchain script selects them explicitly. Legacy C68 makefiles keep their
separate filenames.
GCC 16 supports 68000 C with software floating point. The target patch
disables LTO, exceptions, PIC, and separate function and data sections.

For older C projects such as Wander and QDOS IRC, use
`CC='qdos-gcc -std=gnu89'` when invoking Make. QDOS IRC also needs the SDK's
`libcurses.a` and `libsocket.a`. GNU `ar` uses the `elf32-m68k` archive target
so SROFF members receive a GNU symbol index. GNU `ld` uses `m68kqdos` to write
QDOS executable jobs. The unused `libc.rll` output has been removed from the
GCC build; ordinary programs link the routines they need from `libc.a`.

## SROFF support in GNU Binutils

Build the Binutils checkout with QDOS SROFF support in a separate build
directory. From the directory that contains `qdos-binutils-gdb` and this
checkout:

```sh
mkdir -p build-binutils-m68k-qdos
(cd build-binutils-m68k-qdos && ../qdos-binutils-gdb/configure \
  --target=m68k-unknown-qdos --program-prefix=m68k-unknown-qdos- \
  --disable-gdb --disable-sim --disable-gold --disable-nls && \
  make all-binutils all-ld)
```

The SROFF BFD backend reads AS68 objects and GNU archives. GNU `ar` creates
indexed archives with `--target=elf32-m68k`; GNU `ld` defaults to the
`m68kqdos` emulation and writes QDOS jobs with an LD v1 load-time relocation
table and an `XTcc` dataspace trailer. GAS is not used by this toolchain.

The backend supports TEXT, DATA, UDATA, absolute longword relocations, and
8-, 16-, and 32-bit PC-relative relocations. It also reads the legacy
section-relative expressions used by the SDK.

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
The Windows tools include `make-q68-image.exe` for creating Q68 and QL-SD SD
card images.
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
