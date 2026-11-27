#!/usr/bin/env bash
# E-Books host setup — checks or fetches everything the build needs.
#
#   bash tools/setup.sh                     # installs under $HOME
#   FLUTTER_DIR=/opt/f ANDROID_HOME=/opt/s bash tools/setup.sh
#
# Idempotent: re-running verifies what is already present and only fills
# what is missing. No root needed (JDK install requires root and is only
# attempted when already running as root).
#
# Pins are identical to docker/Dockerfile; models are SHA256-pinned by
# tools/model_pipeline.py. When this exits cleanly:
#
#   flutter build apk --debug
set -euo pipefail
cd "$(dirname "$0")/.."

# ---- pins -----------------------------------------------------------------
FLUTTER_WANT="3.50.1"
FLUTTER_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.1-stable.tar.xz"
FLUTTER_SHA256="4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678"
CLT_URL="https://dl.google.com/android/repository/commandlinetools-linux-16111833_latest.zip"
CLT_SHA1="e025545c62a8e64c7559119566a569fb1dec5f60"   # only hash Google publishes for this
CLT_SIZE="181052239"
SDK_PKGS=("platforms;android-37" "build-tools;36.0.0" "platform-tools")

FLUTTER_DIR="${FLUTTER_DIR:-$HOME/flutter}"
ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
PYTHON="${PYTHON:-python3}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

say() { printf '\n== %s\n' "$1"; }
ok()  { printf '  ok:   %s\n' "$1"; }
fix() { printf '  setup: %s\n' "$1"; }

# ---- 1. JDK 21 -------------------------------------------------------------
say "1/5 JDK 21"
JAVA_MAJOR=""
if command -v java >/dev/null 2>&1; then
  JAVA_MAJOR=$(java -version 2>&1 | head -1 | sed -nE 's/.*"([0-9]+)(\.[0-9]+)*".*/\1/p')
fi
if [ -n "$JAVA_MAJOR" ] && [ "$JAVA_MAJOR" -ge 21 ]; then
  ok "$(java -version 2>&1 | head -1)"
elif [ "$(id -u)" = 0 ]; then
  fix "installing OpenJDK 21 via package manager"
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq && apt-get install -y -qq openjdk-21-jdk-headless
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y -q java-21-openjdk-headless
  else
    echo "ERROR: no supported package manager found; install a JDK 21 manually" >&2
    exit 1
  fi
else
  echo "ERROR: JDK 21 not found (have: ${JAVA_MAJOR:-none})." >&2
  echo "       Install OpenJDK 21 (e.g. sudo apt-get install openjdk-21-jdk-headless)" >&2
  echo "       and re-run." >&2
  exit 1
fi

# ---- 2. Flutter ------------------------------------------------------------
say "2/5 Flutter $FLUTTER_WANT"
HAVE_FLUTTER=0
if [ -x "$FLUTTER_DIR/bin/flutter" ]; then
  GOT=$("$FLUTTER_DIR/bin/flutter" --version 2>/dev/null | head -1 \
        | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)
  if [ "$GOT" = "$FLUTTER_WANT" ]; then
    ok "Flutter $GOT at $FLUTTER_DIR"
    HAVE_FLUTTER=1
  else
    fix "Flutter at $FLUTTER_DIR is $GOT, want $FLUTTER_WANT — downloading"
  fi
else
  fix "not found — downloading pinned release"
fi
if [ "$HAVE_FLUTTER" = 0 ]; then
  curl -fsSL -o "$TMP/flutter.tar.xz" "$FLUTTER_URL"
  echo "$FLUTTER_SHA256 $TMP/flutter.tar.xz" | sha256sum -c -
  [ -e "$FLUTTER_DIR" ] && mv "$FLUTTER_DIR" "$FLUTTER_DIR.old-$(date +%s)"
  tar xJf "$TMP/flutter.tar.xz" -C "$TMP"
  mv "$TMP/flutter" "$FLUTTER_DIR"
  git config --global --add safe.directory "$FLUTTER_DIR" || true
  ok "installed Flutter $FLUTTER_WANT at $FLUTTER_DIR"
fi
export PATH="$FLUTTER_DIR/bin:$PATH"

# ---- 3. Android SDK --------------------------------------------------------
say "3/5 Android SDK (${SDK_PKGS[*]})"
SDKM="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"

