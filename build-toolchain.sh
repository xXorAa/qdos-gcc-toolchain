#! /bin/sh
set -e

mingw_host=x86_64-w64-mingw32
mingw=false
gcc_version=16.2.0

usage() {
  printf 'Usage: %s [--mingw] [--gcc-version 2.95.3|16.2.0] [PREFIX]\n' "$0"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --mingw) mingw=true ;;
  --gcc-version)
    if [ "$#" -lt 2 ]; then
      usage >&2
      exit 2
    fi
    shift
    gcc_version=$1
    ;;
  --gcc-version=*) gcc_version=${1#*=} ;;
  --help)
    usage
    exit 0
    ;;
  --)
    shift
    break
    ;;
  -*)
    usage >&2
    exit 2
    ;;
  *) break ;;
  esac
  shift
done

case "$gcc_version" in
2.95.3 | 16.2.0) ;;
*)
  printf 'Unsupported GCC version: %s\n' "$gcc_version" >&2
  usage >&2
  exit 2
  ;;
esac

if [ "$#" -gt 1 ]; then
  usage >&2
  exit 2
fi

if "$mingw" && [ "$gcc_version" = 16.2.0 ]; then
  printf 'GCC 16.2.0 is available for native Linux builds only.\n' >&2
  exit 2
fi

work_dir=$(pwd -P)
if "$mingw"; then
  qdos_prefix=${1:-"$work_dir/qdos-windows"}
else
  qdos_prefix=${1:-/usr/local/qdos}
