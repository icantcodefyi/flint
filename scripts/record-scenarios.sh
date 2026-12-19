#!/bin/bash
# Optional argument: dinner, split, movie or airport. Explicit opt-in to live API charges.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  ""|dinner|split|movie|airport) ;;
  *) echo "Choose dinner, split, movie or airport." >&2; exit 1 ;;
esac
scripts/gen-prompt.sh
cd Packages/FlintKit
FLINT_SCENARIO="${1:-}" FLINT_RECORD=1 swift test --filter recordScenarios
