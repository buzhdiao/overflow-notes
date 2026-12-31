#!/usr/bin/env bash
# Fetch the pinned Linux CLI in parallel. The workflow verifies the complete ZIP before extraction.
set -euo pipefail
catalog=https://raw.githubusercontent.com/hhtczengjing/ohos_command_line_tools/3e7426d2b9dc3e66dc4c2165bd46ce43e8db95cf/versions/6.1.1.460.json
url=$(curl -fsSL --retry 3 "$catalog" | jq -er '.platforms["linux-x64"].downloadUrl')
[[ "$url" == https://contentcenter-vali-drcn.dbankcdn.cn/*/commandline-tools-linux-x64-6.1.1.460.zip\?* ]]

parts=$(mktemp -d)
trap 'rm -rf "$parts"' EXIT
size=2141685447
chunk=$((64 * 1024 * 1024))
export url parts size chunk
seq 0 $(((size - 1) / chunk)) | xargs -P 8 -n 1 bash -euc '
  start=$(($1 * chunk))
  end=$((start + chunk - 1))
  if ((end >= size)); then end=$((size - 1)); fi
  file=$(printf "%s/%03d" "$parts" "$1")
  curl -fsSL --proto "=https" --retry 4 --connect-timeout 30 --speed-limit 1024 --speed-time 60 \
    --range "$start-$end" --max-filesize "$chunk" -o "$file" "$url"
  test "$(stat -c %s "$file")" -eq "$((end - start + 1))"
  echo "Downloaded part $1"
' _
cat "$parts"/* > harmony.zip