install_pinned_tools() {
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  curl -fsSL -o "$TMP/clt.zip" "$CLT_URL"
  echo "$CLT_SHA1 $TMP/clt.zip" | sha1sum -c -
  [ "$(stat -c%s "$TMP/clt.zip")" = "$CLT_SIZE" ] \
    || { echo "ERROR: cmdline-tools size mismatch (want $CLT_SIZE)" >&2; exit 1; }
  unzip -q "$TMP/clt.zip" -d "$ANDROID_HOME/cmdline-tools"
  # top-level folder varies by build (old: cmdline-tools/, new: tools/)
  for d in tools cmdline-tools; do
    if [ -d "$ANDROID_HOME/cmdline-tools/$d/bin" ]; then
      [ -e "$ANDROID_HOME/cmdline-tools/latest" ] \
        && mv "$ANDROID_HOME/cmdline-tools/latest" "$ANDROID_HOME/cmdline-tools/old-$(date +%s)"
      mv "$ANDROID_HOME/cmdline-tools/$d" "$ANDROID_HOME/cmdline-tools/latest"
      return
    fi
  done
  echo "ERROR: unexpected cmdline-tools zip layout (no bin/ found)" >&2
  unzip -l "$TMP/clt.zip" | head -5 >&2
  exit 1
}

pkg_present() {
  case "$1" in
    "platforms;android-37")
      ls "$ANDROID_HOME"/platforms 2>/dev/null | grep -qE '^android-37(\.[0-9]+)?$' ;;
    "build-tools;36.0.0")
      [ -d "$ANDROID_HOME/build-tools/36.0.0" ] ;;
    "platform-tools")
      [ -x "$ANDROID_HOME/platform-tools/adb" ] ;;
  esac
}

TOOLS_PINNED=0
if [ -x "$SDKM" ]; then
  ok "cmdline-tools at $ANDROID_HOME"
else
  fix "fetching pinned cmdline-tools"
  install_pinned_tools
  TOOLS_PINNED=1
  ok "cmdline-tools installed at $ANDROID_HOME"
fi
# pipefail + `yes |` would trip on SIGPIPE; licenses are best-effort here.
set +o pipefail
yes | "$SDKM" --licenses >/dev/null 2>&1 || true
set -o pipefail

# sdkmanager exits 0 even when a package is not found (it only warns), so
# verify on disk. If the installed tools predate the v4 repo metadata they
# cannot see the new packages — replace with the pinned version and retry.
fetch_sdk() { "$SDKM" "${SDK_PKGS[@]}" > "$TMP/sdk.log" 2>&1 || true; }
fetch_sdk
missing=()
for p in "${SDK_PKGS[@]}"; do pkg_present "$p" || missing+=("$p"); done
if [ "${#missing[@]}" -gt 0 ] && [ "$TOOLS_PINNED" = 0 ]; then
  fix "existing cmdline-tools cannot see: ${missing[*]} — replacing with pinned version and retrying"
  mv "$SDKM" "$ANDROID_HOME/cmdline-tools/old-$(date +%s)"
  install_pinned_tools
  TOOLS_PINNED=1
  fetch_sdk
  missing=()
  for p in "${SDK_PKGS[@]}"; do pkg_present "$p" || missing+=("$p"); done
fi
if [ "${#missing[@]}" -gt 0 ]; then
  echo "ERROR: SDK packages missing: ${missing[*]}" >&2
  tail -10 "$TMP/sdk.log" >&2
  exit 1
fi
ok "SDK packages present on disk"

# ---- 4. Python venv --------------------------------------------------------
say "4/5 Python venv (model tooling)"
if [ -x ".venv/bin/python" ]; then
  ok ".venv present"
else
  fix "creating .venv with $PYTHON"
  "$PYTHON" -m venv .venv
fi
.venv/bin/pip install -q -r tools/requirements.txt
ok "pinned deps installed (tools/requirements.txt)"

# ---- 5. Models + Dart deps --------------------------------------------------
say "5/5 Models + Dart deps"
if [ -f models/raw/tiny-voca/onnx/model.onnx ] \
   && [ -f models/processed/tiny-voca-int8.onnx ]; then
  ok "model tree present (raw + int8 app asset)"
else
  fix "fetching SHA256-pinned models + quantizing int8"
  .venv/bin/python tools/model_pipeline.py
  .venv/bin/python tools/quantize.py
fi
flutter pub get

echo
echo "setup complete. build with:  flutter build apk --debug"
