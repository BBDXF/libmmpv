# libmmpv

[简体中文](README.zh-CN.md)

A slim **libmpv**: only the standard C client API (`mpv/client.h`), one shared library, LGPL, cross-compiled for Linux / Windows / Android.

## Overview
The same scripts and patches build two profiles:

| profile | for | contents |
|---|---|---|
| **music** | music players | audio demux/decode (mp3, flac, ogg/vorbis/opus, wav, aac, m4a/alac, mka/webm, ape, wavpack…) + embedded cover art. **No video decoders** |
| **video** | video players | everything in music + h264 / hevc / vp8 / vp9 software decode, av1 (dav1d), the render API (OpenGL / software, context supplied by the host), hardware decode with copy-back |

FFmpeg / libplacebo / dav1d / zlib (plus mbedTLS on Linux/Android; HTTPS uses the system Schannel on Windows) are statically linked into a single `libmpv.so` / `libmpv-2.dll`; no Lua / JS / cplayer / libcurl / OSC.

## Highlights
- **Platforms**: Linux x86_64 / arm64, Windows x86_64 / arm64 (llvm-mingw), Android arm64-v8a / x86_64 / armeabi-v7a / x86 (NDK r28c, 16 KB page aligned).
- **LGPL** build (`-Dgpl=false`, FFmpeg `--disable-gpl --disable-nonfree`).
- **Exports only `mpv_*` symbols** (54); the Windows DLL depends only on system DLLs, no `libc++.dll`.
- **Hardware decode (video, copy-back)**: Windows `d3d11va-copy` / `dxva2-copy` / `nvdec-copy`, Linux `vaapi-copy` / `nvdec-copy`; the host sets `hwdec=auto-copy`.
- **Zero-copy hardware decode (Linux video)**: VA-API dmabuf → EGL image → GL texture (`hwdec=vaapi`); the host owns the EGL GL context (render API) and passes a DRM render-node fd. libEGL is **not** a link-time dependency — mpv's 14 direct EGL entry points are forwarded through a lazy `dlopen("libEGL.so.1")` shim, so headless systems without libEGL can still load the library (audio-only and `vaapi-copy` keep working; the zero-copy probe just falls back).
- **Network built in** (no `-net` variant): http / https / HLS, custom HTTP headers, User-Agent, Referer, Cookie. HTTPS trusts the **system certificate store** (Windows: Schannel; Linux/Android: a patched mbedTLS that loads `SSL_CERT_FILE` / `SSL_CERT_DIR` and the usual distro bundles), so applications do not need to set `tls-ca-file`. On Linux/Android the system store loads **in addition to** `ca_file` / `tls-ca-file` (merge, not replace), so an app-supplied CA file (e.g. a bundled root) never drops the system CAs.
- **Small** (stripped): music linux-x86_64 about 6.3 MB (2.6 MB gzip), video about 10–17 MB; see [docs/size-budget.md](docs/size-budget.md).
- Android: `audiotrack` for music, `vo=mediacodec_embed` + `hwdec=mediacodec` for video (no GL render API).

## Limitations
- No text subtitles (srt/ass/vtt) or OSD text: libass is replaced by an empty stub.
- No macOS / iOS.
- music cannot decode video; hardware decode is copy-back (`-copy`) only on Windows/Android — Linux video additionally has zero-copy VA-API via EGL interop (see Highlights).
- Linux video links `libva.so.2` / `libva-drm.so.2` at **link time**; systems without libva cannot load it.
- Linux packages are built on a Debian 12 (glibc 2.36) baseline; the video package bundles its own `libdisplay-info.so.1` in `lib/` (sonames vary across distros) and libmpv finds it via `$ORIGIN`, so no system libdisplay-info is needed.
- Linux needs `libasound` / `libpulse` / `libpipewire-0.3` at run time (audio output).
- HTTPS system-trust support is verified on Linux only; Windows (Schannel) and Android are not verified.
- Not verified: Android playback on a device, hardware decode on a real GPU, real sound-card output, bitmap subtitles. CI only builds and runs smoke-decode and software-render tests.
- Larger than first estimated; rare bzip2 / lzma containers may not work.