fi
case "$qdos_prefix" in
/*) ;;
*)
  printf 'Installation prefix must be an absolute path.\n' >&2
  exit 2
  ;;
esac

install_command() {
  install_dir=$1
  shift
  while [ ! -e "$install_dir" ]; do
    install_dir=$(dirname -- "$install_dir")
  done

  if [ -w "$install_dir" ] && [ -x "$install_dir" ]; then
    "$@"
  else
    sudo "$@"
  fi
}

fetch_source() {
  url=$1
  destination=$2
  branch=${3:-}

  if [ -e "$destination/.git" ]; then
    ref=${branch:+refs/heads/$branch}
    git -C "$destination" fetch --depth=1 "$url" "${ref:-HEAD}"
    git -C "$destination" checkout --detach --force FETCH_HEAD
  elif [ -n "$branch" ]; then
    git clone --depth=1 --branch "$branch" "$url" "$destination"
  else
    git clone --depth=1 "$url" "$destination"
  fi
}

if [ "$gcc_version" = 2.95.3 ]; then
  fetch_source https://github.com/xXorAa/qdos-gcc-2.95.3 qdos-gcc-2.95.3
  # Use the checked-in parser sources.
  touch qdos-gcc-2.95.3/gcc/c-parse.y
  touch qdos-gcc-2.95.3/gcc/c-parse.c qdos-gcc-2.95.3/gcc/c-parse.h qdos-gcc-2.95.3/gcc/cexp.c
else
  fetch_source https://github.com/xXorAa/qdos-gcc-16.2.0 qdos-gcc-16.2.0 qdos-gcc-16.2.0
  if [ "$(cat qdos-gcc-16.2.0/gcc/BASE-VER)" != "$gcc_version" ]; then
    printf 'Expected GCC %s in %s/qdos-gcc-16.2.0\n' "$gcc_version" "$work_dir" >&2
    exit 2
  fi
fi

fetch_source https://github.com/xXorAa/qdos-gcc-extra-tools qdos-gcc-extra-tools
qdos_gcc_extra_tools_source=$work_dir/qdos-gcc-extra-tools
fetch_source https://github.com/xXorAa/qdos-libc qdos-libc
qdos_libc_source=$work_dir/qdos-libc
fetch_source https://github.com/xXorAa/qdos-libcurse qdos-libcurse
c68_libcurse_source=$work_dir/qdos-libcurse
if [ "$gcc_version" = 16.2.0 ]; then
  fetch_source https://github.com/xXorAa/qdos-socket qdos-socket
  qdos_socket_source=$work_dir/qdos-socket
fi
fetch_source https://github.com/xXorAa/qmac-portable qmac-portable
if [ "$gcc_version" = 16.2.0 ]; then
  fetch_source https://github.com/xXorAa/qdos-binutils-gdb qdos-binutils-gdb qdos-gcc-16.2.0
  binutils_source=$work_dir/qdos-binutils-gdb
fi
fetch_source https://github.com/SinclairQL/qltools qltools
fetch_source https://github.com/xXorAa/qlzip qlzip
fetch_source https://github.com/xXorAa/qxltool qxltool
# The MCP bridge is on this upstream branch.
fetch_source https://github.com/SinclairQL/sQLux sQLux
fetch_source https://github.com/xxoraa/xtc68 xtc68 qdos-gcc
xtc68_source=$work_dir/xtc68
fetch_source https://github.com/xXorAa/make-q68-image make-q68-image
make_q68_image_source=$work_dir/make-q68-image
git -C sQLux submodule update --init --recursive --depth=1

build_native() {
  native_prefix=$1
  native_build=$2

  (
    cd "$qdos_libc_source"
    make -f Makefile.gcc distclean
    install_command "$native_prefix" env PREFIX="$native_prefix" make -f Makefile.gcc install-includes
    if [ ! -e "$native_prefix/include" ] && [ ! -L "$native_prefix/include" ]; then
      install_command "$native_prefix" ln -s share/qdos/include "$native_prefix/include"
    fi
  )

  meson setup "$native_build/xtc68" "$xtc68_source" --strip --prefix="$native_prefix"
  ninja -C "$native_build/xtc68" as68 slb
  install_command "$native_prefix" install -d "$native_prefix/bin"
  install_command "$native_prefix" install -s -m 755 \
    "$native_build/xtc68/as68" "$native_prefix/bin/as68"
  install_command "$native_prefix" install -s -m 755 "$native_build/xtc68/slb" "$native_prefix/bin/slb"

  make -C qmac-portable clean
  make -C qmac-portable
  install_command "$native_prefix" make -C qmac-portable PREFIX="$native_prefix" install
  install_command "$native_prefix" strip "$native_prefix/bin/qmac" "$native_prefix/bin/qlink"

  mkdir -p "$native_build/extra-tools" "$native_build/gcc"
  (
    cd "$native_build/extra-tools"
    "$qdos_gcc_extra_tools_source/configure" --prefix="$native_prefix"
    if [ "$gcc_version" = 16.2.0 ]; then
      make qdos-as
      install_command "$native_prefix" install -m 755 qdos-as "$native_prefix/bin/qdos-as"
    else
      make
      install_command "$native_prefix" make install
      install_command "$native_prefix" strip "$native_prefix/bin/qdos-as" "$native_prefix/bin/qdos-ar"
    fi
  )
  if [ "$gcc_version" = 2.95.3 ]; then
    install_command "$native_prefix" ln -sf qdos-ar "$native_prefix/bin/m68k-unknown-qdos-ar"
  fi
  runtime_cc=qdos-gcc
  runtime_arflags='--target=elf32-m68k rcs'
  if [ "$gcc_version" = 16.2.0 ]; then
    build_binutils "$native_prefix" "$work_dir/$native_build/binutils"
    build_gcc16 "$native_prefix" "$work_dir/$native_build/gcc"
    runtime_cc='qdos-gcc -std=gnu99 -fno-builtin -fcommon'
  else
    runtime_arflags=-rc
    (
      cd "$native_build/gcc"
      CC="gcc -std=gnu89" ../../qdos-gcc-2.95.3/configure --prefix="$native_prefix" --target=qdos
      # GCC 2.95's fixincludes fallback uses CP when autogen is unavailable.
      make CP=cp
      install_command "$native_prefix" make 'INSTALL_PROGRAM=install -s' install
    )
  fi
  (
    cd "$qdos_libc_source"
    export PATH="$native_prefix/bin:$PATH"
    qdos-as -V -DQDOS -DAS68 -DHW_FPU -DGCC_MATH init/crt.x -o init/crt.o
    qdos-as -V -DQDOS -DAS68 -DHW_FPU -DGCC_MATH init/crespr.x -o init/crespr.o
    make -f Makefile.gcc PREFIX="$native_prefix" CC="$runtime_cc" ARFLAGS="$runtime_arflags"
    install_command "$native_prefix" env PREFIX="$native_prefix" make -f Makefile.gcc install
  )
  # Make the SDK visible through GCC's default target-triplet search paths.
  install_command "$native_prefix" install -d "$native_prefix/$target"
  if [ ! -e "$native_prefix/$target/include" ]; then
    install_command "$native_prefix" ln -s ../share/qdos/include "$native_prefix/$target/include"
  fi
  install_command "$native_prefix" install -d "$native_prefix/$target/lib"
  for sdk_file in "$native_prefix/share/qdos/lib/"*; do
    [ -f "$sdk_file" ] || continue
    sdk_name=${sdk_file##*/}
    install_command "$native_prefix" ln -sfn "../../share/qdos/lib/$sdk_name" \
      "$native_prefix/$target/lib/$sdk_name"
  done
  (
    cd "$c68_libcurse_source"
    export PATH="$native_prefix/bin:$PATH"
    make -f Makefile.gcc clean
    make -f Makefile.gcc CC="$runtime_cc" CPP=qdos-cpp PREFIX="$native_prefix" ARFLAGS="$runtime_arflags"
    install_command "$native_prefix" make -f Makefile.gcc PREFIX="$native_prefix" install
  )

  if [ "$gcc_version" = 16.2.0 ]; then
    build_socket "$native_prefix" "$qdos_socket_source" "$runtime_cc"
  fi
}

