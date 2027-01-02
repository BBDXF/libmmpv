#!/usr/bin/env bash
# Usage: release-notes.sh <tag>  -> release notes (bilingual) on stdout, versions from upstream.lock
set -euo pipefail
cd "$(dirname "$0")/.."
. ./upstream.lock
TAG=${1:?tag}
cat <<EOF
## libmmpv $TAG

**中文**：精简版 libmpv（mpv $MPV_TAG + FFmpeg $FFMPEG_TAG + libplacebo $LIBPLACEBO_TAG，无 GPU 后端；video 含 dav1d $DAV1D_TAG）。每个 target 恰好两个包：music 与 video；网络（http/https/HLS）**内建**，HTTPS 使用系统信任库（Windows: Schannel；Linux/Android: mbedTLS $MBEDTLS_VERSION），bilibili 等 https 站点开箱即用。
Linux 包改用 **Debian 12（glibc 2.36）** 构建基线；video 包附带 libdisplay-info $LIBDISPLAY_INFO_VERSION（各发行版 soname 不同）并由 libmpv 的 \`\$ORIGIN\` RUNPATH 找到；Linux video 另含 EGL 零拷贝 VA-API。

**English**: a slim libmpv (mpv $MPV_TAG + FFmpeg $FFMPEG_TAG + libplacebo $LIBPLACEBO_TAG, no GPU backend; video adds dav1d $DAV1D_TAG). Exactly two artifacts per target: music and video; network (http/https/HLS) is **built in**, HTTPS uses the system trust store (Windows: Schannel; Linux/Android: mbedTLS $MBEDTLS_VERSION), so https sites like bilibili work out of the box.
Linux packages are built on a **Debian 12 (glibc 2.36)** baseline; the video package ships libdisplay-info $LIBDISPLAY_INFO_VERSION (sonames differ across distros), found through libmpv's \`\$ORIGIN\` RUNPATH; Linux video also includes EGL zero-copy VA-API.

\`libmmpv-<profile>-<target>.(tar.gz|zip)\`，校验 / checksums: \`SHA256SUMS\`。用法见 README / usage: see the README.

| profile | linux-x86_64 | linux-arm64 | win-x86_64 | win-arm64 | android (arm64 / x86_64 / armv7 / x86) |
|---|---|---|---|---|---|
| music (audio only) | ✅ | ✅ | ✅ | ✅ | ✅ |
| video | ✅ | ✅ | ✅ | ✅ | ✅ |

**注意 / Notes**: 网络内建，\`-net\` 后缀已取消（手动构建可用 \`LEGACY_NET_ID=1\` 恢复旧命名）；仅 Linux 本地实测；Windows、Android、GPU 硬解未测试；libass 为空桩（不渲染字幕和 OSD 文字）。Network is built in (the \`-net\` suffix is gone; \`LEGACY_NET_ID=1\` restores the old naming for manual builds); only Linux was tested locally; Windows, Android and GPU decoding are untested; libass is a stub (no subtitle / OSD text).
EOF
