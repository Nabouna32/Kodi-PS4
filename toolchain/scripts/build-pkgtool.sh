#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
SDK_VERSION="10.0.405"
SDK_SHA512="04194d97c08e371b9a91fa0617ad23dc6b228d3f7c776201c01af1433d569f95f3f30c88c6617c3bbc70f54eb8b4c4333a8b02bdb3ec80fb684dce54e2a37da5"
LIBORBISPKG_COMMIT="72370ca3739e0708250695046b3886e50452dee7"
TOOLS_DIR="$PROJECT_ROOT/build/tools"
DOTNET_DIR="$TOOLS_DIR/dotnet-$SDK_VERSION"
SOURCE_DIR="$PROJECT_ROOT/build/dependencies/LibOrbisPkg-$LIBORBISPKG_COMMIT"
OUTPUT_DIR="$TOOLS_DIR/pkgtool"
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/liborbispkg-net10.patch"
if [[ "$(uname -m)" != "x86_64" ]]; then echo "Erreur : ce bootstrap cible Linux x86-64 (architecture détectée : $(uname -m))." >&2; exit 1; fi
for command_name in curl git tar sha512sum cmp readlink; do command -v "$command_name" >/dev/null 2>&1 || { echo "Erreur : commande requise absente : $command_name" >&2; exit 1; }; done
mkdir -p "$TOOLS_DIR" "$(dirname "$SOURCE_DIR")"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
if [[ -n "${KODI_PS4_DOTNET:-}" ]]; then
  DOTNET="$KODI_PS4_DOTNET"
  if [[ ! -x "$DOTNET" ]]; then echo "Erreur : KODI_PS4_DOTNET ne désigne pas un exécutable : $DOTNET" >&2; exit 1; fi
elif command -v dotnet >/dev/null 2>&1 && [[ "$(dotnet --version 2>/dev/null || true)" == "$SDK_VERSION" ]]; then
  DOTNET="$(command -v dotnet)"
else
  DOTNET="$DOTNET_DIR/dotnet"
fi
if [[ ! -x "$DOTNET" ]]; then
  if [[ -e "$DOTNET" ]]; then echo "Erreur : $DOTNET existe mais n'est pas exécutable." >&2; exit 1; fi
  echo "Téléchargement du SDK .NET $SDK_VERSION (archive officielle Microsoft)..."
  ARCHIVE_TMP="$(mktemp "$TOOLS_DIR/.dotnet-sdk-${SDK_VERSION}.XXXXXX.tar.gz")"
  EXTRACT_TMP="$(mktemp -d "$TOOLS_DIR/.dotnet-sdk-${SDK_VERSION}.XXXXXX")"
  cleanup() { rm -f -- "$ARCHIVE_TMP"; rm -rf -- "$EXTRACT_TMP"; }
  trap cleanup EXIT
  curl --fail --location --retry 3 "https://builds.dotnet.microsoft.com/dotnet/Sdk/$SDK_VERSION/dotnet-sdk-$SDK_VERSION-linux-x64.tar.gz" --output "$ARCHIVE_TMP"
  printf '%s  %s\n' "$SDK_SHA512" "$ARCHIVE_TMP" | sha512sum --check -
  tar -xzf "$ARCHIVE_TMP" -C "$EXTRACT_TMP"
  test -x "$EXTRACT_TMP/dotnet"
  if [[ -e "$DOTNET_DIR" ]]; then echo "Erreur : répertoire SDK déjà présent mais incomplet : $DOTNET_DIR" >&2; exit 1; fi
  mv -- "$EXTRACT_TMP" "$DOTNET_DIR"
  trap - EXIT
  rm -f -- "$ARCHIVE_TMP"
  DOTNET="$DOTNET_DIR/dotnet"
fi
DOTNET="$(readlink -f -- "$DOTNET")"
export DOTNET_ROOT="$(dirname -- "$DOTNET")"
export DOTNET_CLI_HOME="$TOOLS_DIR/dotnet-home" NUGET_PACKAGES="$TOOLS_DIR/nuget-packages"
SDK_ACTUAL="$("$DOTNET" --version)"
if [[ "$SDK_ACTUAL" != "$SDK_VERSION" ]]; then echo "Erreur : SDK .NET attendu $SDK_VERSION, trouvé $SDK_ACTUAL." >&2; exit 1; fi
if [[ ! -d "$SOURCE_DIR/.git" ]]; then
  if [[ -e "$SOURCE_DIR" ]]; then echo "Erreur : chemin source existant mais non Git : $SOURCE_DIR" >&2; exit 1; fi
  echo "Récupération de LibOrbisPkg au commit $LIBORBISPKG_COMMIT..."
  git clone --filter=blob:none --no-checkout https://github.com/maxton/LibOrbisPkg.git "$SOURCE_DIR"
  git -C "$SOURCE_DIR" fetch --depth 1 origin "$LIBORBISPKG_COMMIT"
  git -C "$SOURCE_DIR" checkout --detach "$LIBORBISPKG_COMMIT"
fi
SOURCE_ACTUAL="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
if [[ "$SOURCE_ACTUAL" != "$LIBORBISPKG_COMMIT" ]]; then echo "Erreur : source LibOrbisPkg inattendue ($SOURCE_ACTUAL)." >&2; exit 1; fi
if [[ -n "$(git -C "$SOURCE_DIR" status --porcelain --untracked-files=normal)" ]]; then
  CURRENT_DIFF="$(mktemp "$TOOLS_DIR/.pkgtool-source-diff.XXXXXX")"
  git -C "$SOURCE_DIR" diff HEAD --binary --unified=0 > "$CURRENT_DIFF"
  if ! cmp --silent "$PATCH_FILE" "$CURRENT_DIFF"; then
    rm -f -- "$CURRENT_DIFF"
    echo "Erreur : clone LibOrbisPkg avec modifications locales inattendues ; aucun fichier écrasé." >&2
    exit 1
  fi
  rm -f -- "$CURRENT_DIFF"
else
  git -C "$SOURCE_DIR" apply --unidiff-zero --check "$PATCH_FILE"
  git -C "$SOURCE_DIR" apply --unidiff-zero "$PATCH_FILE"
fi
echo "Compilation de PkgTool.Core pour .NET $SDK_VERSION..."
mkdir -p "$OUTPUT_DIR"
"$DOTNET" publish "$SOURCE_DIR/PkgTool.Core/PkgTool.Core.csproj" --configuration Release --framework net10.0 --no-self-contained --output "$OUTPUT_DIR" --verbosity minimal
test -s "$OUTPUT_DIR/PkgTool.Core.dll" && test -s "$OUTPUT_DIR/PkgTool.Core.runtimeconfig.json"
echo "PkgTool.Core prêt : $OUTPUT_DIR/PkgTool.Core.dll"
