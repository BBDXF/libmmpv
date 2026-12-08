#!/usr/bin/env bash
# Usage: release-notes.sh <tag>  -> release notes (Chinese) on stdout, versions from upstream.lock
set -euo pipefail
cd "$(dirname "$0")/.."
. ./upstream.lock
TAG=${1:?tag}
cat <<EOF
## libmmpv $TAG

精简版 libmpv（mpv $MPV_TAG + FFmpeg $FFMPEG_TAG + libplacebo $LIBPLACEBO_TAG，无 GPU 后端；video 含 dav1d $DAV1D_TAG；
带 \`-net\` 的 Linux/Android 包含 mbedTLS $MBEDTLS_VERSION（Windows 用系统 Schannel），支持 http/https/HLS）。

### 包
文件名：\`libmmpv-<profile>-<target>[-net].(tar.gz|zip)\`，每个包有独立 \`.sha256\`，另有合并的 \`SHA256SUMS\`。

| profile | linux-x86_64 | linux-arm64 | win-x86_64 | win-arm64 | android-arm64 / x86_64 / armv7 / x86 |
|---|---|---|---|---|---|
| music（仅音频） | ✅ 另有 \`-net\` | ✅ | ✅ 另有 \`-net\` | ✅ | ✅ |
| video | ✅ | ✅ | ✅ | ✅ | ✅ |

### 用法
解压后：\`include/mpv/client.h\` 等头文件；Linux/Android 在 \`lib/libmpv.so*\`，Windows 在 \`bin/libmpv-2.dll\` + \`lib/\` 导入库。
\`\`\`
gcc app.c -Iinclude -Llib -lmpv -Wl,-rpath,'\$ORIGIN/lib'              # Linux
x86_64-w64-mingw32-clang app.c -Iinclude -Llib -lmpv                    # Windows（运行时放 libmpv-2.dll）
\`\`\`
导出符号只有 \`mpv_*\`。可用 CMake \`file(DOWNLOAD ... EXPECTED_HASH SHA256=...)\` 固定 URL + SHA256。

### 注意
- HTTPS 使用系统信任库（Windows: Schannel；Linux/Android: 打补丁的 mbedTLS 读系统 CA bundle）；仅 Linux 本地实测，Windows/Android 未测试。
- Android 只做了交叉编译和 ELF 检查，未在真机/模拟器上测试。
- 真实 GPU 硬解未测试（CI 无 GPU）。
- libass 为空桩：不渲染文本字幕（srt/ass/vtt）和 OSD 文字。
- music 构建只有音频，在线视频流只播音轨。
EOF
