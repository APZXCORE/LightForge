#!/usr/bin/env bash
# Builds LIGHTFORGE HOST for Windows: installer, MSI, portable folder and the standalone server.
# Needs Node.js, Rust and the Visual Studio C++ Build Tools. Keep the project in a short folder.
set -euo pipefail
cd "$(dirname "$0")/.."; ROOT="$PWD"; JOBS="${JOBS:-2}"; TARGET="${CARGO_TARGET_DIR:-$ROOT/target}"; export CARGO_TARGET_DIR="$TARGET" CARGO_BUILD_JOBS="$JOBS"
cargo build --release -p lightforge-server
python scripts/scrub_paths.py "$TARGET/release/lightforge-server.exe"
mkdir -p host-desktop/src-tauri/binaries release
cp "$TARGET/release/lightforge-server.exe" host-desktop/src-tauri/binaries/lightforge-server-x86_64-pc-windows-msvc.exe
cp "$TARGET/release/lightforge-server.exe" release/LIGHTFORGE-Server.exe
( cd host-desktop; [ -d node_modules ] || npm ci --no-fund --no-audit; npx --no-install tauri build --no-bundle; python ../scripts/scrub_paths.py "$TARGET/release/lightforge-host.exe"; npx --no-install tauri bundle )
cp "$TARGET"/release/bundle/nsis/*-setup.exe release/LIGHTFORGE-Host-Setup.exe
cp "$TARGET"/release/bundle/msi/*.msi release/LIGHTFORGE-Host.msi
# Portable: portable.txt makes the app keep its data beside itself.
P=release/LIGHTFORGE-Host-Portable; rm -rf "$P"; mkdir -p "$P"
cp "$TARGET/release/lightforge-host.exe" "$P/LIGHTFORGE Host.exe"; cp "$TARGET/release/lightforge-server.exe" LICENSE THIRD_PARTY.md "$P/"
echo "Keep this file here to store settings in this folder. Delete it to use your Windows profile." > "$P/portable.txt"
ls -l release
