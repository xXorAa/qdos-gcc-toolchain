# QDOS GCC toolchain

Build and install a cross-development toolchain for Sinclair QL programs
targeting QDOS. The build combines GCC 2.95.3 configured for the `qdos` target,
the QDOS C library and headers, QDOS GCC extra tools, QMAC Portable, and XTC68.

## Requirements

- A Unix-like build host with a POSIX shell, Git, a host GCC, and Make
- Meson and Ninja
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

The script fetches the current default branch of each component. Use a fresh
checkout for a rebuild because the script leaves its source and build
directories in place.

## Use the toolchain

Add the installed tools to your shell's `PATH`. Adjust the path if you used a
custom prefix.

```sh
export PATH="/usr/local/qdos/bin:$PATH"
qdos-gcc --version
```
