#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
mkdir -p "$HOME/Applications"
if pgrep -x Sideband >/dev/null; then
  echo "Quit Sideband before installing an update." >&2
  exit 1
fi
ditto dist/Sideband.app "$HOME/Applications/Sideband.app"
open "$HOME/Applications/Sideband.app"
echo "Installed $HOME/Applications/Sideband.app"
