# Kodi-PS4

> Version : 2.1 | Dernière mise à jour : 2026-12-09 16:21 (Europe/Paris)

Portage indépendant de [Kodi](https://kodi.tv/) sur PlayStation 4 (Orbis OS), basé sur le bundle [OrbisSDK `orbis-sdk-v1`](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

## État du projet

Le bundle OrbisSDK est épinglé dans [`toolchain/orbis-sdk-v1.lock`](toolchain/orbis-sdk-v1.lock). Un test isolé valide la compilation et la liaison d'un petit programme C++ avec l'ABI Orbis. La CI applique un patch versionné à Kodi Omega 21.3 pour lui donner une identité CMake Orbis dédiée. TexturePacker est compilé pour l'hôte avec des paquets verrouillés. Le profil initial désactive XSLT, une fonction facultative dont le module de détection amont réclame LibXml2. La configuration CMake complète reste en validation ; la compilation Kodi et l'exécution sur PS4 ne sont pas encore validées.

## Architecture

- Cible : PlayStation 4 / Orbis OS.
- Sources : Kodi Omega 21.3, commit défini dans [`toolchain/kodi-omega-21.3.lock`](toolchain/kodi-omega-21.3.lock).
- SDK : bundle unique `orbis-sdk-v1`.
- Identité Kodi : `CORE_SYSTEM_NAME=orbis`, séparée du `CMAKE_SYSTEM_NAME=Generic` conservé par le SDK.
- Base système : sources POSIX réutilisées explicitement ; aucune définition FreeBSD ou backend Linux GBM n'est activé par défaut.
- Outil de build natif : TexturePacker est compilé avec Clang hôte et ses dépendances sont verrouillées dans [`toolchain/native-tools.lock`](toolchain/native-tools.lock).
- Profil minimal : fonctionnalités optionnelles désactivées tant qu'elles ne sont pas nécessaires au build initial.
- Rendu graphique : backend Orbis à implémenter ; la cible CMake seule ne fournit pas de fenêtre ni de présentation vidéo.
- ABI C++ : `wchar_t` 16 bits.

Les outils de compilation hôtes LLVM 18 sont installés séparément du bundle, qui fournit les bibliothèques et en-têtes PS4. Les dépendances nécessaires sont ajoutées uniquement lorsqu'un blocage réel les révèle.

## Démarrage

Consulter [le workflow de compilation](docs/workflow-build.md) pour l'ordre des étapes. La CI `Kodi Configure` vérifie le SDK, récupère le commit Kodi épinglé, applique le patch Orbis versionné, construit TexturePacker pour l'hôte et tente uniquement la configuration CMake cible sur un runner vierge.

Le test ABI autonome peut être exécuté avec un bundle extrait et LLVM dans le `PATH` :

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH
toolchain/scripts/test-orbis-sdk-kodi.sh
```

## Documentation

- [Workflow de compilation](docs/workflow-build.md)
- [Architecture graphique](docs/architecture-graphique.md)
- [Verrou OrbisSDK](toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](toolchain/kodi-omega-21.3.lock)
- [Outils natifs](toolchain/native-tools.lock)
- [Règles du dépôt](AGENTS.md)

## Licences

Le bundle contient plusieurs composants soumis à leurs licences respectives. Lire ses fichiers `LICENSING.md` et `NOTICE.md` avant toute redistribution. Le dépôt ne déclare pas encore de licence globale.
