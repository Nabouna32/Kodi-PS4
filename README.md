# Kodi-PS4

> Version : 1.4 | Dernière mise à jour : 2026-12-09 15:36 (Europe/Paris)

Portage indépendant de [Kodi](https://kodi.tv/) sur PlayStation 4 (Orbis OS), basé sur le bundle [OrbisSDK `orbis-sdk-v1`](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

## État du projet

Le bundle OrbisSDK est épinglé dans [`toolchain/orbis-sdk-v1.lock`](toolchain/orbis-sdk-v1.lock). Un test isolé valide la compilation et la liaison d'un petit programme C++ avec l'ABI Orbis. **La configuration et la compilation de Kodi ne sont pas encore validées.**

## Architecture

- Cible : PlayStation 4 / Orbis OS.
- Sources : Kodi Omega 21.3, commit amont épinglé dans la configuration du projet.
- SDK : bundle unique `orbis-sdk-v1`.
- Rendu visé : Kodi GLES, EGL Orbis, Mesa Zink/RADV.
- ABI C++ : `wchar_t` 16 bits.

Les options de compilation Kodi et les dépendances seront déterminées par les étapes de configuration et de compilation CI. Aucune adaptation Kodi n'est appliquée à ce stade.

## Démarrage

Consulter [le workflow de compilation](docs/workflow-build.md) pour l'ordre des étapes. La première validation CI contrôle le bundle SDK depuis un runner vierge.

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
- [Règles du dépôt](AGENTS.md)

## Licences

Le bundle contient plusieurs composants soumis à leurs licences respectives. Lire ses fichiers `LICENSING.md` et `NOTICE.md` avant toute redistribution. Le dépôt ne déclare pas encore de licence globale.
