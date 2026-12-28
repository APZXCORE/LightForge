#!/usr/bin/env bash
# Builds the LIGHTFORGE APK into release/. For a release build, set GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and
# _PASSWORD to your own key. Keep that key private and backed up: updates must be signed with the same one.
# Needs: GODOT (Godot 4.7.2 with Android export templates), ANDROID_HOME (SDK with an NDK), JAVA_HOME (17 or 21), Rust.
# Windows: keep the project in a short folder, or map one with `subst`; Gradle fails on very long paths.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT:?Set GODOT to the Godot 4.7.2 program}" "${ANDROID_HOME:?Set ANDROID_HOME to your Android SDK}" "${JAVA_HOME:?Set JAVA_HOME to a JDK}"
JOBS="${JOBS:-2}"; TARGET="${CARGO_TARGET_DIR:-target}"; export CARGO_TARGET_DIR="$TARGET"
ADDON=android-game/addons
[ -d "$ADDON/pocketar" ] || bash scripts/fetch-pocketar.sh

echo "== Offline practice engine"
NDK="${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* | sort -V | tail -1)}"; BIN="$(ls -d "$NDK"/toolchains/llvm/prebuilt/*/bin)"; X=""; case "$BIN" in *windows*) X=.cmd;; esac
rustup target add aarch64-linux-android >/dev/null 2>&1
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$BIN/aarch64-linux-android29-clang$X" CC_aarch64_linux_android="$BIN/aarch64-linux-android29-clang$X" AR_aarch64_linux_android="$BIN/llvm-ar" CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384"
# One linker thread: the NDK linker can freeze for good on Windows when it uses several.
cargo rustc -j "$JOBS" --release -p lightforge-offline-practice --target aarch64-linux-android -- -C link-arg=-Wl,--threads=1
OUT="$ADDON/lightforge_practice"; mkdir -p "$OUT/bin/android" "$OUT/bin/windows"
cp "$TARGET/aarch64-linux-android/release/liblightforge_offline_practice.so" "$OUT/bin/android/"
python scripts/scrub_paths.py "$OUT/bin/android/liblightforge_offline_practice.so"
# The desktop copy only serves testing from the Godot editor, so it is optional.
if [ "${OS:-}" = Windows_NT ] && [ "${DESKTOP:-0}" = 1 ]; then cargo build -j "$JOBS" -p lightforge-offline-practice; cp "$TARGET/debug/lightforge_offline_practice.dll" "$OUT/bin/windows/"; fi
cat > "$OUT/practice.gdextension" <<'G'
[configuration]
entry_symbol = "gdext_rust_init"
compatibility_minimum = 4.2
reloadable = false

[libraries]
windows.x86_64 = "res://addons/lightforge_practice/bin/windows/lightforge_offline_practice.dll"
android.arm64 = "res://addons/lightforge_practice/bin/android/liblightforge_offline_practice.so"
G
if [ "${1:-}" = engine ]; then exit 0; fi

echo "== APK"
mkdir -p release
"$GODOT" --headless --path android-game --import >/dev/null 2>&1 || true
if [ ! -f android-game/android/build/build.gradle ]; then
  T="$("$GODOT" --headless --version | tr -d '\r' | cut -d. -f1-4)"; SRC="${GODOT_TEMPLATES:?Set GODOT_TEMPLATES to the folder holding android_source.zip}/android_source.zip"
  mkdir -p android-game/android/build; unzip -oq "$SRC" -d android-game/android/build; echo "$T" > android-game/android/.build_version; touch android-game/android/build/.gdignore
fi
# Lint is a style check that needs extra downloads; it does not affect the APK.
grep -q checkReleaseBuilds android-game/android/build/build.gradle || sed -i '0,/^android {/s//android {\n    lint { checkReleaseBuilds false }/' android-game/android/build/build.gradle
if [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then KIND=release; OUTFILE=LIGHTFORGE-Android.apk; else KIND=debug; OUTFILE=LIGHTFORGE-Android-debug.apk; fi
"$GODOT" --headless --path android-game "--export-$KIND" Android "../release/$OUTFILE" </dev/null
ls -l "release/$OUTFILE"
