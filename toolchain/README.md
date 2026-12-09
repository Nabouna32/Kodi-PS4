# 🧰 OrbisSDK

> Version : 1.7 | Dernière mise à jour : 2026-12-09 17:01 (Europe/Paris)

## Bundle

Le projet utilise le bundle officiel `orbis-sdk-v1`, défini dans [`orbis-sdk-v1.lock`](orbis-sdk-v1.lock). La version de l'archive et son SHA-256 sont la référence unique.

Téléchargement : [release orbis-sdk-v1](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

Après extraction, le bundle expose `verify.sh` à sa racine. La CI exécute ce contrôle et inventorie son contenu avant toute préparation Kodi.

## Toolchain

La toolchain partagée du projet est [`cmake/orbis-sdk-base.cmake`](cmake/orbis-sdk-base.cmake). Elle sélectionne les composants du bundle vérifié et impose l'ABI C++ Orbis avec `wchar_t` sur 16 bits. Le fichier CMake fournisseur reste dans le bundle SDK.

La configuration Kodi utilisera [`cmake/kodi-orbis.cmake`](cmake/kodi-orbis.cmake), un wrapper propre au projet. Il conserve `CMAKE_SYSTEM_NAME=Generic` défini par le SDK et définit séparément `CORE_SYSTEM_NAME=orbis` et `CORE_PLATFORM_NAME=orbis` pour Kodi. Le toolchain fournisseur et ses fichiers ne sont pas modifiés.

Le bundle fournit les bibliothèques et en-têtes PS4, mais pas les outils de compilation hôtes. La CI installe LLVM 18 et utilise ses outils `clang`, `clang++`, `llvm-ar`, `llvm-ranlib` et `ld.lld`.

## Outils natifs Kodi

Les versions des paquets hôtes sont verrouillées dans [`native-tools.lock`](native-tools.lock) pour le runner Ubuntu 24.04. TexturePacker est un outil exécuté pendant la construction de Kodi : il est compilé pour l'hôte, jamais pour Orbis. La CI installe ses bibliothèques natives de développement et construit `tools/depends/native/TexturePacker/src` sans la toolchain Orbis.

Le projet transmet explicitement `TARGET_POSIX` à cette compilation native, comme le fait le contexte Kodi lorsqu'il ajoute TexturePacker en sous-répertoire.

## Préparation Kodi

Le script `scripts/configure-kodi.sh --prepare-only` récupère le commit Kodi épinglé, vérifie et applique le patch Orbis, puis construit TexturePacker pour l'hôte. Son résumé distingue cette préparation de la configuration CMake cible. Sans préfixe de dépendances Orbis, la configuration Kodi n'est pas considérée comme validée.

## Adaptation Kodi

Le patch [`patches/kodi-omega-21.3-orbis.patch`](patches/kodi-omega-21.3-orbis.patch) ajoute l'identité CMake Orbis, une base POSIX minimale et un garde-fou dans `FindASS.cmake` pour ne modifier la cible pkg-config `PkgConfig::PC_ASS` que si elle existe. Le garde-fou ne rend pas libass facultatif : Kodi exige toujours `ASS>=0.15.0`.

Le patch ne fournit pas de backend graphique, audio ou entrée PS4.

## ABI

Le test autonome `scripts/test-orbis-sdk-kodi.sh` compile et lie un programme C++ pour vérifier cette propriété.

## Outils

Le test ABI requiert Linux, Bash, CMake, Ninja, Clang++, LLVM, LLD et readelf. Le chemin du bundle est fourni par `ORBIS_SDK_BUNDLE`.

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH
scripts/test-orbis-sdk-kodi.sh
```
