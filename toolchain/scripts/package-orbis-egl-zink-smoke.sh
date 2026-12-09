#!/usr/bin/env bash
set -Eeuo pipefail

printf '%s\n' \
  'Erreur : packaging EGL/Zink indisponible avec le bundle OrbisSDK actuel.' \
  'La présence, les chemins et les empreintes des modules runtime libSceFios2.prx, libc.prx et right.sprx dans orbis-sdk-v1 n’ont pas encore été vérifiés par la CI.' \
  'Aucune installation OpenOrbis séparée n’est prise en charge : ne définissez pas OPENORBIS_SDK_ROOT ou OO_PS4_TOOLCHAIN.' \
  'Faire inventorier l’archive OrbisSDK par la CI, puis adapter le packaging aux chemins réellement présents et vérifier les empreintes avant de le réactiver.' \
  'Suivi : https://github.com/Nabouna32/Kodi-PS4/issues/22' >&2
exit 2
