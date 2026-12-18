# mpvlib Android

**MpvRx / mpvlibAndroid** — An Android video player library built on mpv.

Looking for the embedded Kodi engine? Its source and releases now live in
[KodiLibAndroid](https://github.com/Riteshp2001/kodilibandroid).

## What is This?

This library brings the full power of mpv to Android — play any video, generate thumbnails, and more. All through a simple Kotlin API.

## Features

### 🎥 Core Video Playback
- Full mpv engine on Android — play virtually any media file
- 200+ formats supported (mp4, mkv, avi, mov, webm, flac, mp3, gif, etc.)
- 15+ network protocols: http, https, rtmp, rtmps, rtp, rtsp, mms, tcp, udp, and more
- Android Surface rendering with hardware acceleration
- SOFA HRTF spatial audio through FFmpeg's libmysofa-powered `sofalizer` filter
- [Omniphony](https://github.com/mgth/Omniphony) spatial/object audio rendering via the built-in `orender` decoder (`--ad=orender`): TrueHD/E-AC-3/DTS/IAMF object tracks are handed to `liborender` (shipped in the AAR with the harletty Dolby/DTS/IAMF decoder bridges) and rendered to float PCM. Opt-in only — default playback is untouched. Point mpv at the shipped libraries from your app:
  - `--ad-orender-library=<nativeLibraryDir>/liborender.so`
  - `--ad-orender-bridge-path=<nativeLibraryDir>/libharletty_dolby_bridge.so:<nativeLibraryDir>/libharletty_dts_bridge.so:<nativeLibraryDir>/libharletty_iamf_bridge.so`
  - `--ad-orender-config=<filesDir>/orender/config.yaml` (a binaural-headphones default ships as the `orender/config.yaml` asset)
- Skip silence like ExoPlayer's, with the `skipsilence` audio filter (`--af=skipsilence`)
- Crossfades between playlist entries (`--audio-crossfade=<seconds>`), also into files a client loads itself (`--audio-crossfade-next`)

### 🖼️ Thumbnail Generation
- Two engines: mpv-based and direct FFmpeg
- Hardware-accelerated with MediaCodec
- Sync, async, and batch modes
- ~50-100ms per thumbnail

### 📜 Scripting
- **LuaJIT** 2.1 — mpv Lua scripts work as-is
- **JavaScript** via MuJS 1.3.9

### 🔒 Security
- SSL/TLS via MbedTLS
- Mozilla CA bundle dated 2026-10-20, matching [mpv-android commit 62013d4](https://github.com/mpv-android/mpv-android/commit/62013d44a6d30c26649a07c703c7626e9dd2ea99)
- Secure streaming by default

### 🎨 Video Output
- Vulkan rendering via libplacebo + shaderc
- GPU shader cache support
- Hardware-decoded video in `--vo=gpu` without the decoder's padding (no garbage strip at the bottom edge)
- Subtitle rendering with libass + HarfBuzz + FriBidi, with fontconfig fallback to the Android system fonts
- Rounded subtitle background boxes (`--sub-back-radius` with `--sub-border-style=background-box`)
- Decomposed (NFD) Korean subtitles drawn as whole Hangul syllables, not separate jamo
- AV1 decoding via dav1d

### ⚡ Modern Android API
- Kotlin-friendly with StateFlow / Flow support
- Observe any mpv property reactively
- Typed property delegates (Int, Long, Float, Double, Boolean, String, Node)

## Requirements

- Android 7.0+ (API 24+)
- Android Studio
- JDK 17+

## Quick Start

### Installation

1. Download the AAR from [releases](https://github.com/Riteshp2001/mpvlibAndroid/releases)
2. Place it in `app/libs/`
3. Add to your `build.gradle`:

```gradle
dependencies {
    implementation(files("libs/mpvlib.aar"))
}
```

### Basic Usage

```kotlin
import is.xyz.mpv.MPVLib

MPVLib.create(context)
MPVLib.init()

// Play anything — local file, stream
MPVLib.command("loadfile", "/sdcard/video.mp4")

// Controls
MPVLib.setPropertyBoolean("pause", true)
MPVLib.setPropertyBoolean("pause", false)

// Thumbnail
FastThumbnails.initialize(context)
FastThumbnails.generate("video.mp4", positionSec = 30.0, width = 320)
```

## Building from Source

### Prerequisites

```bash
sudo apt install openjdk-17-jdk ninja-build cmake autoconf automake \
    libtool-bin pkg-config meson wget
```

### Commands

```bash
./buildscripts/download.sh    # Download SDK, NDK, and dependencies
./buildscripts/buildall.sh    # Build everything (all 4 ABIs)
./buildscripts/docker-build.sh # Or build with Docker
```

Output: `app/build/outputs/aar/app-release.aar`

## Supported ABIs

- `arm64-v8a` (64-bit ARM)
- `armeabi-v7a` (32-bit ARM)
- `x86_64` (64-bit x86)
- `x86` (32-bit x86)

## Key Classes

| Class | Purpose |
|-------|---------|
| `MPVLib` | Main API — init, play, pause, seek, properties, events |
| `BaseMPVView` | Drop-in video surface for XML layouts |
| `FastThumbnails` | Generate thumbnails sync/async/batch |
| `Utils` | File helpers, metadata, storage, version info |
| `MPVNode` | Handle complex mpv data types |

All native dependency versions packaged into the AAR are available through
`Utils.VERSIONS`. Use the individual fields (for example,
`Utils.VERSIONS.mpv`, `Utils.VERSIONS.mpvClientApi`,
`Utils.VERSIONS.ffmpeg`, and `Utils.VERSIONS.libAvcodec`) or iterate over the
stable display map. Player/release versions are reported separately from
their library API/ABI versions:

```kotlin
Utils.VERSIONS.dependencies.forEach { (name, version) ->
    println("$name: $version")
}
```

## What's Inside

| Component | Version |
|-----------|---------|
| mpv | latest master (post-0.42.0, motion frame generation) |
| FFmpeg | n9.1 |
| libplacebo | latest master (PL_API_VER >= 418) |
| shaderc | Android NDK bundled version |
| libass | latest |
| fontconfig | 2.18.4 |
| dav1d | latest |
| libmysofa | 1.3.5 |
| LittleCMS2 | 2.20 |
| LuaJIT | 2.1 |
| MuJS (JavaScript) | 1.3.11 |
| MbedTLS | 3.6.8 |
| HarfBuzz | 15.2.0 |
| FreeType | 2.15.0 |
| FriBidi | 1.0.18 |
| libunibreak | 8.0.1 |
| Android NDK | r30 |
| Min API | 24 (Android 7.0) |

## License

**MIT License** — See [LICENSE](LICENSE).

## Credits

- [mpv](https://mpv.io/)
- Original authors: Ilya Zhuravlev and sfan5
