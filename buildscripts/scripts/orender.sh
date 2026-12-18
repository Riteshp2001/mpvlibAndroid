#!/bin/bash -e

. ../../include/path.sh
. "$DIR/include/depinfo.sh"

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	rm -rf omniphony-renderer/target ../harletty-bridge/target
	exit 0
else
	exit 255
fi

# Omniphony spatial-audio engine (liborender.so, loaded by libmpv at runtime
# via dlopen) plus the harletty decoder bridges it dlopens for TrueHD/E-AC-3,
# DTS and IAMF bitstreams. Built with cargo-ndk against this project's NDK;
# the resulting .so files land in the arch prefix and are packaged into the
# AAR by ndk-build (see app/src/main/jni/Android.mk).

case "$android_abi" in
	armeabi-v7a) rust_target=armv7-linux-androideabi ;;
	arm64-v8a) rust_target=aarch64-linux-android ;;
	x86) rust_target=i686-linux-android ;;
	x86_64) rust_target=x86_64-linux-android ;;
	*)
		echo "orender: unknown android_abi '$android_abi'" >&2
		exit 1
		;;
esac

export ANDROID_NDK_HOME="$DIR/sdk/android-ndk-${v_ndk}"
# Match the other Android libraries and the AAR's minSdk. In particular,
# 32-bit bionic only exposes fseeko/ftello (used by Lua) from API 24.
export CARGO_NDK_PLATFORM=24

if ! command -v cargo >/dev/null; then
	echo "orender: installing Rust toolchain via rustup..." >&2
	curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
	export PATH="$HOME/.cargo/bin:$PATH"
fi
rustup target add "$rust_target"
if ! cargo ndk --version >/dev/null 2>&1; then
	echo "orender: installing cargo-ndk..." >&2
	cargo install cargo-ndk --locked
fi

# Android libc lacks AT_EACCESS (used by the desktop head-tracker helper
# lookup in the engine); gate that call out on Android.
if ! git apply --reverse --check ../../patches/omniphony_android.patch 2>/dev/null; then
	git apply ../../patches/omniphony_android.patch
fi

echo "orender: building liborender for $android_abi..."
pushd omniphony-renderer >/dev/null
cargo ndk -t "$android_abi" build --release -p orender_ffi
popd >/dev/null

opus_lib_dir=$(find "$prefix_dir" -name libopus.a -exec dirname {} \; | head -n 1)
[ -n "$opus_lib_dir" ] || {
	echo "orender: static libopus.a not found under $prefix_dir (dep_opus)" >&2
	exit 1
}

echo "orender: building harletty bridges for $android_abi..."
OPUS_LIB_DIR="$opus_lib_dir" OPUS_STATIC=1 \
	cargo ndk -t "$android_abi" build --release \
		--manifest-path ../harletty-bridge/Cargo.toml \
		-p harletty-dolby-bridge -p harletty-dts-bridge -p harletty-iamf-bridge

mkdir -p "$prefix_dir/lib"
for lib in liborender.so libharletty_dolby_bridge.so libharletty_dts_bridge.so libharletty_iamf_bridge.so; do
	src=""
	for candidate in \
		"omniphony-renderer/target/$rust_target/release/$lib" \
		"../harletty-bridge/target/$rust_target/release/$lib"; do
		[ -f "$candidate" ] && src="$candidate" && break
	done
	[ -n "$src" ] || {
		echo "orender: built library $lib not found" >&2
		exit 1
	}
	cp "$src" "$prefix_dir/lib/$lib"
done
