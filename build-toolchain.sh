#! /bin/sh

qdos_prefix=${1:-/usr/local/qdos}

install_command() {
  install_dir=$qdos_prefix
  while [ ! -e "$install_dir" ]; do
    install_dir=$(dirname -- "$install_dir")
  done

  if [ -w "$install_dir" ] && [ -x "$install_dir" ]; then
    "$@"
  else
    sudo "$@"
  fi
}

git clone --depth=1 https://github.com/xXorAa/qdos-gcc-2.95.3
rm -rf qdos-gcc-2.95.3/.git
git clone --depth=1 https://github.com/xXorAa/qdos-gcc-extra-tools
rm -rf qdos-gcc-extra-tools/.git
git clone --depth=1 https://github.com/xXorAa/qdos-libc
rm -rf qdos-libc/.git
git clone --depth=1 https://github.com/xXorAa/qmac-portable
rm -rf qmac-portable/.git
git clone --depth=1 https://codeberg.org/stronnag/xtc68
rm -rf xtc68/.git

(
  cd qdos-libc

  install_command env PREFIX="$qdos_prefix" make install-includes
  install_command ln -sf "$qdos_prefix/share/qdos/include" "$qdos_prefix/include"
)

(
  cd xtc68

  meson setup build --strip --prefix="$qdos_prefix"
  ninja -C build

  install_command ninja -C build install
)

(
  cd qmac-portable

  make

  install_command env PREFIX="$qdos_prefix" make install
)

(
  cd qdos-gcc-extra-tools

  ./configure --prefix="$qdos_prefix"

  make
  install_command make install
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

  install_command make install
)

(
  cd qdos-libc

  export PATH="$qdos_prefix/bin:$PATH"

  PREFIX="$qdos_prefix" make
  install_command env PREFIX="$qdos_prefix" make install
)
