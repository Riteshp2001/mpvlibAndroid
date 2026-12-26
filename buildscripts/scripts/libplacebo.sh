#!/bin/bash -e

. ../../include/path.sh

build=_build$ndk_suffix

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	rm -rf $build
	exit 0
else
	exit 255
fi

case "$prefix_dir" in
	"$DIR"/prefix/*) ;;
	*) echo "Invalid build prefix: $prefix_dir" >&2; exit 1 ;;
esac

rm -f \
	"$prefix_dir/lib/libshaderc.a" \
	"$prefix_dir/lib/libshaderc_combined.a" \
	"$prefix_dir/lib/pkgconfig/shaderc.pc" \
	"$prefix_dir/lib/pkgconfig/shaderc_combined.pc"

# A driver can return an undocumented sync status during teardown. Apply the
# local patch during compilation and restore the pinned source on exit.
gl_sync_patch="$DIR/patches/libplacebo-gl-sync.patch"
if ! git apply --check "$gl_sync_patch"; then
    echo "libplacebo GL sync patch needs updating for this source revision." >&2
    exit 1
fi
git apply "$gl_sync_patch"
trap 'git apply --reverse "$gl_sync_patch"' EXIT

unset CC CXX
meson setup $build --cross-file "$prefix_dir"/crossfile.txt \
	-Dopengl=enabled \
	-Dvulkan=disabled \
	-Dshaderc=disabled \
	-Dlcms=enabled -Ddemos=false

# The feature must be compiled in, not merely installed in the sysroot.
grep -Eq '^#define PL_HAVE_LCMS 1([[:space:]]|$)' "$build/src/include/libplacebo/config.h" || {
	echo "LittleCMS2 support is disabled in libplacebo" >&2
	exit 1
}

# mpv exposes motion frame generation (--interpolation=motion, --motion-*)
# only with libplacebo PL_API_VER >= 418. Fail loudly instead of silently
# packaging a libmpv without those options.
pl_api_ver=$(sed -n 's/^#define PL_API_VER \([0-9][0-9]*\).*/\1/p' "$build/src/include/libplacebo/config.h" | head -n 1)
if [ -z "$pl_api_ver" ] || [ "$pl_api_ver" -lt 418 ]; then
	echo "libplacebo PL_API_VER ${pl_api_ver:-unknown} < 418: motion frame generation unavailable" >&2
	exit 1
fi

ninja -C $build -j$cores
DESTDIR="$prefix_dir" ninja -C $build install

# add missing library for static linking
# this isn't "-lstdc++" due to a meson bug: https://github.com/mesonbuild/meson/issues/11300
${SED:-sed} '/^Libs:/ s|$| -llcms2 -lc++|' "$prefix_dir/lib/pkgconfig/libplacebo.pc" -i

# libplacebo is static; propagate lcms2 to libmpv's shared linker invocation.
pkg-config --libs libplacebo | grep -Fq -- '-llcms2' || {
	echo "libplacebo pkg-config metadata is missing -llcms2" >&2
	exit 1
}
