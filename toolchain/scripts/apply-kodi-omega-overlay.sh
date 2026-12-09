#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
KODI_SOURCE="${1:-${PROJECT_ROOT}/build/worktrees/kodi-omega-orbis-sdk}"
EXPECTED_COMMIT="a3a448d26b8d560a65655dab2cd122994dc4e146"
PATCH_DIR="${PROJECT_ROOT}/toolchain/patches"
DEPENDENCY_PATCH_DIR="${PATCH_DIR}/kodi-omega-dependencies"
OVERLAY_DIR="${PROJECT_ROOT}/toolchain/overlays/kodi-omega"

if ! KODI_SOURCE="$(realpath -e -- "$KODI_SOURCE")"; then
  printf 'Erreur : source Kodi introuvable : %s\n' "$KODI_SOURCE" >&2
  exit 2
fi
if [[ ! -d "$KODI_SOURCE/.git" && ! -f "$KODI_SOURCE/.git" ]]; then
  printf 'Erreur : dépôt Git Kodi introuvable : %s\n' "$KODI_SOURCE" >&2
  exit 2
fi
if [[ ! -d "$OVERLAY_DIR" ]]; then
  printf 'Erreur : overlay Kodi absent : %s\n' "$OVERLAY_DIR" >&2
  exit 2
fi
actual_commit="$(git -C "$KODI_SOURCE" rev-parse HEAD)"
if [[ "$actual_commit" != "$EXPECTED_COMMIT" ]]; then
  printf 'Erreur : Kodi doit être épinglé sur %s ; HEAD actuel : %s\n' "$EXPECTED_COMMIT" "$actual_commit" >&2
  exit 2
fi
if [[ -n "$(git -C "$KODI_SOURCE" status --porcelain)" ]]; then
  printf 'Erreur : le worktree Kodi n’est pas propre ; aucun fichier ne sera modifié.\n' >&2
  git -C "$KODI_SOURCE" status --short >&2
  exit 2
fi

# Patches use zero-context hunks; the exact upstream commit check above is mandatory.
shopt -s nullglob
# Each dependency gets its own patch file and PR. Keep application order stable.
dependency_patches=("$DEPENDENCY_PATCH_DIR"/*.patch)
shopt -u nullglob
patches=(
  "$PATCH_DIR/kodi-omega-tools-depends-orbis.patch"
  "$PATCH_DIR/kodi-omega-freebsd-ps4-archsetup.patch"
  "${dependency_patches[@]}"
)
for patch in "${patches[@]}"; do
  if [[ ! -f "$patch" ]]; then
    printf 'Erreur : patch absent : %s\n' "$patch" >&2
    exit 2
  fi
  if ! git -C "$KODI_SOURCE" apply --unidiff-zero --check "$patch"; then
    printf 'Erreur : le patch ne s’applique pas proprement : %s\n' "$patch" >&2
    exit 2
  fi
done

while IFS= read -r -d '' source_file; do
  relative_path="${source_file#"${OVERLAY_DIR}/"}"
  target_file="$KODI_SOURCE/$relative_path"
  if [[ -e "$target_file" ]] && ! cmp -s -- "$source_file" "$target_file"; then
    printf 'Erreur : le fichier overlay existe déjà avec un contenu différent : %s\n' "$target_file" >&2
    exit 2
  fi
done < <(find "$OVERLAY_DIR" -type f -print0)

for patch in "${patches[@]}"; do
  git -C "$KODI_SOURCE" apply --unidiff-zero "$patch"
done
while IFS= read -r -d '' source_file; do
  relative_path="${source_file#"${OVERLAY_DIR}/"}"
  target_file="$KODI_SOURCE/$relative_path"
  if [[ ! -e "$target_file" ]]; then
    install -D -m 0644 -- "$source_file" "$target_file"
  fi
done < <(find "$OVERLAY_DIR" -type f -print0)

git -C "$KODI_SOURCE" diff --check
printf 'Overlay Kodi PS4 appliqué.\n'
printf 'Commit amont : %s\n' "$actual_commit"
printf 'Worktree modifié : %s\n' "$KODI_SOURCE"
git -C "$KODI_SOURCE" status --short
printf 'Les adaptations restent dans ce worktree de build ; le clone de référence doit rester propre.\n'
