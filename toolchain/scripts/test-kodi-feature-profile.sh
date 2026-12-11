#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIGURE_SCRIPT="$PROJECT_ROOT/toolchain/scripts/configure-kodi.sh"
BASE_REF="${1:-origin/main}"

if [[ ! -f "$CONFIGURE_SCRIPT" ]]; then
  printf 'Erreur : script de configuration Kodi absent : %s\n' "$CONFIGURE_SCRIPT" >&2
  exit 1
fi
if ! git -C "$PROJECT_ROOT" rev-parse --verify "${BASE_REF}^{commit}" >/dev/null 2>&1; then
  printf 'Erreur : référence Git de base indisponible : %s\n' "$BASE_REF" >&2
  exit 1
fi

assert_lf_file() {
  local file="$1"
  if LC_ALL=C grep -q $'\r' "$file"; then
    printf 'Erreur : fichier de contrôle en CRLF ; LF requis : %s\n' "$file" >&2
    exit 1
  fi
}

for lock_file in "$PROJECT_ROOT"/toolchain/*.lock; do
  assert_lf_file "$lock_file"
done
for script_file in "$PROJECT_ROOT"/toolchain/scripts/*.sh; do
  assert_lf_file "$script_file"
done
while IFS= read -r -d '' patch_file; do
  assert_lf_file "$patch_file"
done < <(find "$PROJECT_ROOT/toolchain/patches" -type f -name '*.patch' -print0)

extract_feature_options() {
  local options
  options="$(grep -Eo -- '-DENABLE_[[:alnum:]_]+(:BOOL)?=(ON|OFF)' | \
    sed -E 's/^-D//; s/:BOOL//' | \
    grep -v '^ENABLE_INTERNAL_' | sort -u || true)"
  if [[ -z "$options" ]]; then
    printf 'Erreur : aucune option fonctionnelle ENABLE_* trouvée.\n' >&2
    return 1
  fi
  printf '%s\n' "$options"
}

BASE_OPTIONS="$(git -C "$PROJECT_ROOT" show "$BASE_REF:toolchain/scripts/configure-kodi.sh" | extract_feature_options)"
CURRENT_OPTIONS="$(extract_feature_options < "$CONFIGURE_SCRIPT")"
if ! diff -u <(printf '%s\n' "$BASE_OPTIONS") <(printf '%s\n' "$CURRENT_OPTIONS"); then
  printf 'Erreur : le profil fonctionnel Kodi diffère de %s.\n' "$BASE_REF" >&2
  exit 1
fi

REQUIRED_INTERNAL=(
  ENABLE_INTERNAL_SPDLOG
  ENABLE_INTERNAL_TAGLIB
  ENABLE_INTERNAL_TINYXML2
  ENABLE_INTERNAL_UDFREAD
)
for option in "${REQUIRED_INTERNAL[@]}"; do
  if ! grep -Eq -- "-D${option}(:BOOL)?=ON" "$CONFIGURE_SCRIPT"; then
    printf 'Erreur : dépendance interne attendue absente ou désactivée : %s\n' "$option" >&2
    exit 1
  fi
done
REQUIRED_EXTERNAL=(
  ENABLE_INTERNAL_FLATBUFFERS
  ENABLE_INTERNAL_FMT
  ENABLE_INTERNAL_FSTRCMP
  ENABLE_INTERNAL_RapidJSON
  ENABLE_INTERNAL_PCRE
)
for option in "${REQUIRED_EXTERNAL[@]}"; do
  if ! grep -Eq -- "-D${option}(:BOOL)?=OFF" "$CONFIGURE_SCRIPT"; then
    printf 'Erreur : dépendance externe attendue non désactivée en interne : %s\n' "$option" >&2
    exit 1
  fi
done

printf 'Profil fonctionnel Kodi inchangé par rapport à %s.\n' "$BASE_REF"
printf 'Dépendances internes Orbis attendues : %s\n' "${REQUIRED_INTERNAL[*]}"
printf 'FlatBuffers (headers), Fmt, Fstrcmp, RapidJSON et PCRE : recettes externes imposées au profil Orbis.\n'