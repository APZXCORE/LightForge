#!/usr/bin/env bash
# Downloads PocketAR 0.0.2 (MIT) and checks it before unpacking. Only the Android and Windows parts are kept.
set -euo pipefail
cd "$(dirname "$0")/.."; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
curl -fsSL -o "$T/p.zip" https://github.com/doublesymmetry/pocketar/releases/download/v0.0.2/pocketar-0.0.2.zip
echo "43c32931959f77fa36c48de871afd96b2f12095f7d9f50d1be33149f7a90cf4c  $T/p.zip" | sha256sum -c -
unzip -oq "$T/p.zip" -d "$T/x"; mkdir -p android-game/addons; rm -rf android-game/addons/pocketar; mv "$T/x/addons/pocketar" android-game/addons/; rm -rf android-game/addons/pocketar/bin/ios android-game/addons/pocketar/bin/macos android-game/addons/pocketar/bin/linux
