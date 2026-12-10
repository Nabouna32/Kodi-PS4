#!/usr/bin/env bash
set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/host-tools-env.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
LOCK_FILE="${PROJECT_ROOT}/toolchain/orbis-sdk-v1.lock"
WORK_DIR="${PROJECT_ROOT}/build/orbis-sdk-inspection"
ARCHIVE_PATH="${WORK_DIR}/orbis-sdk-v1.tar.gz"
INVENTORY_PATH="${WORK_DIR}/inventory.txt"
SDK_ROOT_PATH="${WORK_DIR}/sdk-root.txt"

lock_value() {
  local key="$1"
  awk -F= -v key="$key" '
    $1 == key {
      count++
      value = substr($0, index($0, "=") + 1)
    }
    END {
      if (count != 1 || value == "") exit 1
      print value
    }
  ' "$LOCK_FILE"
}

for key in bundle release archive sha256 openorbis_prx_libSceFios2_sha256 openorbis_prx_libc_sha256 openorbis_right_sprx_sha256; do
  if ! lock_value "$key" >/dev/null; then
    printf 'Erreur : clé absente, vide ou dupliquée dans %s : %s\n' "$LOCK_FILE" "$key" >&2
    exit 1
  fi
done

BUNDLE="$(lock_value bundle)"
RELEASE_URL="$(lock_value release)"
ARCHIVE="$(lock_value archive)"
EXPECTED_SHA256="$(lock_value sha256)"

if [[ "$BUNDLE" != "orbis-sdk-v1" ]]; then
  printf 'Erreur : bundle inattendu dans le lock : %s\n' "$BUNDLE" >&2
  exit 1
fi
if [[ ! "$EXPECTED_SHA256" =~ ^[[:xdigit:]]{64}$ ]]; then
  printf 'Erreur : SHA-256 invalide dans le lock.\n' >&2
  exit 1
fi
case "$RELEASE_URL" in
  https://github.com/orbis-ports/orbis-porting-kit/releases/tag/*) ;;
  *) printf 'Erreur : URL de release non autorisée : %s\n' "$RELEASE_URL" >&2; exit 1 ;;
esac
if [[ "$ARCHIVE" != "orbis-sdk-v1.tar.gz" ]]; then
  printf "Erreur : nom d'archive inattendu : %s\\n" "$ARCHIVE" >&2
  exit 1
fi

RELEASE_TAG="${RELEASE_URL##*/}"
RELEASE_BASE="${RELEASE_URL%/releases/tag/*}"
DOWNLOAD_URL="${RELEASE_BASE}/releases/download/${RELEASE_TAG}/${ARCHIVE}"
mkdir -p "$WORK_DIR"
rm -f -- "$ARCHIVE_PATH" "$INVENTORY_PATH" "$SDK_ROOT_PATH"

printf 'Bundle : %s\nRelease : %s\nArchive : %s\n' "$BUNDLE" "$RELEASE_URL" "$ARCHIVE"
curl --fail --location --retry 3 --retry-all-errors "$DOWNLOAD_URL" --output "$ARCHIVE_PATH"

ACTUAL_SHA256="$(sha256sum "$ARCHIVE_PATH" | awk '{print $1}')"
printf 'SHA-256 attendu : %s\nSHA-256 obtenu : %s\n' "$EXPECTED_SHA256" "$ACTUAL_SHA256"
if [[ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]]; then
  printf "Erreur : empreinte de l'archive incorrecte.\\n" >&2
  exit 1
fi

if ! tar -tzf "$ARCHIVE_PATH" > "$WORK_DIR/archive-files.txt"; then
  printf 'Erreur : archive tar.gz illisible.\n' >&2
  exit 1
fi
if grep -Eq '(^/|(^|/)\.\.(/|$))' "$WORK_DIR/archive-files.txt"; then
  printf "Erreur : chemin dangereux détecté dans l'archive.\\n" >&2
  exit 1
fi

if [[ "${ORBIS_SDK_KEEP_EXTRACTED:-0}" == "1" ]]; then
  EXTRACT_DIR="${WORK_DIR}/orbis-sdk-v1"
  rm -rf -- "$EXTRACT_DIR"
  mkdir -p "$EXTRACT_DIR"
  cleanup() { :; }
else
  EXTRACT_DIR="$(mktemp -d "$WORK_DIR/extracted.XXXXXX")"
  cleanup() { rm -rf -- "$EXTRACT_DIR"; }
fi
trap cleanup EXIT
tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_DIR"

mapfile -t VERIFY_SCRIPTS < <(find "$EXTRACT_DIR" -maxdepth 4 -type f -name verify.sh -print)
if [[ "${#VERIFY_SCRIPTS[@]}" -ne 1 ]]; then
  printf 'Erreur : un seul verify.sh était attendu, trouvé : %s\n' "${#VERIFY_SCRIPTS[@]}" >&2
  printf '%s\n' "${VERIFY_SCRIPTS[@]}" >&2
  exit 1
fi
SDK_ROOT="$(dirname -- "${VERIFY_SCRIPTS[0]}")"
printf '%s\n' "$SDK_ROOT" > "$SDK_ROOT_PATH"
printf 'Racine SDK : %s\n' "$SDK_ROOT"
(
  cd "$SDK_ROOT"
  bash ./verify.sh "$SDK_ROOT"
)

{
  printf 'Bundle: %s\nRelease: %s\nArchive SHA-256: %s\n' "$BUNDLE" "$RELEASE_URL" "$ACTUAL_SHA256"
  printf "\\n=== Inventaire de l'archive ===\\n"
  cat "$WORK_DIR/archive-files.txt"
  printf '\n=== Modules runtime ===\n'
} > "$INVENTORY_PATH"

check_runtime_module() {
  local filename="$1"
  local expected="$2"
  local -a candidates=()
  local candidate actual matches=0

  mapfile -t candidates < <(find "$SDK_ROOT" -type f -name "$filename" -print | sort)
  if [[ "${#candidates[@]}" -eq 0 ]]; then
    printf 'ABSENT : %s\n' "$filename" | tee -a "$INVENTORY_PATH"
    return 0
  fi

  for candidate in "${candidates[@]}"; do
    actual="$(sha256sum "$candidate" | awk '{print $1}')"
    printf 'TROUVÉ : %s | SHA-256=%s\n' "${candidate#"$SDK_ROOT"/}" "$actual" | tee -a "$INVENTORY_PATH"
    if [[ "$actual" == "$expected" ]]; then
      ((matches += 1))
    fi
  done

  if [[ "$matches" -ne 1 ]]; then
    printf "Erreur : %s correspond à %s fichier(s) portant l'empreinte attendue ; un seul était attendu.\\n" "$filename" "$matches" >&2
    return 1
  fi
  printf 'VALIDÉ : %s\n' "$filename" | tee -a "$INVENTORY_PATH"
}

check_runtime_module "libSceFios2.prx" "$(lock_value openorbis_prx_libSceFios2_sha256)"
check_runtime_module "libc.prx" "$(lock_value openorbis_prx_libc_sha256)"
check_runtime_module "right.sprx" "$(lock_value openorbis_right_sprx_sha256)"

printf '\nInventaire écrit : %s\n' "$INVENTORY_PATH"
