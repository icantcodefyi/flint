#!/bin/bash
# Optional argument: dinner, split, rain or movie. Explicit opt-in to live API charges.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  ""|dinner|split|rain|movie) ;;
  *) echo "Choose dinner, split, rain or movie." >&2; exit 1 ;;
esac
scripts/gen-prompt.sh
cd Packages/FlintKit
FLINT_SCENARIO="${1:-}" FLINT_RECORD=1 swift test --filter recordScenarios
