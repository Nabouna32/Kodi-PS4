#!/usr/bin/env bash
set -Eeuo pipefail

printf '%s\n' \
  'Erreur : cette ancienne sonde SDL2/Piglet dépendait de l’installation OpenOrbis séparée, désormais retirée.' \
  'Elle n’est plus prise en charge et ne doit pas être relancée avec un second SDK.' \
  'Utilisez la sonde actuelle basée sur le bundle unique OrbisSDK : toolchain/scripts/test-orbis-egl-zink.sh' \
  'Suivi : https://github.com/Nabouna32/Kodi-PS4/issues/22' >&2
exit 2
