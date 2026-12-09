#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-${ORBIS_SDK_BUNDLE_ROOT:-}}"
OPENORBIS_SDK_ROOT="${OPENORBIS_SDK_ROOT:-${OO_PS4_TOOLCHAIN:-}}"
EBOOT=""
OUT_DIR="$PROJECT_ROOT/build/output/ps4"
TITLE_ID="KODI26001"
TITLE="Kodi PS4 EGL Zink Smoke"
CONTENT_LABEL="KODIEGLZINKSMOKE"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --eboot) EBOOT="$2"; shift 2 ;;
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --title-id) TITLE_ID="$2"; shift 2 ;;
    --title) TITLE="$2"; shift 2 ;;
    *) printf 'Argument inconnu : %s\n' "$1" >&2; exit 2 ;;
  esac
done

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle orbis-sdk-v1.\n' >&2
  exit 2
fi
if [[ -z "$EBOOT" || ! -f "$EBOOT" ]]; then
  printf 'Erreur : fournissez un EBoot existant avec --eboot.\n' >&2
  exit 2
fi
if [[ ! "$TITLE_ID" =~ ^[A-Z]{4}[0-9]{5}$ ]]; then
  printf 'Erreur : TITLE_ID doit respecter le format AAAA00000.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
EBOOT="$(realpath -e -- "$EBOOT")"
if [[ -z "$OPENORBIS_SDK_ROOT" ]]; then
  printf 'Erreur : définissez OPENORBIS_SDK_ROOT (ou OO_PS4_TOOLCHAIN) vers OpenOrbis 0.5.4.\n' >&2
  exit 2
fi
OPENORBIS_SDK_ROOT="$(realpath -e -- "$OPENORBIS_SDK_ROOT")"
MODULES_DIR="$OPENORBIS_SDK_ROOT/src/modules"
RIGHTS_FILE="$OPENORBIS_SDK_ROOT/samples/hello_world/sce_sys/about/right.sprx"
verify_sdk_asset() {
  local asset="$1" expected="$2" actual
  if [[ ! -f "$asset" ]]; then
    printf 'Fichier runtime OpenOrbis absent : %s\n' "$asset" >&2
    exit 2
  fi
  actual="$(sha256sum "$asset" | cut -d ' ' -f1)"
  if [[ "$actual" != "$expected" ]]; then
    printf 'Empreinte SHA-256 inattendue pour %s : %s\n' "$asset" "$actual" >&2
    exit 2
  fi
}
verify_sdk_asset "$MODULES_DIR/libSceFios2.prx" 3f8236c5996cf8e9917b8d27706d9743f6603d89de3b9859eacbb9f466b19c01
verify_sdk_asset "$MODULES_DIR/libc.prx" 39ad53672bb0b14895f8465eb1619478ab935f5afe5dbf69c15f02cfc0a75ce6
verify_sdk_asset "$RIGHTS_FILE" e3416f9c6152276b494982baf7b65ebcd8052274ffc42f95a776318022842b64
PKGTOOL="$SCRIPT_DIR/pkgtool.sh"
CREATE_GP4="$SDK_ROOT/sdk/bin/linux/create-gp4"
for required_file in "$PKGTOOL" "$CREATE_GP4"; do
  if [[ ! -f "$required_file" ]]; then
    printf 'Élément requis absent : %s\n' "$required_file" >&2
    exit 2
  fi
done

mkdir -p "$OUT_DIR"
OUT_DIR="$(realpath -e -- "$OUT_DIR")"
PKG_PATH="$OUT_DIR/Kodi-PS4-EGL-Zink-smoke.pkg"
GP4_PATH="$OUT_DIR/Kodi-PS4-EGL-Zink-smoke.gp4"
BUILD_LOG="$OUT_DIR/Kodi-PS4-EGL-Zink-smoke-pkg-build.log"
VALIDATE_LOG="$OUT_DIR/Kodi-PS4-EGL-Zink-smoke-pkg-validate.log"
for output in "$PKG_PATH" "$GP4_PATH" "$BUILD_LOG" "$VALIDATE_LOG"; do
  if [[ -e "$output" ]]; then
    printf 'Refus d’écraser un fichier existant : %s\n' "$output" >&2
    exit 1
  fi
