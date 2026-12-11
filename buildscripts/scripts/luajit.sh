#!/bin/bash -e

. ../../include/path.sh

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	make clean
	exit 0
else
	exit 255
fi

# LuaJIT only supports in-tree builds and does not keep
# target-specific artifacts apart, so we always do a clean build.
$0 clean

# LuaJIT's host tools must have the same pointer size as the target.
host_cc=gcc
[[ "$ndk_triple" == "arm"* || "$ndk_triple" == "i686"* ]] && host_cc="gcc -m32"

# -fPIC on the static library too, since it is linked into libmpv.so.
make -j$cores \
	HOST_CC="$host_cc" \
	CROSS="$ndk_triple-" \
	STATIC_CC="$CC -fPIC" DYNAMIC_CC="$CC -fPIC" \
	TARGET_LD="$CC" TARGET_AR="$AR rcus" TARGET_STRIP=llvm-strip \
	TARGET_SYS=Linux BUILDMODE=static \
	PREFIX="$prefix_dir"

make PREFIX="$prefix_dir" install

# luajit.pc embeds the absolute $prefix_dir. With PKG_CONFIG_SYSROOT_DIR=$prefix_dir (see
# include/path.sh) pkg-config would prepend it a second time, breaking mpv's lua include path.
# Rewrite the prefix to /usr/local like every other dependency's .pc file; the usr/local
# symlinks in $prefix_dir make the sysroot-prefixed paths resolve to the real files.
sed -i.bak 's|^prefix=.*|prefix=/usr/local|' "$prefix_dir/lib/pkgconfig/luajit.pc"
rm -f "$prefix_dir/lib/pkgconfig/luajit.pc.bak"
