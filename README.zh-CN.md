# libmmpv

[English](README.md)

精简的 **libmpv**：只暴露标准 C client API（`mpv/client.h`），一个共享库，LGPL，可交叉编译到 Linux / Windows / Android。

## 简介
同一套脚本和补丁产出两个 profile：

| profile | 用途 | 内容 |
|---|---|---|
| **music** | 音乐播放器 | 音频解复用/解码（mp3、flac、ogg/vorbis/opus、wav、aac、m4a/alac、mka/webm、ape、wavpack…）+ 内嵌封面。**无视频解码器** |
| **video** | 视频播放器 | music 全部 + h264 / hevc / vp8 / vp9 软解、av1（dav1d）、render API（OpenGL / 软件渲染，由宿主提供上下文）、硬解拷回 |

FFmpeg / libplacebo / dav1d / zlib（Linux/Android 另有 mbedTLS；Windows 的 HTTPS 用系统 Schannel）全部静态链入单个 `libmpv.so` / `libmpv-2.dll`；无 Lua / JS / cplayer / libcurl / OSC。

## 优点
- **平台**：Linux x86_64 / arm64、Windows x86_64 / arm64（llvm-mingw）、Android arm64-v8a / x86_64 / armeabi-v7a / x86（NDK r28c，16 KB 页对齐）。
- **LGPL** 构建（`-Dgpl=false`、FFmpeg `--disable-gpl --disable-nonfree`）。
- **只导出 `mpv_*` 符号**（54 个）；Windows DLL 只依赖系统 DLL，无 `libc++.dll`。
- **硬解（video，拷回方式）**：Windows `d3d11va-copy` / `dxva2-copy` / `nvdec-copy`，Linux `vaapi-copy` / `nvdec-copy`；需宿主设置 `hwdec=auto-copy`。
- **零拷贝硬解（Linux video）**：VA-API dmabuf → EGL image → GL texture（`hwdec=vaapi`）；宿主拥有 EGL GL context（render API）并传入 DRM render node fd。libEGL **不是**链接时依赖——mpv 的 14 个直接 EGL 入口点经惰性 `dlopen("libEGL.so.1")` 垫片转发，无 libEGL 的无头系统也能加载（audio-only 与 `vaapi-copy` 不受影响，零拷贝探测自动退回）。
- **网络内建**（无 `-net` 变体）：http / https / HLS，支持自定义 HTTP header、User-Agent、Referer、Cookie。HTTPS 信任系统证书库（Windows: Schannel；Linux/Android: mbedTLS 补丁）；Linux/Android 上系统库与 `ca_file` / `tls-ca-file` **合并**加载（merge，非替换），应用自带的 CA 文件（如内置根证书）不会丢掉系统 CA。
- **体积小**（strip 后）：music linux-x86_64 约 6.3 MB（gzip 2.6 MB），video 约 10–17 MB；详见 [docs/size-budget.md](docs/size-budget.md)。
- Android：音乐用 `audiotrack`，视频用 `vo=mediacodec_embed` + `hwdec=mediacodec`（无 GL render API）。

## 限制
- 无文本字幕（srt/ass/vtt）与 OSD 文字：libass 被替换为空桩。
- 不支持 macOS / iOS。
- music 不能解码视频；硬解拷回方式（`-copy`）在 Windows/Android 上唯一，Linux video 另有 EGL interop 零拷贝（见优点）。
- Linux video 的 vaapi 是**链接时依赖** `libva.so.2` / `libva-drm.so.2`，没有 libva 的系统无法加载。
- Linux 包以 Debian 12（glibc 2.36）为构建基线；video 包在 `lib/` 内附带自己的 `libdisplay-info.so.1`（各发行版 soname 不同），由 libmpv 的 `$ORIGIN` RUNPATH 查找，无需系统安装 libdisplay-info。
- Linux 运行时动态依赖 `libasound` / `libpulse` / `libpipewire-0.3`（音频输出）。
- HTTPS 使用系统信任库（Windows: Schannel；Linux/Android: mbedTLS 补丁，见 docs/header-streaming.md），不需要应用设置 `tls-ca-file`；Linux 已验证，Windows/Android 未验证。
- 未验证：Android 真机播放、真实 GPU 上的硬解、真实声卡输出、位图字幕。CI 只做构建、冒烟解码和软件渲染测试。
- 体积比最初估算大；少见的 bzip2 / lzma 封装可能不可用。

