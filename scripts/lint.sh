#!/usr/bin/env bash
# Local lint: luacheck on the addon and tests (embedded libs excluded by .luacheckrc).
# On Windows without luafilesystem, uses scripts/lfs_shim (copied from Tradebook).
set -euo pipefail
cd "$(dirname "$0")/.."
files=$(find Core UI tests -name '*.lua' | sort)
LUACHECK=${LUACHECK:-luacheck}
if ! command -v "$LUACHECK" >/dev/null 2>&1; then
    LUACHECK="$HOME/.luarocks/bin/luacheck.bat"
    export LUA_PATH="$(pwd -W 2>/dev/null || pwd)/scripts/lfs_shim/?.lua;${LUA_PATH:-;}"
fi
"$LUACHECK" --no-cache $files "$@"