build_socket() (
  prefix=$1
  socket_source=$2
  socket_cc=$3
  export PATH="$prefix/bin:$PATH"

  make -C "$socket_source" -f Makefile.gcc clean
  make -C "$socket_source" -f Makefile.gcc CC="$socket_cc" \
    AS68="$prefix/bin/as68" AR="$prefix/bin/m68k-unknown-qdos-ar" \
    PREFIX="$prefix" all
  "$prefix/bin/m68k-unknown-qdos-ranlib" "$socket_source/build-unix/libsocket.a"
  install_command "$prefix" make -C "$socket_source" -f Makefile.gcc \
    CC="$socket_cc" AS68="$prefix/bin/as68" \
    AR="$prefix/bin/m68k-unknown-qdos-ar" PREFIX="$prefix" install
)

build_binutils() (
  prefix=$1
  build_dir=$2
  target=m68k-unknown-qdos
  jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN)}
  if [ ! -x "$binutils_source/configure" ]; then
    printf 'QDOS SROFF Binutils source not found: %s\n' "$binutils_source" >&2
    exit 2
  fi
  mkdir -p "$build_dir"
  cd "$build_dir"
  "$binutils_source/configure" --target="$target" --prefix="$prefix" \
    --program-prefix="$target-" --disable-gdb --disable-sim --disable-gold \
    --disable-nls
  make -j "$jobs" all-binutils all-ld
  install_command "$prefix" make install-binutils install-ld
)

build_gcc16() (
  prefix=$1
  build_dir=$2
  target=m68k-unknown-qdos
  jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN)}

  mkdir -p "$build_dir"
  cd "$build_dir"
  "$work_dir/qdos-gcc-16.2.0/configure" --target="$target" --prefix="$prefix" \
    --with-as="$prefix/bin/qdos-as" --with-ld="$prefix/bin/$target-ld" \
    --with-native-system-header-dir=/include --without-headers \
    --disable-bootstrap --disable-nls --disable-multilib --disable-shared \
    --disable-threads --enable-languages=c --without-isl
  make -j "$jobs" all-gcc
  install_command "$prefix" make install-strip-gcc

  # Assembly sources need the SDK's limits.h and C preprocessing.
  cat >qdos-cpp <<'DRIVER'
#!/bin/sh
set -eu
bin=$(cd "$(dirname "$0")" && pwd -P)
exec "$bin/m68k-unknown-qdos-gcc" -E -x c \
  -isystem "$bin/../share/qdos/include" -isystem "$bin/../share/qdos/include/sys" "$@"
