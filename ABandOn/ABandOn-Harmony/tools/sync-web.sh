#!/bin/bash
# 同步共用网页资源。鸿蒙 index.html 含有应用市场发行配置，请手工合并界面改动。
# 用法：把 ABandOn-iPad 和 ABandOn-Harmony 放在同一目录下，然后  bash ABandOn-Harmony/tools/sync-web.sh
set -e
cd "$(dirname "$0")/../.."
SRC="ABandOn-iPad/ABandOn.swiftpm/web"
DST="ABandOn-Harmony/entry/src/main/resources/rawfile"
[ -d "$SRC" ] || { echo "找不到 $SRC"; exit 1; }
mkdir -p "$DST/alphatab" "$DST/vendor"
cp -R "$SRC/alphatab"/. "$DST/alphatab"/
cp -R "$SRC/vendor"/. "$DST/vendor"/
echo "已同步：$SRC → $DST"
