#!/bin/bash -e

# go to buildscripts root folder
cd "$( dirname "${BASH_SOURCE[0]}" )/.."

. ./include/depinfo.sh
. ./include/build_config.sh

ci_build_arches=(
	armv7l
	arm64
)
[ "$ENABLE_X86_ARCH" = "true" ] && ci_build_arches+=(
	x86
	x86_64
)

ci_arch_tag=$(IFS=-; echo "${ci_build_arches[*]}")
ci_cache_identifier="${ci_tarball%.tgz}-abi-${ci_arch_tag}.tgz"

msg() {
	printf '==> %s\n' "$1"
}

ffmpeg_repository=${FFMPEG_GIT_URL:-https://github.com/FongMi/FFmpeg.git}
dav1d_repository=${DAV1D_GIT_URL:-https://github.com/videolan/dav1d}
libass_repository=${LIBASS_GIT_URL:-https://github.com/libass/libass}
libplacebo_repository=${LIBPLACEBO_GIT_URL:-https://github.com/FongMi/libplacebo.git}

resolve_ci_commit() {
	local configured_commit=$1
	local repository=$2
	local branch=$3
	local name=$4
	local result
	local commit=$configured_commit

	# A full commit SHA in place of the branch name is a pin, used as-is.
	if [[ -z "$commit" && "$branch" =~ ^[0-9a-fA-F]{40}$ ]]; then
		commit=$branch
	fi
	if [[ -z "$commit" ]]; then
		result=$(git ls-remote --exit-code "$repository" "refs/heads/$branch") || {
			echo "Failed to resolve $name branch $branch from $repository." >&2
			return 1
		}
		if [[ $(printf '%s\n' "$result" | grep -c .) != 1 ]]; then
			echo "Expected exactly one ref for $name branch $branch." >&2
			return 1
		fi
		commit=${result%%[[:space:]]*}
	fi
	if [[ ! "$commit" =~ ^[0-9a-fA-F]{40}$ ]]; then
		echo "Invalid $name commit: $commit" >&2
		return 1
	fi
	printf '%s\n' "$commit" | tr '[:upper:]' '[:lower:]'
}

resolve_mpv_commit() {
	local configured_commit=$1 repository=$2 ref=$3 result hash name
	local branch_commit= tag_commit= peeled_commit= commit
	if [[ -n "$configured_commit" ]]; then
		resolve_ci_commit "$configured_commit" "$repository" "$ref" mpv
		return
	fi
	result=$(git ls-remote --exit-code "$repository" \
		"refs/heads/$ref" "refs/tags/$ref" "refs/tags/$ref^{}") || {
		echo "Failed to resolve mpv ref $ref from $repository." >&2
		return 1
	}
	while read -r hash name; do
		case "$name" in
			"refs/heads/$ref") branch_commit=$hash ;;
			"refs/tags/$ref") tag_commit=$hash ;;
			"refs/tags/$ref^{}") peeled_commit=$hash ;;
		esac
	done <<< "$result"
	if [[ -n "$branch_commit" && -n "$tag_commit" ]]; then
		echo "mpv ref $ref is ambiguous: both a branch and tag exist." >&2
		return 1
	fi
	commit=${branch_commit:-${peeled_commit:-$tag_commit}}
	if [[ -z "$commit" ]]; then
		echo "mpv ref $ref does not resolve to a commit." >&2
		return 1
	fi
	resolve_ci_commit "$commit" "$repository" "$ref" mpv
}

fetch_prefix() {
	if [[ "$CACHE_MODE" == folder ]]; then
		local text=
		if [ -f "$CACHE_FOLDER/id.txt" ]; then
			text=$(cat "$CACHE_FOLDER/id.txt")
		else
			echo "Cache seems to be empty"
		fi
		printf 'Expecting "%s",\nfound     "%s".\n' "$ci_cache_identifier" "$text"
		if [[ "$text" == "$ci_cache_identifier" ]]; then
			if tar -xzf - -C prefix <"$CACHE_FOLDER/data.tgz" && validate_base_prefix; then
				msg "Restored base prefix ($ci_cache_identifier)"
				return 0
			fi
			echo "Invalid cached base prefix; rebuilding."
			rm -rf prefix
			mkdir -p prefix
		fi
	fi
	return 1
}

validate_base_prefix() {
	local arch
	for arch in "${ci_build_arches[@]}"; do
		[[ -s "prefix/$arch/lib/libffmpeg.so" &&
		   -s "prefix/$arch/lib/libshaderc.a" &&
		   -s "prefix/$arch/lib/liblcms2.a" ]] || return 1
	done
}

build_prefix() {
	msg "Building the base prefix ($ci_cache_identifier)..."

	msg "Fetching deps"
	IN_CI=1 ./include/download-deps.sh base

	# Build everything mpv depends on for every packaged ABI, except libplacebo
	# (cached separately because it follows a moving branch) and mpv itself.
	for arch in "${ci_build_arches[@]}"; do
		msg "Building dependency prefix for $arch"
		./buildall.sh --arch "$arch" --only-deps mpv-base
	done
	if ! validate_base_prefix; then
		echo "Incomplete base prefix for ${ci_build_arches[*]}." >&2
		return 1
	fi

	if [[ "$CACHE_MODE" == folder && -w "$CACHE_FOLDER" ]]; then
		msg "Compressing the prefix"
		tar -czf - -C prefix . >"$CACHE_FOLDER/data.tgz"
		echo "$ci_cache_identifier" >"$CACHE_FOLDER/id.txt"
	fi
}

validate_libplacebo() {
	local root=$1 arch installed
	for arch in "${ci_build_arches[@]}"; do
		installed="$root/$arch/usr/local"
		[[ -s "$installed/lib/libplacebo.a" &&
		   -s "$installed/lib/pkgconfig/libplacebo.pc" &&
		   -s "$installed/include/libplacebo/config.h" &&
		   -s "$installed/share/licenses/libplacebo/LICENSE" ]] || return 1
	done
}

install_libplacebo() (
	local stage arch cache=${LIBPLACEBO_CACHE_FOLDER:-}
	stage=$(mktemp -d)
	trap 'rm -rf "$stage"' EXIT
	if [[ "$CACHE_MODE" == folder && -n "$cache" &&
	      -f "$cache/id.txt" && $(cat "$cache/id.txt") == "$libplacebo_cache_identifier" ]] &&
	   tar -xzf - -C "$stage" <"$cache/data.tgz" && validate_libplacebo "$stage"; then
		msg "Restored libplacebo ($libplacebo_cache_identifier)"
	else
		rm -rf "$stage"
		mkdir -p "$stage"
		msg "Building libplacebo ($libplacebo_cache_identifier)"
		IN_CI=1 ./include/download-deps.sh libplacebo
		for arch in "${ci_build_arches[@]}"; do
			LIBPLACEBO_DESTDIR="$stage/$arch" ./buildall.sh --arch "$arch" -n libplacebo
		done
		if ! validate_libplacebo "$stage"; then
			echo "Incomplete libplacebo install for ${ci_build_arches[*]}." >&2
			return 1
		fi
		if [[ "$CACHE_MODE" == folder && -n "$cache" && -w "$cache" ]]; then
			tar -czf - -C "$stage" . >"$cache/data.tgz"
			printf '%s\n' "$libplacebo_cache_identifier" >"$cache/id.txt"
		fi
	fi
	for arch in "${ci_build_arches[@]}"; do
		cp -a "$stage/$arch/usr/local/." "prefix/$arch/"
	done
)

verify_build_outputs() {
	local aar=../app/build/outputs/aar/app-release.aar
	local file abi library entries
	local abis=(armeabi-v7a arm64-v8a)
	if [ "$ENABLE_X86_ARCH" = "true" ]; then
		abis+=(x86 x86_64)
	fi
	for file in \
		"$aar" \
		../build/renderer-sdk/files.sha256 \
		../build/renderer-sdk/provenance.properties \
		"build/bdj/libbluray-j2se-${v_libbluray}.jar" \
		"build/bdj/libbluray-awt-j2se-${v_libbluray}.jar" \
		prefix/armv7l/lib/libbluray.a prefix/armv7l/lib/libfreetype.a \
		prefix/arm64/lib/libbluray.a prefix/arm64/lib/libfreetype.a; do
		if [[ ! -s "$file" ]]; then
			echo "Missing or empty FongMi build output: $file" >&2
			return 1
		fi
	done
	if ! unzip -tqq "$aar" || ! entries=$(unzip -Z -1 "$aar"); then
		echo "FongMi AAR is invalid: $aar" >&2
		return 1
	fi
	for abi in "${abis[@]}"; do
		for library in libmpv.so libplayer.so libffmpeg.so; do
			if ! grep -Fxq "jni/$abi/$library" <<< "$entries"; then
				echo "FongMi AAR is missing jni/$abi/$library." >&2
				return 1
			fi
		done
	done
	if ! (set -o pipefail; unzip -p "$aar" assets/cacert.pem | cmp - ../app/src/main/assets/cacert.pem); then
		echo "FongMi AAR certificate bundle does not match the source." >&2
		return 1
	fi
	if ! (cd ../build/renderer-sdk && sha256sum --status -c files.sha256); then
		echo "FongMi renderer SDK checksum verification failed." >&2
		return 1
	fi
	if [[ -z "${MPV_GIT_COMMIT:-}" || -z "${LIBPLACEBO_GIT_COMMIT:-}" ]] ||
		! grep -Fxq "mpv-motion.commit=$MPV_GIT_COMMIT" ../build/renderer-sdk/provenance.properties ||
		! grep -Fxq "libplacebo.commit=$LIBPLACEBO_GIT_COMMIT" ../build/renderer-sdk/provenance.properties; then
		echo "FongMi renderer SDK source revisions do not match the build." >&2
		return 1
	fi
}

export WGET="wget --progress=bar:force"
: "${MPV_GIT_URL:=https://github.com/FongMi/mpv.git}"
: "${MPV_GIT_REF:=fongmi}"

if [[ "$1" == export || "$1" == install ]]; then
	MPV_GIT_COMMIT=$(resolve_mpv_commit \
		"${MPV_GIT_COMMIT:-$v_ci_mpv}" "$MPV_GIT_URL" "$MPV_GIT_REF")
	FFMPEG_GIT_COMMIT=$(resolve_ci_commit \
		"${FFMPEG_GIT_COMMIT:-}" "$ffmpeg_repository" "$v_ci_ffmpeg" FFmpeg)
	DAV1D_GIT_COMMIT=$(resolve_ci_commit \
		"${DAV1D_GIT_COMMIT:-}" "$dav1d_repository" "$v_ci_dav1d" dav1d)
	LIBASS_GIT_COMMIT=$(resolve_ci_commit \
		"${LIBASS_GIT_COMMIT:-}" "$libass_repository" "$v_ci_libass" libass)
	LIBPLACEBO_GIT_COMMIT=$(resolve_ci_commit \
		"${LIBPLACEBO_GIT_COMMIT:-}" "$libplacebo_repository" \
		"$v_ci_libplacebo" libplacebo)
	export MPV_GIT_COMMIT FFMPEG_GIT_COMMIT DAV1D_GIT_COMMIT LIBASS_GIT_COMMIT
	export LIBPLACEBO_GIT_COMMIT
	freetype_archive="sources/freetype-${v_freetype}.tar.gz"
	if [[ ! -s "$freetype_archive" ]]; then
		echo "Missing Freetype archive: $freetype_archive" >&2
		exit 1
	fi
	freetype_sha=$(sha256sum "$freetype_archive")
	native_source_id=$(printf '%s\n' \
		"ffmpeg=$FFMPEG_GIT_COMMIT" \
		"uavs3d=$v_ci_uavs3d" \
		"dav1d=$DAV1D_GIT_COMMIT" \
		"libass=$LIBASS_GIT_COMMIT" \
		"freetype=$freetype_sha" | sha256sum)
	native_source_id=${native_source_id%%[[:space:]]*}
	if [[ ! "$native_source_id" =~ ^[0-9a-f]{64}$ ]]; then
		echo "Failed to compute native source cache identifier." >&2
		exit 1
	fi
	prefix_recipe_manifest=$(
		for recipe in buildall.sh include/*.sh include/*.py patches/*.patch scripts/*.sh; do
			case "$recipe" in
				include/ci.sh|scripts/libplacebo.sh|scripts/mpv.sh|scripts/mpv-android.sh|scripts/write_versions.sh|patches/mpv_*.patch)
					continue ;;
			esac
			sha256sum "$recipe" || exit 1
		done
	)
	prefix_recipe_id=$(printf '%s\n' "$prefix_recipe_manifest" | sha256sum)
	prefix_recipe_id=${prefix_recipe_id%%[[:space:]]*}
	if [[ ! "$prefix_recipe_id" =~ ^[0-9a-f]{64}$ ]]; then
		echo "Failed to compute dependency recipe cache identifier." >&2
		exit 1
	fi
	ci_cache_identifier=$(printf '%s\n' "$ci_tarball" "$native_source_id" \
		"$prefix_recipe_id" "$ci_arch_tag" | sha256sum)
	ci_cache_identifier=${ci_cache_identifier%%[[:space:]]*}
	if [[ ! "$ci_cache_identifier" =~ ^[0-9a-f]{64}$ ]]; then
		echo "Failed to compute dependency cache identifier." >&2
		exit 1
	fi
	ci_cache_identifier="prefix-base-${ci_cache_identifier}-abi-${ci_arch_tag}.tgz"
	libplacebo_recipe=$(sha256sum scripts/libplacebo.sh)
	# libplacebo links against shaderc and LittleCMS2 from the matching base prefix.
	libplacebo_cache_identifier=$(printf '%s\n' "$ci_cache_identifier" \
		"$LIBPLACEBO_GIT_COMMIT" "$libplacebo_recipe" | sha256sum)
	libplacebo_cache_identifier="prefix-libplacebo-${libplacebo_cache_identifier%%[[:space:]]*}-abi-${ci_arch_tag}.tgz"
	# Content fingerprint of everything that changes the native build: tracked
	# app/Gradle sources and buildscripts. The commit SHA and the release
	# version are deliberately excluded so a version bump or a docs-only commit
	# reuses the cached native libraries; the AAR is re-packaged for the current
	# version instead (see MPV_PACKAGE_ONLY in scripts/mpv-android.sh).
	native_content_manifest=$(
		git -C .. ls-files app/src app/build.gradle build.gradle settings.gradle buildscripts |
			grep -v '^buildscripts/sources/' |
			LC_ALL=C sort |
			while read -r tracked_file; do
				# Tracked gitlinks (app/src/main/jniLibs) are directories, not files.
				[[ -f "../$tracked_file" ]] || continue
				if [[ "$tracked_file" == "app/build.gradle" ]]; then
					sed -e '/^version = /d' -e '/versionCode/d' "../$tracked_file" |
						sha256sum || exit 1
				else
					sha256sum "../$tracked_file" || exit 1
				fi
			done
	) || {
		echo "Failed to fingerprint FongMi native sources." >&2
		exit 1
	}
	native_content_id=$(printf '%s\n' "$native_content_manifest" | sha256sum)
	native_content_id=${native_content_id%%[[:space:]]*}
	fongmi_native_cache_identifier=$(printf '%s\n' \
		"schema=fongmi-native-v1" \
		"content=$native_content_id" \
		"mpv=$MPV_GIT_URL@$MPV_GIT_COMMIT" \
		"mpv_ref=$MPV_GIT_REF" \
		"libplacebo_repository=$libplacebo_repository" \
		"prefix=$ci_cache_identifier" \
		"libplacebo=$libplacebo_cache_identifier" \
		"runner_image=${ImageVersion:-unknown}" | sha256sum)
	fongmi_native_cache_identifier=${fongmi_native_cache_identifier%%[[:space:]]*}
	if [[ ! "$fongmi_native_cache_identifier" =~ ^[0-9a-f]{64}$ ]]; then
		echo "Failed to compute FongMi native cache identifier." >&2
		exit 1
	fi
	fongmi_native_cache_identifier="fongmi-native-${fongmi_native_cache_identifier}-abi-${ci_arch_tag}"
	aar_cache_identifier=$(printf '%s\n' \
		"schema=fongmi-outputs-v2" \
		"native=$fongmi_native_cache_identifier" \
		"version=$(./version.sh name)" \
		"version_code=$(./version.sh code)" | sha256sum)
	aar_cache_identifier=${aar_cache_identifier%%[[:space:]]*}
fi

if [ "$1" = "export" ]; then
	# Export the exact native source revisions used by the cache and build steps.
	echo "MPV_GIT_COMMIT=$MPV_GIT_COMMIT"
	echo "FFMPEG_GIT_COMMIT=$FFMPEG_GIT_COMMIT"
	echo "UAVS3D_GIT_COMMIT=$v_ci_uavs3d"
	echo "DAV1D_GIT_COMMIT=$DAV1D_GIT_COMMIT"
	echo "LIBASS_GIT_COMMIT=$LIBASS_GIT_COMMIT"
	echo "LIBPLACEBO_GIT_COMMIT=$LIBPLACEBO_GIT_COMMIT"
	echo "CACHE_IDENTIFIER=$ci_cache_identifier"
	echo "LIBPLACEBO_CACHE_IDENTIFIER=$libplacebo_cache_identifier"
	echo "NATIVE_CACHE_IDENTIFIER=$fongmi_native_cache_identifier"
	echo "AAR_CACHE_IDENTIFIER=$aar_cache_identifier"
	exit 0
elif [ "$1" = "install" ]; then
	# install deps
	if [[ -n "$ANDROID_HOME" && -d "$ANDROID_HOME" ]]; then
		msg "Linking existing SDK"
		mkdir -p sdk
		ln -sfv "$ANDROID_HOME" sdk/android-sdk-linux
	fi

	msg "Fetching SDK + NDK"
	IN_CI=1 ./include/download-sdk.sh

	msg "Fetching mpv"
	if [ ! -d deps/mpv/.git ]; then
		git init -q deps/mpv
	fi
	# Keep the fetched repository URL available for the renderer SDK provenance.
	# A fetch using only a raw URL does not create a Git remote.
	if git -C deps/mpv remote get-url origin >/dev/null 2>&1; then
		git -C deps/mpv remote set-url origin "$MPV_GIT_URL"
	else
		git -C deps/mpv remote add origin "$MPV_GIT_URL"
	fi
	git -C deps/mpv fetch --depth 1 origin "$MPV_GIT_COMMIT"
	git -C deps/mpv checkout --force --detach FETCH_HEAD
	if [[ $(git -C deps/mpv rev-parse --verify 'HEAD^{commit}') != "$MPV_GIT_COMMIT" ]]; then
		echo "The fetched mpv revision did not match the requested commit." >&2
		exit 1
	fi

	msg "Trying to fetch existing prefix"
	rm -rf prefix
	mkdir -p prefix
	if ! fetch_prefix; then
		build_prefix
	fi
	install_libplacebo
	exit 0
elif [ "$1" = "verify-outputs" ]; then
	verify_build_outputs || exit 1
	exit 0
elif [ "$1" = "build" ]; then
	# run build
	:
else
	exit 1
fi

for arch in "${ci_build_arches[@]}"; do
	msg "Building mpv for $arch"
	./buildall.sh --arch "$arch" -n mpv || {
		build_dir="deps/mpv/_build_$arch"
		[ ! -f "$build_dir/config.h" ] && \
			[ -f "$build_dir/meson-logs/meson-log.txt" ] && \
			cat "$build_dir/meson-logs/meson-log.txt"
		exit 1
	}
done

msg "Building mpv-android"
./buildall.sh -n

exit 0
