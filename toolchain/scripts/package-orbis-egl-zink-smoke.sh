#!/usr/bin/env bash
set -Eeuo pipefail

printf '%s\n' \
  'Erreur : packaging EGL/Zink indisponible avec le bundle OrbisSDK actuel.' \
  'Les modules runtime libSceFios2.prx, libc.prx et right.sprx ne sont pas fournis dans orbis-sdk-v1.' \
  'Aucune installation OpenOrbis séparée n’est prise en charge : ne définissez pas OPENORBIS_SDK_ROOT ou OO_PS4_TOOLCHAIN.' \
  'Réintégrer légalement ces fichiers au bundle et vérifier leurs empreintes avant de réactiver le packaging.' \
  'Suivi : https://github.com/Nabouna32/Kodi-PS4/issues/22' >&2
exit 2
