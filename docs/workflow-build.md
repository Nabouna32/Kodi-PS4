# 🔁 Workflow canonique de compilation et de validation

> Version : 1.0 | Dernière mise à jour : 2026-12-09 13:47 (Europe/Paris)

## 📌 Objectif

Construire Kodi PS4 de façon explicite et reproductible, en faisant de GitHub Actions le témoin de référence tant que le poste de développement n'est pas disponible.

La CI doit révéler le premier défaut réel. On corrige sa cause dans une PR ciblée, on relance la CI depuis un runner neuf, puis on passe à l'étape suivante. Aucun échec ne doit être masqué par un cache, un artefact ancien ou un fallback.

## 🧭 Règles non négociables

1. **Une seule distribution SDK** : utiliser exclusivement le bundle épinglé `orbis-sdk-v1`. Il contient des composants issus d'OpenOrbis ; cela ne justifie pas une deuxième installation OpenOrbis.
2. **Sources amont immuables** : Kodi et les dépendances sont récupérés à des commits précis. Toute adaptation est un patch versionné ou un overlay du dépôt, appliqué par script.
3. **Une étape à la fois** : chaque étape de compilation a des prérequis, une commande reproductible, des contrôles et des sorties identifiables. Ne pas démarrer la suivante si la précédente échoue.
4. **Une correction = une PR** : une erreur observée, une cause racine, un changement limité, des tests ciblés et une PR dédiée.
5. **CI toujours fraîche** : chaque exécution de validation complète repart d'un runner GitHub neuf. Pas de cache de build qui pourrait masquer une dépendance manquante. Les caches de téléchargement ne sont autorisés que s'ils sont vérifiés par empreinte et ne remplacent jamais une étape de validation.
6. **Build local incrémental** : lorsque le poste est disponible, conserver le répertoire de build local et ne reconstruire que les éléments invalidés. Ne pas confondre ce confort local avec la preuve CI depuis zéro.
7. **Échec visible** : commandes en mode strict, logs conservés, code de sortie propagé. Aucun `.installed`, ancien PKG ou résultat préexistant ne vaut preuve de réussite.
8. **Aucune validation matérielle implicite** : une CI verte prouve uniquement ce qu'elle exécute sur son runner. Installation, lancement, affichage et stabilité restent des tests PS4 réels.

## 🧱 Pipeline cible, dans l'ordre

| Étape | Contrôle attendu | Résultat conservé |
| --- | --- | --- |
| 0. Environnement | Versions des outils hôtes, runner et variables requises | Manifeste des versions |
| 1. SDK | Télécharger l'archive verrouillée, vérifier SHA-256, inventorier les fichiers attendus et lancer `verify.sh` | Log de vérification et inventaire |
| 2. Toolchain | Vérifier Clang/LLD, CMake, Ninja, ABI C++ 16 bits et chemins issus du bundle unique | Logs de configuration et de liaison |
| 3. Kodi amont | Cloner le commit exact, vérifier le HEAD et l'état propre | Commit et état Git |
| 4. Patches/overlay | Vérifier puis appliquer les patches dans un worktree généré | Diff et log d'application |
| 5. Configuration minimale | Désactiver explicitement les options facultatives et exécuter le configureur Kodi | Cache/configuration effective et log |
| 6. Dépendances | Construire uniquement la première dépendance exigée, puis les suivantes à la demande du configureur ou du linker | Logs, empreintes et manifeste d'installation |
| 7. Kodi | Compiler Kodi avec le profil minimal validé | Logs, binaire et informations ELF |
| 8. Packaging | Générer puis valider le PKG à partir des seuls fichiers prouvés disponibles | GP4, PKG, logs et SHA-256 |

Les étapes 0 à 4 sont des prérequis à la configuration de Kodi. Les étapes 5 à 8 seront activées progressivement ; la CI ne doit pas prétendre qu'elles existent tant qu'elles ne sont pas réellement exécutées.

## 🔬 Méthode de progression

Pour chaque nouvelle étape :

1. Ajouter uniquement le contrôle ou la commande de cette étape.
2. Lancer la CI sur la PR et lire le premier échec complet.
3. Vérifier si l'erreur vient du dépôt, d'une source externe, d'une version d'outil ou d'un prérequis manquant.
4. Corriger la cause racine dans une PR ciblée ; ne pas ajouter de contournement silencieux.
5. Relancer depuis un runner neuf et conserver les preuves.
6. Marquer l'étape terminée seulement après une exécution réussie et reproductible.

Un échec de téléchargement, de checksum, de patch, de configuration, de compilation ou de packaging doit faire échouer le job avec le contexte utile. Il ne faut ni continuer comme si de rien n'était, ni substituer une autre version.

## 📦 OrbisSDK et modules runtime

`toolchain/orbis-sdk-v1.lock` est la référence de version et d'empreinte du bundle. Les fichiers SDK issus d'OpenOrbis sont intégrés à cette distribution : aucune installation OpenOrbis séparée ne doit être installée ou consultée.

Le verrou contient aussi les SHA-256 historiques de `libSceFios2.prx`, `libc.prx` et `right.sprx`. **La présence et le chemin de ces fichiers dans l'archive OrbisSDK n'ont pas encore été établis par une exécution CI fraîche dans ce dépôt.** La présence de leurs empreintes dans le verrou ne prouve ni leur présence ni leur absence.

En conséquence, le packaging doit rester bloqué tant que la CI n'a pas inspecté l'archive épinglée, identifié les chemins exacts, vérifié les trois empreintes et démontré que les fichiers peuvent être utilisés depuis le seul bundle. Il est incorrect d'affirmer qu'ils sont absents avant cette vérification ; il est tout aussi incorrect de supposer leur présence.

## 📊 État réel au moment de cette version

| Élément | État vérifié dans le dépôt |
| --- | --- |
| Bundle OrbisSDK épinglé | Oui, SHA-256 dans `toolchain/orbis-sdk-v1.lock` |
| Toolchain CMake et test ABI | Présents |
| Overlay Kodi et script d'application | Présents |
| Sonde EGL/GLES/Zink/RADV | Présente |
| Workflow PkgTool | Présent ; construit et teste PkgTool uniquement |
| Workflow CodeQL | Présent ; analyse statique, sans build Kodi |
| CI de configuration/compilation Kodi minimale | Absente |
| Inventaire CI des modules runtime dans l'archive | À réaliser |
| Build complet Kodi et PKG reproductible en CI | Non démontrés |

Cette table décrit les fichiers et workflows présents sur la branche principale au moment de la rédaction. Elle ne transforme pas les anciens builds locaux ou PKG historiques en preuves CI.

## 🧪 Build local lorsque le poste est disponible

Le build local doit réutiliser son répertoire de travail et ses objets existants. Avant de reprendre, vérifier le commit, les patches appliqués et l'état du répertoire ; ne jamais supprimer un build ou un worktree pour « repartir propre » sans sauvegarde et validation.

La CI, elle, continue de repartir de zéro. Les deux approches sont complémentaires : rapidité du cycle local, preuve de reproductibilité sur runner frais.

## 🔗 Références canoniques

- [Règles du dépôt](../AGENTS.md)
- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Intégration toolchain](../toolchain/README.md)
- [Objectif Kodi minimal](https://github.com/Nabouna32/Kodi-PS4/issues/12)
- [CI reproductible](https://github.com/Nabouna32/Kodi-PS4/issues/18)
