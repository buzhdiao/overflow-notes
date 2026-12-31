#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../apps/harmonyos"

if [[ -n "${HARMONY_TOOLS:-}" ]]; then
  export DEVECO_SDK_HOME="$HARMONY_TOOLS/sdk"
  export PATH="$HARMONY_TOOLS/bin:$PATH"
fi

builder="${HVIGORW:-hvigorw}"
if [[ -z "${HVIGORW:-}" && -x ./hvigorw ]]; then builder=./hvigorw; fi
missing=0
for tool in ohpm "$builder"; do
  if ! command -v "$tool" >/dev/null; then
    printf '缺少构建工具 %s，请配置 DevEco 命令行工具。\n' "$tool" >&2
    missing=1
  fi
done
if [[ "$missing" -ne 0 ]]; then exit 127; fi
ohpm install
"$builder" --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap "$@"
