#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

SIGN_ID="-"
UNIVERSAL=false
WEBADDRESS=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sign-id)
      SIGN_ID="$2"
      shift 2
      ;;
    --universal)
      UNIVERSAL=true
      shift
      ;;
    --webaddress)
      WEBADDRESS="$2"
      shift 2
      ;;
    *)
      echo "Unknown arg: $1" >&2
      exit 1
      ;;
  esac
done

echo "==> Running golden test suite (including crypto collision check)..."
swift run --disable-sandbox goldens

STAGE_DIR="$ROOT_DIR/dist/OmniConverter.workflow"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/triggers"

if [[ "$UNIVERSAL" == "true" ]]; then
  echo "==> Building universal release binary (arm64 + x86_64)..."
  swift build --disable-sandbox -c release --arch arm64 --arch x86_64 --product alfred-omni
  BIN_PATH="$(swift build --disable-sandbox -c release --arch arm64 --arch x86_64 --show-bin-path)/alfred-omni"
else
  echo "==> Building release binary..."
  swift build --disable-sandbox -c release --product alfred-omni
  BIN_PATH="$(swift build --disable-sandbox -c release --show-bin-path)/alfred-omni"
fi

cp "$BIN_PATH" "$STAGE_DIR/alfred-omni"
chmod +x "$STAGE_DIR/alfred-omni"

echo "==> Signing binary ($SIGN_ID)..."
if [[ "$SIGN_ID" == "-" ]]; then
  codesign --force --sign - "$STAGE_DIR/alfred-omni"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$STAGE_DIR/alfred-omni"
fi

echo "==> Creating zero-shell External Script trigger symlinks..."
TRIGGERS=(
  p_0 p_1 p_2 p_3 p_4 p_5 p_6 p_7 p_8 p_9
  p_dot p_minus p_usd p_eur p_gbp p_jpy
  mode_auto mode_units mode_currency mode_time mode_vat mode_status mode_omni_action
)
for t in "${TRIGGERS[@]}"; do
  ln -s "../alfred-omni" "$STAGE_DIR/triggers/$t"
done

echo "==> Copying bundled lexicons and assets..."
cp -R "$ROOT_DIR/Resources/lexicon" "$STAGE_DIR/lexicon"

if [[ -d "$ROOT_DIR/Resources/flags" ]]; then
  mkdir -p "$STAGE_DIR/images/flags"
  cp -R "$ROOT_DIR/Resources/flags/"* "$STAGE_DIR/images/flags/"
fi

if [[ -d "$ROOT_DIR/Resources/crypto" ]]; then
  mkdir -p "$STAGE_DIR/images/crypto"
  cp -R "$ROOT_DIR/Resources/crypto/"* "$STAGE_DIR/images/crypto/"
fi

if [[ -d "$ROOT_DIR/Resources/domains" ]]; then
  mkdir -p "$STAGE_DIR/images/domains"
  cp -R "$ROOT_DIR/Resources/domains/"* "$STAGE_DIR/images/domains/"
fi

if [[ -f "$ROOT_DIR/Resources/icon.png" ]]; then
  cp "$ROOT_DIR/Resources/icon.png" "$STAGE_DIR/icon.png"
fi

echo "==> Verifying icon parity (flags, crypto, domains)..."
swift run --disable-sandbox goldens --verify-icons "$STAGE_DIR/images"

echo "==> Generating Alfred 5 & 6 info.plist..."
if [[ ! -x "$ROOT_DIR/.venv/bin/python" ]]; then
  python3 -m venv "$ROOT_DIR/.venv"
fi
"$ROOT_DIR/.venv/bin/python" "$ROOT_DIR/scripts/generate_plist.py" "$STAGE_DIR/info.plist" "$WEBADDRESS"

OUT_ZIP="$ROOT_DIR/dist/OmniConverter.alfredworkflow"
rm -f "$OUT_ZIP"
# -y preserves symlinks so the 23 zero-shell triggers add ~0 bytes instead of duplicating the binary!
(cd "$STAGE_DIR" && zip -y -q -r "$OUT_ZIP" .)

echo "==> Built: $OUT_ZIP"
ls -lh "$OUT_ZIP" "$STAGE_DIR/alfred-omni"
