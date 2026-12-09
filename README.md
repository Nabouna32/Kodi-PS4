# Kodi-PS4

> Version : 2.3 | Dernière mise à jour : 2026-12-09 17:11 (Europe/Paris)

Portage indépendant de [Kodi](https://kodi.tv/) sur PlayStation 4 (Orbis OS), basé sur le bundle [OrbisSDK `orbis-sdk-v1`](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

## État du projet

Le bundle OrbisSDK est épinglé dans [`toolchain/orbis-sdk-v1.lock`](toolchain/orbis-sdk-v1.lock). Un test isolé valide la compilation et la liaison d'un petit programme C++ avec l'ABI Orbis. La CI valide le bundle, l'application du patch Kodi Orbis, la construction native de TexturePacker et l'isolation du préfixe cible CMake/pkg-config/Meson. **La configuration CMake de Kodi reste bloquée tant que libass et sa chaîne de dépendances ne sont pas installées pour Orbis ; aucune compilation de Kodi n'a encore été validée.**

## Architecture

- Cible : PlayStation 4 / Orbis OS.
- Sources : Kodi Omega 21.3, commit défini dans [`toolchain/kodi-omega-21.3.lock`](toolchain/kodi-omega-21.3.lock).
- SDK : bundle unique `orbis-sdk-v1`.
- Identité Kodi : `CORE_SYSTEM_NAME=orbis`, séparée du `CMAKE_SYSTEM_NAME=Generic` conservé par le SDK.
- Base système : sources POSIX réutilisées explicitement ; aucune définition FreeBSD ou backend Linux GBM n'est activé par défaut.
- Dépendances cibles : préfixe généré `build/deps-orbis/`, séparé du SDK et ignoré par Git.
- Isolation : CMake/pkg-config/Meson ne sélectionnent pas les bibliothèques Linux hôtes ; les outils exécutés pendant le build restent natifs.
- Outil de build natif : TexturePacker est compilé avec Clang hôte et ses dépendances sont verrouillées dans [`toolchain/native-tools.lock`](toolchain/native-tools.lock).
- Profil minimal : fonctionnalités optionnelles désactivées tant qu'elles ne sont pas nécessaires au build initial.
- Rendu graphique : backend Orbis à implémenter ; la cible CMake seule ne fournit pas de fenêtre ni de présentation vidéo.
- ABI C++ : `wchar_t` 16 bits.

Le cross-file Meson est généré depuis le modèle officiel inclus dans le bundle vérifié. Le modèle fournisseur reste intact ; seul le fichier généré sous `build/deps-orbis/meson/` reçoit les chemins du build courant.

## Démarrage

Consulter [le workflow de compilation](docs/workflow-build.md) pour l'ordre des étapes. La CI `Kodi Platform Prerequisites` valide le SDK, le préfixe et son isolation, la source Kodi verrouillée, le patch Orbis et TexturePacker natif. Elle ne prétend pas configurer ni compiler Kodi.

Le test ABI autonome peut être exécuté avec un bundle extrait et LLVM dans le `PATH` :

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH
toolchain/scripts/test-orbis-sdk-kodi.sh
```

## Documentation

- [Workflow de compilation](docs/workflow-build.md)
- [Architecture graphique](docs/architecture-graphique.md)
- [Toolchain et préfixe Orbis](toolchain/README.md)
- [Verrou OrbisSDK](toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](toolchain/kodi-omega-21.3.lock)
- [Outils natifs](toolchain/native-tools.lock)
- [Règles du dépôt](AGENTS.md)

## Licences

Le bundle contient plusieurs composants soumis à leurs licences respectives. Lire ses fichiers `LICENSING.md` et `NOTICE.md` avant toute redistribution. Le dépôt ne déclare pas encore de licence globale.
