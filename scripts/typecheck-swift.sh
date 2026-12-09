#!/usr/bin/env bash
set -euo pipefail

sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
architecture=$(uname -m)
sources=()
while IFS= read -r -d '' source; do
  sources+=("$source")
done < <(find ios/LevyFitness -type f -name '*.swift' -print0)

xcrun --sdk iphonesimulator swiftc \
  -typecheck \
  -parse-as-library \
  -warnings-as-errors \
  -module-name LevyFitness \
  -swift-version 6 \
  -D DEBUG \
  -sdk "$sdk" \
  -target "${architecture}-apple-ios17.0-simulator" \
  "${sources[@]}"
