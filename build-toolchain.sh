#! /bin/sh

qdos_prefix=${1:-/usr/local/qdos}

git clone --depth=1 https://github.com/xXorAa/qdos-gcc-2.95.3
git clone --depth=1 https://github.com/xXorAa/qdos-gcc-extra-tools
git clone --depth=1 https://github.com/xXorAa/qdos-libc
git clone --depth=1 https://codeberg.org/stronnag/xtc68

(
  cd qdos-libc

  sudo PREFIX="$qdos_prefix" make install-includes
  #sudo rm -rf "$qdos_prefix/include"
  sudo ln -sf "$qdos_prefix/share/qdos/include" "$qdos_prefix/include"
)

(
  cd xtc68

  meson setup build --strip --prefix="$qdos_prefix"
  ninja -C build

  sudo ninja -C build install
)

(
  cd qdos-gcc-extra-tools

  ./configure --prefix="$qdos_prefix"

  make
  sudo make install
)

(
  cd qdos-gcc-2.95.3
  touch gcc/c-parse.y
  touch gcc/c-parse.c gcc/c-parse.h gcc/cexp.c
)

(
  mkdir build-gcc

  cd build-gcc
  CC="gcc --std=gnu89" ../qdos-gcc-2.95.3/configure --prefix="$qdos_prefix" --target=qdos
  make

  sudo make install
)

(
  cd qdos-libc

  export PATH="$qdos_prefix/bin:$PATH"

  PREFIX="$qdos_prefix" make
  sudo PREFIX="$qdos_prefix" make install
)
