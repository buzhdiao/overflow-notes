#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../apps/harmonyos"
: "${HARMONY_TOOLS:?Set HARMONY_TOOLS to the extracted command-line-tools directory}"
export DEVECO_SDK_HOME="$HARMONY_TOOLS/sdk"
export PATH="$HARMONY_TOOLS/bin:$PATH"

ohpm --version
hvigorw --version
ohpm install
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
hap=entry/build/default/outputs/default/entry-default-unsigned.hap
test -s "$hap"
unzip -tq "$hap"
unzip -Z1 "$hap" | grep -Fx 'ets/modules.abc'
sha256sum "$hap"
