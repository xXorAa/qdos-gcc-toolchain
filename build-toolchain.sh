#! /bin/sh

git clone --depth=1 https://github.com/xXorAa/qdos-gcc-2.95.3
git clone --depth=1 https://github.com/xXorAa/qdos-gcc-extra-tools
git clone --depth=1 https://github.com/xXorAa/qdos-libc
git clone --depth=1 https://codeberg.org/stronnag/xtc68

(
  cd qdos-libc

  sudo PREFIX=/opt/qdos-gcc make install-includes
)

(
  cd xtc68

  meson setup build --strip --prefix=/opt/qdos-gcc/
  ninja -C build

  sudo ninja -C build install
)

(
  cd qdos-gcc-extra-tools

  ./configure --prefix=/opt/qdos-gcc

  make
  sudo make install
)

(
  mkdir build-gcc

  cd build-gcc
  CC="gcc --std=gnu89" ../qdos-gcc-2.95.3/configure --prefix=/opt/qdos-gcc/ --target=qdos
  make

  sudo make install
)

(
  cd qdos-libc

  export PATH=/opt/qdos-gcc/bin:$PATH

  PREFIX=/opt/qdos-gcc/ make
  sudo PREFIX=/opt/qdos-gcc/ make install
)
