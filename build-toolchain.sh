#! /bin/sh
set -e

mingw_host=x86_64-w64-mingw32
mingw=false
if [ "${1:-}" = --mingw ]; then
  mingw=true
  shift
fi

if [ "$#" -gt 1 ]; then
  printf 'Usage: %s [--mingw] [PREFIX]\n' "$0" >&2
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
  *) printf 'Installation prefix must be an absolute path.\n' >&2; exit 2 ;;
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

  if [ -z "${QDOS_SOURCE_ROOT:-}" ]; then
    ref=${4:+refs/heads/$4}
    if [ -e "$destination/.git" ]; then
      git -C "$destination" fetch "$url" "${ref:-HEAD}"
      git -C "$destination" checkout --detach --force FETCH_HEAD
    elif [ -n "$ref" ]; then
      git clone --depth=1 --branch "$4" "$url" "$destination"
    else
      git clone --depth=1 "$url" "$destination"
    fi
    return
  fi

  source="$QDOS_SOURCE_ROOT/$3"
  mkdir "$destination"
  snapshot="$work_dir/$destination/.source-snapshot"
  git -C "$source" ls-files --cached --others --exclude-standard -z > "$snapshot.files"
  tar -C "$source" --exclude=.git -cf "$snapshot.tar" --null -T "$snapshot.files"
  tar -C "$destination" -xf "$snapshot.tar"
  rm "$snapshot.files" "$snapshot.tar"
}

fetch_source https://github.com/xXorAa/qdos-gcc-2.95.3 qdos-gcc-2.95.3 gcc-2.95.3
fetch_source https://github.com/xXorAa/qdos-gcc-extra-tools qdos-gcc-extra-tools qdos-gcc-extra-tools
fetch_source https://github.com/xXorAa/qdos-libc qdos-libc libc-4.24.5
fetch_source https://github.com/xXorAa/c68-libcurse c68-libcurse libcurse
fetch_source https://github.com/xXorAa/qmac-portable qmac-portable qmac-portable
fetch_source https://github.com/SinclairQL/qltools qltools qltools
fetch_source https://github.com/xXorAa/qlzip qlzip qlzip
fetch_source https://github.com/xXorAa/qxltool qxltool qxltool
# The MCP bridge is on this upstream branch.
fetch_source https://github.com/SinclairQL/sQLux sQLux sQLux mcp-bridge
fetch_source https://codeberg.org/stronnag/xtc68 xtc68 xtc68
if ! "$mingw"; then
  fetch_source https://github.com/xXorAa/make-q68-image make-q68-image make-q68-image
fi

if [ -z "${QDOS_SOURCE_ROOT:-}" ]; then
  git -C sQLux submodule update --init --recursive --depth=1
fi

# Upstream derives the version from Git, or reads version.h in a source snapshot.
if [ -n "${QDOS_SOURCE_ROOT:-}" ] && [ ! -f qxltool/version.h ]; then
  qxltool_version=$(git -C "$QDOS_SOURCE_ROOT/qxltool" rev-parse --short HEAD)
  printf '#define VERSION "%s"\n' "$qxltool_version" > qxltool/version.h
fi

# Use the checked-in parser sources.
touch qdos-gcc-2.95.3/gcc/c-parse.y
touch qdos-gcc-2.95.3/gcc/c-parse.c qdos-gcc-2.95.3/gcc/c-parse.h qdos-gcc-2.95.3/gcc/cexp.c

build_native() {
  native_prefix=$1
  native_build=$2

  (
    cd qdos-libc
    install_command "$native_prefix" env PREFIX="$native_prefix" make install-includes
    if [ ! -e "$native_prefix/include" ] && [ ! -L "$native_prefix/include" ]; then
      install_command "$native_prefix" ln -s share/qdos/include "$native_prefix/include"
    fi
  )

  meson setup "$native_build/xtc68" xtc68 --strip --prefix="$native_prefix"
  ninja -C "$native_build/xtc68"
  install_command "$native_prefix" meson install -C "$native_build/xtc68" --no-rebuild

  make -C qmac-portable clean
  make -C qmac-portable
  install_command "$native_prefix" make -C qmac-portable PREFIX="$native_prefix" install

  mkdir -p "$native_build/extra-tools" "$native_build/gcc"
  (
    cd "$native_build/extra-tools"
    ../../qdos-gcc-extra-tools/configure --prefix="$native_prefix"
    make
    install_command "$native_prefix" make install
  )
  (
    cd "$native_build/gcc"
    CC="gcc -std=gnu89" ../../qdos-gcc-2.95.3/configure --prefix="$native_prefix" --target=qdos
    make
    install_command "$native_prefix" make install
  )
  (
    cd qdos-libc
    export PATH="$native_prefix/bin:$PATH"
    make PREFIX="$native_prefix"
    install_command "$native_prefix" env PREFIX="$native_prefix" make install
  )
  (
    cd c68-libcurse
    export PATH="$native_prefix/bin:$PATH"
    make -f Makefile.unix CC=qdos-gcc CPP=qdos-cpp PREFIX="$native_prefix"
    install_command "$native_prefix" make -f Makefile.unix PREFIX="$native_prefix" install
  )
}

