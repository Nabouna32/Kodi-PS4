#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then echo "Ce fichier doit être sourcé." >&2; exit 2; fi
DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd -- "$DIR/../.." && pwd -P)"
ACTIVATE="$ROOT/build/host-tools/activate.sh"
[[ -f "$ACTIVATE" ]] || { echo "Exécutez install-host-tools.sh avant le build." >&2; return 1; }
source "$ACTIVATE"
bash "$DIR/verify-host-tools.sh" > /dev/null || { echo "Environnement hôte non conforme." >&2; return 1; }
unset DIR ROOT ACTIVATE
