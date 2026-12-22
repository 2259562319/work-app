#!/usr/bin/env bash
# 仓库里只放引导脚本：正文页面和真正的 build.sh 放在 CDN 上（仓库不适合存几 MB 的页面）。
# CI 或手动构建时先拉最新源码，再交给真正的 build.sh，行为与本地构建一致。
set -e
SRC_INDEX="${SRC_INDEX:-https://aka.doubaocdn.com/s/8VGok40sXD}"
SRC_BUILD="${SRC_BUILD:-https://aka.doubaocdn.com/s/TI0ERbaq6K}"
cd "$(dirname "$0")"
if [ "${SKIP_FETCH:-0}" != "1" ]; then
  echo "fetch sources..."
  curl -fsSL "$SRC_INDEX" -o index.html
  curl -fsSL "$SRC_BUILD" -o build.real.sh
  chmod +x build.real.sh
fi
exec bash ./build.real.sh "$@"
