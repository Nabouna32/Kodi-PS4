#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
TOOLS_DIR="$PROJECT_ROOT/build/tools"
OUTPUT_DIR="$TOOLS_DIR/pkgtool"
SDK_VERSION="10.0.405"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
if [[ -n "${KODI_PS4_DOTNET:-}" ]]; then
  DOTNET="$KODI_PS4_DOTNET"
elif command -v dotnet >/dev/null 2>&1 && [[ "$(dotnet --version 2>/dev/null || true)" == "$SDK_VERSION" ]]; then
  DOTNET="$(command -v dotnet)"
else
  DOTNET="$TOOLS_DIR/dotnet-$SDK_VERSION/dotnet"
fi
if [[ ! -s "$OUTPUT_DIR/PkgTool.Core.dll" || ! -x "$DOTNET" ]]; then "$SCRIPT_DIR/build-pkgtool.sh"; fi
DOTNET="$(readlink -f -- "$DOTNET")"
export DOTNET_ROOT="$(dirname -- "$DOTNET")"
export DOTNET_CLI_HOME="$TOOLS_DIR/dotnet-home"
if [[ "$("$DOTNET" --version)" != "$SDK_VERSION" ]]; then echo "Erreur : SDK .NET $SDK_VERSION requis." >&2; exit 1; fi
exec "$DOTNET" "$OUTPUT_DIR/PkgTool.Core.dll" "$@"