rm -rf -- build-native
mkdir build-native
if ! "$mingw"; then
  build_native "$qdos_prefix" build-native
  make -B -C qltools unix
  install_command "$qdos_prefix" install -m 755 qltools/Unix/qltools "$qdos_prefix/bin/qltools"
  make -B -C qlzip -f qdos/Makefile.qlzip
  install_command "$qdos_prefix" install -m 755 qlzip/qlzip "$qdos_prefix/bin/qlzip"
  (cd qxltool/Unix && ../configure && make -B)
  install_command "$qdos_prefix" install -m 755 qxltool/Unix/qxltool "$qdos_prefix/bin/qxltool"
  make -B -C make-q68-image
  install_command "$qdos_prefix" install -m 755 make-q68-image/make-q68-image "$qdos_prefix/bin/make-q68-image"
  cmake -S sQLux -B build-native/sqlux -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$qdos_prefix"
  cmake --build build-native/sqlux
  install_command "$qdos_prefix" cmake --install build-native/sqlux
  install_command "$qdos_prefix" install -m 755 sQLux/tools/sqlux-mcp.py "$qdos_prefix/bin/sqlux-mcp.py"
  exit
fi

rm -rf -- build-mingw
mkdir build-mingw
bootstrap_prefix="$work_dir/build-native/prefix"
build_native "$bootstrap_prefix" build-native

mkdir -p build-mingw/extra-tools build-mingw/gcc
meson setup build-mingw/xtc68 xtc68 \
  --cross-file "$work_dir/xtc68/cross/x86_64-w64-mingw.txt" \
  --strip --prefix="$qdos_prefix"
ninja -C build-mingw/xtc68
install_command "$qdos_prefix" meson install -C build-mingw/xtc68 --no-rebuild

make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe clean
make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe
install_command "$qdos_prefix" make -C qmac-portable CC="$mingw_host-gcc" EXEEXT=.exe \
  PREFIX="$qdos_prefix" install

make -B -C qltools CC="$mingw_host-gcc" win7
install_command "$qdos_prefix" install -m 755 qltools/Win7/qltools.exe "$qdos_prefix/bin/qltools.exe"

# The MinGW recipe lacks a working password prompt. zip.c still references IZ_PWLEN.
make -B -C qlzip -f qdos/Makefile.qlzip-mingw \
  CC="$mingw_host-gcc -DNO_CRYPT -DIZ_PWLEN=80" E=.exe zip.exe
install_command "$qdos_prefix" install -m 755 qlzip/qlzip.exe "$qdos_prefix/bin/qlzip.exe"

(
  cd qxltool/NT
  CC="$mingw_host-gcc" ../configure --host="$mingw_host" --without-readline
  make -B
)
install_command "$qdos_prefix" install -m 755 qxltool/NT/qxltool.exe "$qdos_prefix/bin/qxltool.exe"

cmake -S sQLux -B build-mingw/sqlux -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$work_dir/sQLux/Toolchain-mingw-w64-x86_64.cmake" \
  -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$qdos_prefix"
cmake --build build-mingw/sqlux
install_command "$qdos_prefix" cmake --install build-mingw/sqlux

build_triplet=$(sh qdos-gcc-2.95.3/config.guess)
(
  cd build-mingw/extra-tools
  CXX="$mingw_host-g++" ../../qdos-gcc-extra-tools/configure --build="$build_triplet" --host="$mingw_host" \
    --prefix="$qdos_prefix"
  make
  install_command "$qdos_prefix" make install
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
install_command "$qdos_prefix" install -m 755 build-mingw/gcc/gcc/gcc-cross.exe "$qdos_prefix/bin/qdos-gcc.exe"
install_command "$qdos_prefix" install -m 755 build-mingw/gcc/gcc/cpp.exe "$qdos_prefix/bin/qdos-cpp.exe"
install_command "$qdos_prefix" install -m 755 build-mingw/gcc/gcc/cc1.exe build-mingw/gcc/gcc/cpp0.exe \
  "$qdos_prefix/$gcc_lib_relative/"
install_command "$qdos_prefix" cp -R "$bootstrap_prefix/share/qdos" "$qdos_prefix/share/"
install_command "$qdos_prefix" cp -R "$gcc_lib_dir/include" "$qdos_prefix/$gcc_lib_relative/"
# The m68000 variant supplies the target's software arithmetic routines.
install_command "$qdos_prefix" install -m 644 "$gcc_lib" "$qdos_prefix/$gcc_lib_relative/"
install_command "$qdos_prefix" cp -R "$gcc_lib_dir/m68000" "$qdos_prefix/$gcc_lib_relative/"