DRIVER
  install_command "$prefix" install -m 755 qdos-cpp "$prefix/bin/"
  export PATH="$prefix/bin:$PATH"

  # Build a freestanding SROFF archive before the QDOS C library is available.
  make configure-target-libgcc CFLAGS_FOR_TARGET='-O2 -g0' \
    AR_FOR_TARGET="$prefix/bin/$target-ar" \
    RANLIB_FOR_TARGET="$prefix/bin/$target-ranlib"
  runtime_dir="$target/libgcc"
  make -C "$runtime_dir" -j "$jobs" libgcc.a \
    AR_CREATE_FOR_TARGET="$prefix/bin/$target-ar --target=elf32-m68k rc"
  compiler="$prefix/bin/$target-gcc"
  compiler_lib_dir=$(dirname "$("$compiler" -print-file-name=include)")
  install_command "$prefix" install -m 644 "$runtime_dir/libgcc.a" "$compiler_lib_dir/libgcc.a"

  # Search the SDK after GCC's standard headers, including its stdarg.h.
  cat >qdos-gcc <<'DRIVER'
#!/bin/sh
set -eu
bin=$(cd "$(dirname "$0")" && pwd -P)
sdk="$bin/../share/qdos"
exec "$bin/m68k-unknown-qdos-gcc" -fno-use-linker-plugin \
  -idirafter "$sdk/include" -idirafter "$sdk/include/sys" -L"$sdk/lib" "$@"
DRIVER
  install_command "$prefix" install -m 755 qdos-gcc "$prefix/bin/"
)

rm -rf -- build-native
mkdir build-native
if ! "$mingw"; then
  build_native "$qdos_prefix" build-native
  make -B -C qltools unix
  install_command "$qdos_prefix" install -s -m 755 qltools/Unix/qltools "$qdos_prefix/bin/qltools"
  make -B -C qlzip -f qdos/Makefile.qlzip
  install_command "$qdos_prefix" install -s -m 755 qlzip/qlzip "$qdos_prefix/bin/qlzip"
  (cd qxltool/Unix && ../configure && make -B)
  install_command "$qdos_prefix" install -s -m 755 qxltool/Unix/qxltool "$qdos_prefix/bin/qxltool"
  make -B -C "$make_q68_image_source"
  install_command "$qdos_prefix" install -s -m 755 \
    "$make_q68_image_source/make-q68-image" "$qdos_prefix/bin/make-q68-image"
  cmake -S sQLux -B build-native/sqlux -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$qdos_prefix"
  cmake --build build-native/sqlux
  install_command "$qdos_prefix" cmake --install build-native/sqlux --strip
  install_command "$qdos_prefix" install -m 755 sQLux/tools/sqlux-mcp.py "$qdos_prefix/bin/sqlux-mcp.py"
  exit
fi

mingw_strip=$(command -v "$mingw_host-strip")
install_mingw_program() {
  install_command "$qdos_prefix" install -s --strip-program="$mingw_strip" -m 755 "$@"
}

rm -rf -- build-mingw
mkdir build-mingw
bootstrap_prefix="$work_dir/build-native/prefix"
build_native "$bootstrap_prefix" build-native

mkdir -p build-mingw/extra-tools build-mingw/gcc
meson setup build-mingw/xtc68 xtc68 \
  --cross-file "$work_dir/xtc68/cross/x86_64-w64-mingw.txt" \
  --strip --prefix="$qdos_prefix"
ninja -C build-mingw/xtc68 as68
install_mingw_program build-mingw/xtc68/as68.exe "$qdos_prefix/bin/as68.exe"

make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe clean
make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe
install_command "$qdos_prefix" make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe \
  PREFIX="$qdos_prefix" install
install_command "$qdos_prefix" "$mingw_strip" "$qdos_prefix/bin/qmac.exe" "$qdos_prefix/bin/qlink.exe"

make -B -C qltools CC="$mingw_host-gcc" win7
install_mingw_program qltools/Win7/qltools.exe "$qdos_prefix/bin/qltools.exe"