done

STAGE="$(mktemp -d "$OUT_DIR/.orbis-egl-zink-smoke.XXXXXX")"
cleanup() { rm -rf -- "$STAGE"; }
trap cleanup EXIT
mkdir -p "$STAGE/sce_sys" "$STAGE/sce_module"
cp -- "$EBOOT" "$STAGE/eboot.bin"
cp -- "$MODULES_DIR/libSceFios2.prx" "$STAGE/sce_module/libSceFios2.prx"
cp -- "$MODULES_DIR/libc.prx" "$STAGE/sce_module/libc.prx"
mkdir -p "$STAGE/sce_sys/about"
cp -- "$RIGHTS_FILE" "$STAGE/sce_sys/about/right.sprx"

SFO="$STAGE/sce_sys/param.sfo"
"$PKGTOOL" sfo_new "$SFO" >/dev/null
sfo_set() { "$PKGTOOL" sfo_setentry "$SFO" "$1" --type "$2" --maxsize "$3" --value "$4" >/dev/null; }
sfo_set APP_TYPE Integer 4 1
sfo_set APP_VER Utf8 8 01.00
sfo_set ATTRIBUTE Integer 4 0
sfo_set CATEGORY Utf8 4 gd
sfo_set CONTENT_ID Utf8 48 "IV0000-${TITLE_ID}_00-${CONTENT_LABEL}"
sfo_set DOWNLOAD_DATA_SIZE Integer 4 0
sfo_set SYSTEM_VER Integer 4 0
sfo_set TITLE Utf8 128 "$TITLE"
sfo_set TITLE_ID Utf8 12 "$TITLE_ID"
sfo_set VERSION Utf8 8 01.00

CONTENT_ID="IV0000-${TITLE_ID}_00-${CONTENT_LABEL}"
if ! (
  cd "$STAGE"
  "$CREATE_GP4" -out pkg.gp4 --content-id="$CONTENT_ID" --files "eboot.bin sce_sys/param.sfo sce_sys/about/right.sprx sce_module/libSceFios2.prx sce_module/libc.prx" >/dev/null &&
    "$PKGTOOL" pkg_build pkg.gp4 . > pkg-build.log 2>&1
); then
  if [[ -f "$STAGE/pkg-build.log" ]]; then
    cp -- "$STAGE/pkg-build.log" "$BUILD_LOG"
    cat "$STAGE/pkg-build.log" >&2
  fi
  exit 1
fi
PKG_SOURCE="$STAGE/$CONTENT_ID.pkg"
if [[ ! -f "$PKG_SOURCE" ]]; then
  if [[ -f "$STAGE/pkg-build.log" ]]; then cp -- "$STAGE/pkg-build.log" "$BUILD_LOG"; cat "$STAGE/pkg-build.log" >&2; fi
  printf 'PkgTool n’a pas produit le PKG attendu.\n' >&2
  exit 1
fi
cp -- "$STAGE/pkg.gp4" "$GP4_PATH"
cp -- "$STAGE/pkg-build.log" "$BUILD_LOG"
if ! "$PKGTOOL" pkg_validate "$PKG_SOURCE" > "$VALIDATE_LOG" 2>&1; then
  cat "$VALIDATE_LOG" >&2
  exit 1
fi
mv -- "$PKG_SOURCE" "$PKG_PATH"
printf 'PKG créé et validé : %s\n' "$PKG_PATH"
printf 'Taille : %s octets\n' "$(stat -c %s "$PKG_PATH")"
printf 'GP4 : %s\n' "$GP4_PATH"
printf 'Journaux : %s et %s\n' "$BUILD_LOG" "$VALIDATE_LOG"
printf 'Titre : %s (%s)\n' "$TITLE" "$TITLE_ID"
printf 'Validation réelle sur PS4 : en attente du propriétaire.\n'