## 使用
从 [GitHub Releases](https://github.com/BBDXF/libmmpv/releases) 下载预编译包 `libmmpv-<profile>-<target>`（tar.gz / zip，附 `SHA256SUMS`；网络内建，自 v0.1.4 起无 `-net` 后缀）。
`profile` ∈ `music|video`，`target` ∈ `linux-x86_64|linux-arm64|win-x86_64|win-arm64|android-arm64|android-x86_64|android-armv7|android-x86`。

```
lib/libmpv.so(.2)  或  bin/libmpv-2.dll + lib/libmpv.dll.a
include/mpv/client.h stream_cb.h   (video 另有 render.h render_gl.h，Android 除外)
SIZES.md  SHA256SUMS  LICENSES/  upstream.lock
```
```bash
gcc app.c -I include -L lib -lmpv -Wl,-rpath,'$ORIGIN/lib'              # Linux
x86_64-w64-mingw32-clang app.c -I include -L lib -lmpv                  # Windows
```
最小示例：
```c
#include <mpv/client.h>
int main(void) {
    mpv_handle *h = mpv_create();
    mpv_set_option_string(h, "hwdec", "auto-copy");   // 可选，video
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
- **HTTP header**（内建）：在 `loadfile` 前用 node 字符串数组设置 `http-header-fields`，值里的逗号无需转义；`user-agent` / `referrer` / `cookies` 同理。
  完整示例见 [examples/play_with_headers.c](examples/play_with_headers.c) 与 [docs/header-streaming.md](docs/header-streaming.md)。
- **Android**：`System.loadLibrary("mpv")` 触发 `JNI_OnLoad` 注册 JavaVM；音乐设 `ao=audiotrack`；视频设 `vo=mediacodec_embed`、`hwdec=mediacodec`，并把 Surface 地址（`intptr_t`）传给 `wid`。

### 自行构建
```bash
scripts/build.sh <music|video> <target>                  # → dist/libmmpv-<profile>-<target>.tar.gz
WITH_NETWORK=0 scripts/build.sh music linux-x86_64       # 网络默认内建；HWDEC=0 可关闭 video 硬解
```
网络对每个 target 默认内建（`WITH_NETWORK=0` 可去掉；手动构建可用 `LEGACY_NET_ID=1` 恢复旧的 `-net` ID 后缀）。
依赖：Linux 需 `nasm cmake ninja-build pkg-config python3 meson(>=1.3) patchelf` 及 `libasound2-dev libpulse-dev libpipewire-0.3-dev libva-dev libdrm-dev libegl-dev hwdata`（libdisplay-info 从源码编译，版本钉在 `upstream.lock`）；
Windows 需 PATH 中有 llvm-mingw；Android 需 NDK r28c 并设置 `ANDROID_NDK`。也可直接用仓库的 `build` workflow。

## 版本与许可证
mpv v0.42.0 · FFmpeg n9.1 · libplacebo v7.387.0 · dav1d 1.5.5 · mbedTLS 3.6.8 · zlib 1.3.1 · libdisplay-info 0.1.1（见 `upstream.lock`）。

LGPL-2.1+（mpv、FFmpeg、libplacebo），dav1d BSD-2-Clause，libdisplay-info MIT，各许可证文本在包内 `LICENSES/`。Linux/Android 的构建因 mbedTLS（Apache-2.0）按 **LGPL-3.0+** 对待；Windows 使用系统 Schannel，不受影响。
FFmpeg 等静态链入，应用须动态链接 libmpv 并允许用户替换该库。这不是法律意见，分发前请自行核对。

## 更多文档
[docs/design.md](docs/design.md) · [docs/header-streaming.md](docs/header-streaming.md) · [docs/size-budget.md](docs/size-budget.md) · [docs/upstream-tracking.md](docs/upstream-tracking.md)
