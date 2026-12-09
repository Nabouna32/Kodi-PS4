# Kodi-PS4

> Version : 1.3 | Dernière mise à jour : 2026-12-09 13:47 (Europe/Paris)

Projet de portage indépendant de [Kodi](https://kodi.tv/) sur PlayStation 4 (Orbis OS), basé sur la distribution figée [`orbis-sdk-v1`](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

> **État du projet :** la nouvelle chaîne SDK et un premier chemin graphique EGL/GLES + Zink/RADV sont compilés, liés et packagés localement. Le lancement et l'affichage sur une PS4 réelle restent à valider. Aucun build Kodi complet n'est encore revendiqué.

## 🎯 Architecture retenue

- SDK reproductible : un seul bundle `orbis-sdk-v1`, qui intègre les composants SDK issus d'OpenOrbis 0.5.4, `orbis-compat` et Mesa/RADV épinglés ensemble. Aucune installation OpenOrbis séparée n'est requise ni prise en charge.
- Rendu : conserver le moteur OpenGL standard de Kodi ; EGL/Mesa Orbis crée la surface ; Zink traduit OpenGL vers Vulkan ; RADV pilote le GPU Liverpool ; le WSI Orbis présente via `sceVideoOut`.
- Plateforme : ajouter uniquement l'intégration Kodi nécessaire à la fenêtre, au contexte EGL et aux événements. Ne pas réécrire le renderer et ne pas introduire GBM/DRM.
- ABI C++ : imposer `-fshort-wchar` et vérifier `sizeof(wchar_t) == 2` pour tous les composants C++ ciblés.

Le workflow canonique de compilation et de validation est décrit dans [docs/workflow-build.md](docs/workflow-build.md). Les décisions et limites graphiques sont détaillées dans [docs/architecture-graphique.md](docs/architecture-graphique.md). Les résultats reproductibles sont suivis dans [l'issue #12](https://github.com/Nabouna32/Kodi-PS4/issues/12).

## 🚀 Démarrage

1. Installer le bundle officiel et vérifier son empreinte avec les informations de [toolchain/orbis-sdk-v1.lock](toolchain/orbis-sdk-v1.lock).
2. Mettre Clang/LLD et les outils LLVM sur le `PATH` (`clang`, `clang++`, `ld.lld`, `llvm-ar`, `llvm-ranlib`, `llvm-nm`), ainsi que CMake et Ninja.
3. Définir `ORBIS_SDK_BUNDLE` vers la racine du bundle extrait.
4. Lancer les tests du SDK et de l'ABI :

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH

toolchain/scripts/test-orbis-sdk-kodi.sh
toolchain/scripts/test-orbis-egl-zink.sh
```

La toolchain projet `toolchain/cmake/orbis-sdk-kodi.cmake` verrouille les chemins SDK/Mesa/orbis-compat sur le même bundle et ajoute `-fshort-wchar` aux compilations C++. Ne pas utiliser directement le fichier fournisseur pour construire Kodi sans cette correction ABI.

Pour reconstruire PkgTool sous .NET 10/OpenSSL 3, consulter [toolchain/README.md](toolchain/README.md). Le packaging EGL/Zink reste suspendu jusqu'à ce qu'une CI fraîche ait vérifié la présence, les chemins et les empreintes des modules runtime dans l'archive OrbisSDK ; leur absence n'est pas établie. Le PkgTool livré dans le bundle reste un ancien binaire .NET Core 3.0 dépendant d'OpenSSL 1.1 ; ne pas installer une ancienne bibliothèque système pour le contourner.

## 🧪 Statut des validations

| Validation | État |
| --- | --- |
| Archive `orbis-sdk-v1` et empreinte SHA-256 | Vérifiées |
| Exemple `hello` | Compilé, lié et converti en EBoot |
| Exemple Vulkan/RADV `triangle` | Compilé, lié et converti en EBoot |
| ABI C++ `wchar_t` 16 bits | Compilé et lié avec le wrapper projet |
| Sonde EGL + GLES2 + Zink/RADV | Compilée, liée ; EBoot généré |
| PKG EGL/Zink | Ancien paquet validé localement ; nouveau packaging suspendu en attente de l'inventaire CI |
| Installation, lancement et affichage sur PS4 réelle | En attente du test matériel |
| Configuration CMake complète de Kodi | À réaliser avec le nouveau SDK |
| Compilation complète de Kodi | Non réalisée |
| Audio, manette et lecture vidéo Kodi | Non testés |

Une compilation ou une validation PKG sur PC ne prouve pas le démarrage sur console. Les tests matériels doivent être proposés dès qu'ils apportent une information utile, avec le PKG sous `build/output/ps4/` et des consignes précises, conformément à [AGENTS.md](AGENTS.md).

## 📂 Espace de travail

| Chemin | Rôle |
| --- | --- |
| `upstream/kodi-omega/` | Clone Kodi Omega 21.3 épinglé et conservé propre |
| `reference/kodi-ps5/` | Ancien portage PS5, référence en lecture seule |
| `build/experiments/` | Essais, sources générées, journaux et sorties locales |
| `build/worktrees/` | Worktrees de développement isolés |
| `build/output/ps4/` | PKG et livrables à installer sur la console ; ignorés par Git |
| `toolchain/` | Verrou SDK, toolchain projet, scripts de tests et packaging |
| `docs/` | Décisions et architecture documentées |

## ⚖️ Licences

Le bundle contient plusieurs composants et licences distincts. Son propre audit `LICENSING.md` relève encore des points non résolus, notamment autour des notices de certaines dépendances et des bibliothèques d'import. L'utilisation privée pour le développement ne vaut pas autorisation de redistribuer le bundle ou ses composants. Toute publication d'un SDK modifié, d'un binaire ou d'un PKG doit être précédée d'une revue de licences et de notices.

Le dépôt ne déclare pas encore de licence globale. Les droits sur Kodi, Mesa, les composants SDK issus d'OpenOrbis et les autres éléments du bundle restent soumis à leurs licences respectives.

## 🤝 Contribution et sécurité

Consulter [CONTRIBUTING.md](CONTRIBUTING.md) avant toute contribution et [SECURITY.md](SECURITY.md) pour signaler une vulnérabilité.
