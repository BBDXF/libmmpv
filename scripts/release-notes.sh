#!/usr/bin/env bash
# Usage: release-notes.sh <tag>  -> release notes (bilingual) on stdout, versions from upstream.lock
set -euo pipefail
cd "$(dirname "$0")/.."
. ./upstream.lock
TAG=${1:?tag}
cat <<EOF
## libmmpv $TAG

**中文**：精简版 libmpv（mpv $MPV_TAG + FFmpeg $FFMPEG_TAG + libplacebo $LIBPLACEBO_TAG，无 GPU 后端；video 含 dav1d $DAV1D_TAG；\`-net\` 包含 mbedTLS $MBEDTLS_VERSION，支持 http/https/HLS，HTTPS 使用系统信任库）。

**English**: a slim libmpv (mpv $MPV_TAG + FFmpeg $FFMPEG_TAG + libplacebo $LIBPLACEBO_TAG, no GPU backend; video adds dav1d $DAV1D_TAG; \`-net\` adds mbedTLS $MBEDTLS_VERSION for http/https/HLS using the system trust store).

\`libmmpv-<profile>-<target>[-net].(tar.gz|zip)\`，校验 / checksums: \`SHA256SUMS\`。用法见 README / usage: see the README.

| profile | linux-x86_64 | linux-arm64 | win-x86_64 | win-arm64 | android (arm64 / x86_64 / armv7 / x86) |
|---|---|---|---|---|---|
| music (audio only) | ✅ + \`-net\` | ✅ | ✅ + \`-net\` | ✅ | ✅ |
| video | ✅ | ✅ | ✅ | ✅ | ✅ |

**注意 / Notes**: 仅 Linux 本地实测；Windows、Android、GPU 硬解未测试；libass 为空桩（不渲染字幕和 OSD 文字）。Only Linux was tested locally; Windows, Android and GPU decoding are untested; libass is a stub (no subtitle / OSD text).
EOF
