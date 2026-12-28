#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift test --build-system native -c release
swift build --build-system native -c release
bin="$(swift build --build-system native -c release --show-bin-path)"
"$bin/Wes" --standards-check
bash Tools/CheckNotes.sh
