# 设计说明

两个 profile、同一套代码和补丁：

| | music | video |
|---|---|---|
| 目标 | 音乐播放器 | 视频播放器 |
| FFmpeg | 音频解码/解复用 + 封面图(mjpeg/png) | music + h264/hevc/vp8/vp9/av1(dav1d) 软解 |
| mpv 视频输出 | 无 GL | libmpv render API: OpenGL(由宿主提供上下文) + SW |
| 硬件解码 | 无 | `-copy` way：d3d11va/dxva2(Win)、nvdec(x86_64)、vaapi(Linux)；**Android** 用 MediaCodec 直通（`hwdec=mediacodec` + `vo=mediacodec_embed`） |
| Android 输出 | audiotrack AO | `vo=mediacodec_embed` 渲到宿主 Surface（无 GL render API） |

## 共同约束
- LGPL：FFmpeg `--disable-gpl --disable-nonfree`，mpv `-Dgpl=false`。Linux/Android 网络构建额外 `--enable-version3`（mbedTLS 为 Apache-2.0）；Windows 网络构建用系统 Schannel，不需要。
- 单个共享库 `libmpv.so` / `libmpv-2.dll`，FFmpeg、libplacebo、dav1d、mbedTLS（Windows 用系统 Schannel）全部静态链入。
- 只暴露 C client API（`mpv/client.h`；video 额外 `render.h`/`render_gl.h`）。无 Lua/JS/cplayer/libcurl/lcms2/libarchive。
- 配置单一来源：`common/`（共享）+ `music/`、`video/`（overlay）+ `upstream.lock`（版本）。

## 为什么要"补丁 + 桩"
mpv v0.42.0 的 `meson.build:23-33` 无条件依赖 libavfilter、libswscale、libplacebo(>=7.387.0)、libass，
且没有对应的 meson 开关（已读源码确认）。因此：
1. **libplacebo**：保留依赖，但按 `common/libplacebo.options` 编译为无任何 GPU 后端的静态库（仅用其色彩空间等工具代码）。mpv 里调用 `pl_opengl_*`/`pl_d3d11_*` 的代码有 `PL_HAVE_*` 守卫（`video/out/gpu_next/context.c`）。
2. **libass**：`common/patches/mpv/0001-libass-stub.patch` 把依赖替换为 `third_party/libass-stub`（libass 0.17.4 的 ISC 头文件 + 约 150 行空实现）。
   与 media-kit 的 `mpv-remove-libass.patch`（1300~2800 行、需逐版本重做）相比，桩方案只改 `meson.build` 一处，
   源码里的字幕/OSD 代码仍在，但不会渲染任何文字。代价：库里多一点死代码。
3. **libavfilter / libswscale**：mpv 硬依赖，保留；FFmpeg 侧只白名单必要组件。

## 已知限制 / 取舍
- music 构建不能解码视频；视频文件只播放音轨（mpv 会警告缺少视频解码器）。
- 文本字幕和 OSD 文字不会渲染（libass 为桩）。位图字幕未验证。
- 已编译静态 zlib（FFmpeg PNG 封面解码需要）。bzip2/lzma 等其他压缩未启用。
- 硬件解码（video，run 45829808951 起）：只做拷回内存的 `-copy` 路径，mpv 源码仅加一处 `meson.build` 补丁（不开 d3d11 也能编译 d3d-hwaccel）。Windows 的 d3d11va/dxva2 和 NVDEC 是运行时加载；Linux 的 VAAPI 是链接时依赖 `libva/libva-drm`。真实 GPU 上的硬解未验证（CI 无 GPU），详见 README「硬件解码」章节。零拷贝（仅 Linux video）见下条。
- 零拷贝硬解（Linux video，EGL interop）：`video/mpv-video-linux.options` 在 vaapi 三项之上加 `-Degl=enabled`，连同 `-Ddrm` 打开 mpv 的 `dmabuf-interop-gl`（`video/out/hwdec/dmabuf_interop_gl.c`）：vaapi RA hwdec 把解码 dmabuf 导入为 EGL image（`EGL_EXT_image_dma_buf_import`）绑到 GL texture，无拷回。宿主契约（X11/Wayland 相同）：宿主自建 EGL display/context 并 make current，`mpv_render_context_create()` 传 `MPV_RENDER_PARAM_OPENGL_INIT_PARAMS` + `MPV_RENDER_PARAM_DRM_DISPLAY_V2`（DRM render node fd，mpv 的 `create_drm_va_display()` 在其上开 VA display），`hwdec=vaapi`。interop 探测发生在 `mpv_render_context_create()` 内（调用线程上），所以宿主必须先有 current context。只开 `-Degl` 一项：`egl-x11/wayland/drm`、`vaapi-x11/wayland` 是 mpv 自带窗口 VO 的 GL/VA context 路径（`x11` feature 还要求 `-Dgpl=true`——vo_x11.c / x11_common.c 是 GPL-only 文件），render API 用不到。**libEGL 不链接**：`common/patches/mpv/0004-egl-without-linking-libegl.patch` 保留 `dependency('egl')` 查找（缺头文件时 configure 报错）但把它移出链接列表，`video/out/opengl/egl_dlopen.c` 以惰性 `dlopen("libEGL.so.1")` 转发全部 14 个直接 EGL 入口点（`eglCreateImageKHR` / `eglGetPlatformDisplayEXT` 等 EXT 入口由 mpv 自己经 `eglGetProcAddress` 解析，不在此列；包装函数为隐藏可见性，导出面仍是 54 个 `mpv_*`）。没有 libEGL 的系统照样加载 libmpv.so（mmplayerEx 是 dlopen 它；audio-only / vaapi-copy 不受影响；包装函数返回 EGL“无”值，interop 探测失败即退回拷回/软解），check-deps.sh 因此继续把 libEGL 留在禁止链接列表里。实测增量（本地 WSL，linux-x86_64）：+20,480 B stripped / +6,832 B gzip。Windows/Android 不变。零拷贝本身未在任何真机 EGL context 上验证（CI 无 GPU）；本机 WSL 的 render-API 探针用宿主自有 EGL context + `DRM_DISPLAY_V2` 渲染 49/49 帧正常 EOF、interop 探测经垫片运行并干净退回，但 WSLg 的 EGL display 走 Mesa D3D12 后端，不 advertise `EGL_EXT_image_dma_buf_import`（该 gallium 驱动不设 `caps.dmabuf`），故退回拷回——即退回路径已验证，零拷贝生效需在真机 GPU 上验证。
- "无滤镜"：用户不能通过 API 之外设置 `af`/`vf`，但这是**运行时**约束（mpv 无构建开关）。库内部自动滤镜保留。若必须禁止，需要改 `options/options.c`。
- `-Dgl=enabled -Dplain-gl=enabled` 只编译 libmpv 的 OpenGL render API，不带窗口系统。D3D11 render API 需要 shaderc+spirv-cross，未启用。

> 以上全部是读源码得到的结论；**能否编译通过以 GitHub Actions 为准**。
