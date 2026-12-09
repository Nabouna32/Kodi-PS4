# 🔁 Compilation de Kodi PS4

> Version : 1.1 | Dernière mise à jour : 2026-12-09 15:36 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner vierge et reconstruit les étapes depuis zéro.
- Une erreur observée est corrigée à sa cause, dans une PR ciblée.
- Aucun patch ou changement des sources Kodi n'est ajouté par anticipation.
- Les dépendances sont activées uniquement lorsqu'elles sont requises par la configuration ou la compilation.
- Les builds locaux, lorsqu'ils sont disponibles, peuvent rester incrémentaux.
- Une CI verte ne valide que les commandes réellement exécutées ; le fonctionnement sur PS4 nécessite un test matériel.

## Étapes

| Étape | Validation |
| --- | --- |
| 1. OrbisSDK | Télécharger l'archive épinglée, vérifier SHA-256, exécuter `verify.sh`, inventorier son contenu. |
| 2. Toolchain | Vérifier les compilateurs, CMake, Ninja et l'ABI cible. |
| 3. Kodi | Récupérer le commit amont épinglé et vérifier son état. |
| 4. Configuration | Lancer la configuration minimale et relever les prérequis manquants. |
| 5. Dépendances | Construire uniquement les dépendances exigées, une par une. |
| 6. Kodi | Compiler Kodi avec les options minimales validées. |
| 7. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## CI actuelle

La CI de compilation Kodi n'est pas encore en place. La première étape à livrer est l'inspection complète du bundle OrbisSDK sur un runner vierge. Les étapes suivantes seront ajoutées après validation de cette étape.

## Références

- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Toolchain](../toolchain/README.md)
- [Issue de suivi](https://github.com/Nabouna32/Kodi-PS4/issues/27)