## Usage
Download a prebuilt package `libmmpv-<profile>-<target>` (tar.gz / zip, with `SHA256SUMS`; network built in, no `-net` suffix since v0.1.4) from [GitHub Releases](https://github.com/BBDXF/libmmpv/releases).
`profile` ∈ `music|video`, `target` ∈ `linux-x86_64|linux-arm64|win-x86_64|win-arm64|android-arm64|android-x86_64|android-armv7|android-x86`.

```
lib/libmpv.so(.2)  or  bin/libmpv-2.dll + lib/libmpv.dll.a
include/mpv/client.h stream_cb.h   (video also has render.h render_gl.h, except Android)
SIZES.md  SHA256SUMS  LICENSES/  upstream.lock
```
```bash
gcc app.c -I include -L lib -lmpv -Wl,-rpath,'$ORIGIN/lib'              # Linux
x86_64-w64-mingw32-clang app.c -I include -L lib -lmpv                  # Windows
```
Minimal example:
```c
#include <mpv/client.h>
int main(void) {
    mpv_handle *h = mpv_create();
    mpv_set_option_string(h, "hwdec", "auto-copy");   // optional, video
    mpv_initialize(h);
    const char *cmd[] = {"loadfile", "song.mp3", NULL};
    mpv_command(h, cmd);
    for (;;) {
        mpv_event *e = mpv_wait_event(h, -1);
        if (e->event_id == MPV_EVENT_END_FILE || e->event_id == MPV_EVENT_SHUTDOWN) break;
    }
    mpv_terminate_destroy(h);
}
```
- **HTTP headers** (built in): before `loadfile`, set `http-header-fields` as a node string array (commas in values need no escaping); `user-agent` / `referrer` / `cookies` work the same way.
  See [examples/play_with_headers.c](examples/play_with_headers.c) and [docs/header-streaming.md](docs/header-streaming.md).
- **Android**: `System.loadLibrary("mpv")` runs `JNI_OnLoad`, which registers the JavaVM; set `ao=audiotrack` for music; for video set `vo=mediacodec_embed`, `hwdec=mediacodec` and pass the Surface address (`intptr_t`) as `wid`.

### Building from source
```bash
scripts/build.sh <music|video> <target>                  # → dist/libmmpv-<profile>-<target>.tar.gz
WITH_NETWORK=0 scripts/build.sh music linux-x86_64       # network built in by default; HWDEC=0 disables video hardware decode
```
Network is built in for every target (`WITH_NETWORK=0` drops it; `LEGACY_NET_ID=1` restores the old `-net` ID suffix for manual builds).
Requirements: Linux needs `nasm cmake ninja-build pkg-config python3 meson(>=1.3) patchelf` plus `libasound2-dev libpulse-dev libpipewire-0.3-dev libva-dev libdrm-dev libegl-dev hwdata` (libdisplay-info is built from source, pinned in `upstream.lock`);
Windows needs llvm-mingw on PATH; Android needs NDK r28c with `ANDROID_NDK` set. The repository's `build` workflow does all of this too.

## Versions and licences
mpv v0.42.0 · FFmpeg n9.1 · libplacebo v7.387.0 · dav1d 1.5.5 · mbedTLS 3.6.8 · zlib 1.3.1 · libdisplay-info 0.1.1 (see `upstream.lock`).

LGPL-2.1+ (mpv, FFmpeg, libplacebo), dav1d BSD-2-Clause, libdisplay-info MIT; licence texts are in `LICENSES/` inside each package. The Linux/Android builds are treated as **LGPL-3.0+** because of mbedTLS (Apache-2.0); Windows uses the system Schannel and is not affected.
FFmpeg and friends are statically linked, so applications must link libmpv dynamically and let users replace it. This is not legal advice; check before distributing.

## More documentation
[docs/design.md](docs/design.md) · [docs/header-streaming.md](docs/header-streaming.md) · [docs/size-budget.md](docs/size-budget.md) · [docs/upstream-tracking.md](docs/upstream-tracking.md)
