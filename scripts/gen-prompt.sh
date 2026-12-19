#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Packages/FlintKit"
OPENUI_UPDATE_SPEC=1 swift test --filter flintLibrarySpec
tools="$(mktemp -d)"
trap 'rm -rf "$tools"' EXIT
npm install --prefix "$tools" --ignore-scripts --no-audit --no-fund --silent @openuidev/lang-core@1.3.1
NODE_PATH="$tools/node_modules" node ../../scripts/gen-prompt.cjs
