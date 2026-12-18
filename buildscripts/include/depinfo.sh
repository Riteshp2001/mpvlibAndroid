#!/bin/bash -e

## Dependency versions
# Make sure to keep v_ndk and v_ndk_n in sync, both are listed on the NDK download page

v_sdk=16111833_latest
v_ndk=r30
v_ndk_n=30.0.16248370
v_sdk_platform=36
v_sdk_build_tools=37.0.0

# LuaJIT 2.1 is a rolling release, so pin a commit of its v2.1 branch
v_luajit=96f7b297326e9fd454b7186c6858b2773f94a0dc
v_lcms2=2.20
# mpv built by the library and no-vulkan variants tracks latest upstream master
# (FongMi builds its own fork). Latest master, not the v0.42.0 tag: post-0.42.0
# master adds libplacebo motion frame generation (--interpolation=motion,
# --motion-* options), which the 0.42.0 release predates. libplacebo likewise
# tracks latest master in download-deps.sh; scripts/libplacebo.sh fails the
# build if PL_API_VER < 418 (mpv's motion options require >= 418).
v_unibreak=8.0.1
v_harfbuzz=15.2.0
v_fribidi=1.0.18
v_freetype=2.15.0
v_mbedtls=3.6.8
v_openssl=3.6.5
v_mujs=1.3.11
v_libxml2=2.15.4
v_libmysofa=1.3.5
v_libaribcaption=1.1.2
v_fontconfig=2.18.4
v_curl=8.23.0
v_libbluray=1.5.0
v_libiconv=1.19.1
v_uchardet=0.0.8
v_bzip2=1.0.8
v_xz=5.8.4
v_zstd=1.5.7
v_libarchive=3.8.11
v_libdvdread=7.1.1
v_libdvdnav=7.0.0
v_rubberband=4.0.0
# Omniphony spatial audio: engine (orender FFI) + harletty decoder bridges.
# The mpv patches in patches/omniphony/ are from the mpv-v0.8.0 release tarball
# (sha256 04a572c583b4a70d9cf225f992cb447f8b540a7fd35558f55f7ef696432828f9).
v_omniphony=0.8.0
v_harletty=0.10.0
v_opus=1.6.1


## Dependency tree
# I would've used a dict but putting arrays in a dict is not a thing

dep_libiconv=()
dep_uchardet=(libiconv)
dep_bzip2=()
dep_xz=()
dep_zstd=()
dep_mbedtls=()
dep_dav1d=()
dep_libxml2=()
dep_libmysofa=()
dep_freetype2=()
dep_libaribcaption=(freetype2)
dep_ffmpeg=(mbedtls dav1d libxml2 libmysofa libaribcaption)
dep_fontconfig=(libxml2 freetype2)
dep_fribidi=()
dep_harfbuzz=()
dep_unibreak=()
dep_libass=(freetype2 fontconfig fribidi harfbuzz unibreak)
dep_luajit=()
dep_mujs=()
dep_openssl=()
dep_shaderc=()
dep_lcms2=()
dep_libplacebo=(shaderc lcms2)
dep_curl=(mbedtls)
dep_libbluray=()
dep_libarchive=(libiconv bzip2 xz zstd)
dep_libdvdread=()
dep_libdvdnav=(libdvdread)
dep_rubberband=()
dep_opus=()
dep_orender=(opus)
dep_mpv=(ffmpeg libass luajit libplacebo curl libbluray libiconv uchardet libarchive libdvdnav rubberband mujs opus orender)
dep_mpv_android=(mpv)


## for CI workflow

# pinned ffmpeg revision
v_ci_ffmpeg=n9.1

# Bump when the prefix recipe changes without a version change.
v_ci_prefix=3

# filename used to uniquely identify a build prefix
ci_tarball="prefix-ndk-${v_ndk}-luajit-${v_luajit}-mujs-${v_mujs}-unibreak-${v_unibreak}-harfbuzz-${v_harfbuzz}-fribidi-${v_fribidi}-freetype-${v_freetype}-libxml2-${v_libxml2}-libmysofa-${v_libmysofa}-libaribcaption-${v_libaribcaption}-fontconfig-${v_fontconfig}-mbedtls-${v_mbedtls}-curl-${v_curl}-libbluray-${v_libbluray}-libiconv-${v_libiconv}-uchardet-${v_uchardet}-bzip2-${v_bzip2}-xz-${v_xz}-zstd-${v_zstd}-libarchive-${v_libarchive}-libdvdread-${v_libdvdread}-libdvdnav-${v_libdvdnav}-rubberband-${v_rubberband}-openssl-${v_openssl}-ffmpeg-${v_ci_ffmpeg}-prefix-${v_ci_prefix}-lcms2-${v_lcms2}-omniphony-${v_omniphony}-harletty-${v_harletty}-opus-${v_opus}.tgz"