# The MinGW recipe lacks a working password prompt. zip.c still references IZ_PWLEN.
make -B -C qlzip -f qdos/Makefile.qlzip-mingw \
  CC="$mingw_host-gcc -DNO_CRYPT -DIZ_PWLEN=80" E=.exe zip.exe
install_mingw_program qlzip/qlzip.exe "$qdos_prefix/bin/qlzip.exe"

(
  cd qxltool/NT
  CC="$mingw_host-gcc" ../configure --host="$mingw_host" --without-readline
  make -B
)
install_mingw_program qxltool/NT/qxltool.exe "$qdos_prefix/bin/qxltool.exe"

make -B -C "$make_q68_image_source" CC="$mingw_host-gcc" EXEEXT=.exe
install_mingw_program "$make_q68_image_source/make-q68-image.exe" \
  "$qdos_prefix/bin/make-q68-image.exe"

cmake -S sQLux -B build-mingw/sqlux -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$work_dir/sQLux/Toolchain-mingw-w64-x86_64.cmake" \
  -DCMAKE_STRIP="$mingw_strip" \
  -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$qdos_prefix"
cmake --build build-mingw/sqlux
install_command "$qdos_prefix" cmake --install build-mingw/sqlux --strip

build_triplet=$(sh qdos-gcc-2.95.3/config.guess)
(
  cd build-mingw/extra-tools
  CXX="$mingw_host-g++" ../../qdos-gcc-extra-tools/configure --build="$build_triplet" --host="$mingw_host" \
    --prefix="$qdos_prefix"
  make
  install_command "$qdos_prefix" make install
  install_command "$qdos_prefix" "$mingw_strip" "$qdos_prefix/bin/qdos-as.exe" "$qdos_prefix/bin/qdos-ar.exe"
)
(
  cd build-mingw/gcc
  # GCC's generators run on the build machine. Build only the Windows
  # compiler passes here and reuse the native stage's QDOS target libraries.
  mingw_cc="$mingw_host-gcc -std=gnu89"
  CC="$mingw_cc" CC_FOR_BUILD="gcc -std=gnu89" AR="$mingw_host-ar" \
    RANLIB="$mingw_host-ranlib" ac_exeext=.exe \
    ../../qdos-gcc-2.95.3/configure --build="$build_triplet" --host="$mingw_host" \
    --target=qdos --prefix=/qdos-gcc --disable-nls --enable-languages=c
  make all-libiberty
  make -C gcc CC="$mingw_cc" HOST_CC="gcc -std=gnu89" HOST_INTLLIBS= \
    gcc-cross cc1.exe cpp.exe cpp0.exe
)

gcc_lib=$("$bootstrap_prefix/bin/qdos-gcc" -print-libgcc-file-name)
gcc_lib_dir=$(dirname "$gcc_lib")
gcc_lib_relative=${gcc_lib_dir#"$bootstrap_prefix/"}

install_command "$qdos_prefix" install -d "$qdos_prefix/bin" "$qdos_prefix/$gcc_lib_relative"
install_mingw_program \
  build-mingw/gcc/gcc/gcc-cross.exe "$qdos_prefix/bin/qdos-gcc.exe"
install_mingw_program \
  build-mingw/gcc/gcc/cpp.exe "$qdos_prefix/bin/qdos-cpp.exe"
install_mingw_program \
  build-mingw/gcc/gcc/cc1.exe build-mingw/gcc/gcc/cpp0.exe \
  "$qdos_prefix/$gcc_lib_relative/"
install_command "$qdos_prefix" cp -R "$bootstrap_prefix/share/qdos" "$qdos_prefix/share/"
install_command "$qdos_prefix" cp -R "$gcc_lib_dir/include" "$qdos_prefix/$gcc_lib_relative/"
# The m68000 variant supplies the target's software arithmetic routines.
install_command "$qdos_prefix" install -m 644 "$gcc_lib" "$qdos_prefix/$gcc_lib_relative/"
install_command "$qdos_prefix" cp -R "$gcc_lib_dir/m68000" "$qdos_prefix/$gcc_lib_relative/"
