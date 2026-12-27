#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir="${1:-$PWD/.build/notebook-check}"
mkdir -p "$dir"
clang -O2 -c Sources/WesSampler/WesSampler.c -o "$dir/sampler.o"
sources=()
for file in Sources/Wes/*.swift; do
    if [[ "$file" != Sources/Wes/App.swift ]]; then sources+=("$file"); fi
done
swiftc -import-objc-header Sources/WesSampler/include/WesSampler.h "$dir/sampler.o" -parse-as-library -swift-version 5 Sources/MusicCore/*.swift "${sources[@]}" Tools/CheckNotes.swift -o "$dir/CheckNotes"
"$dir/CheckNotes" "$dir" "${2:-$PWD/Resources/WesLogo.png}"
