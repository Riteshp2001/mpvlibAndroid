#!/bin/bash -e

. ../../include/path.sh
. "$DIR/include/depinfo.sh"

build=_build$ndk_suffix

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	rm -rf "$build"
	exit 0
else
	exit 255
fi

# Static libopus for the harletty IAMF bridge (orender.sh links it in via
# OPUS_LIB_DIR). No programs or tests.
unset CC CXX
meson setup "$build" --cross-file "$prefix_dir/crossfile.txt" \
	-Ddefault_library=static \
	-Dtests=disabled -Dextra-programs=disabled -Ddocs=disabled

ninja -C "$build" -j"$cores"
DESTDIR="$prefix_dir" ninja -C "$build" install

test -f "$prefix_dir/lib/libopus.a" || {
	echo "Static libopus was not installed" >&2
	exit 1
}
"${INSTALL:-install}" -Dm644 COPYING "$prefix_dir/share/licenses/opus/COPYING"
