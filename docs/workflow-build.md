# 🔁 Compilation de Kodi PS4

> Version : 1.4 | Dernière mise à jour : 2026-12-09 15:55 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner Ubuntu 24.04 vierge et reconstruit les étapes depuis zéro.
- Les sources Kodi et le SDK sont épinglés et vérifiés avant utilisation.
- La toolchain hôte LLVM 18 est installée explicitement ; le bundle fournit les bibliothèques et en-têtes PS4, pas le compilateur hôte.
- La configuration CMake et la compilation sont deux validations distinctes.
- Une erreur observée est corrigée à sa cause, dans une PR ciblée.
- Aucun patch ou changement des sources Kodi n'est ajouté par anticipation.
- Les dépendances sont activées uniquement lorsqu'elles sont requises par la configuration ou la compilation.
- Les builds locaux, lorsqu'ils sont disponibles, peuvent rester incrémentaux.
- Une CI verte ne valide que les commandes réellement exécutées ; le fonctionnement sur PS4 nécessite un test matériel.

## Étapes

| Étape | Validation |
| --- | --- |
| 1. OrbisSDK | Télécharger l'archive épinglée, vérifier SHA-256, exécuter `verify.sh`, inventorier son contenu. |
| 2. Toolchain | Installer LLVM 18, vérifier les outils hôtes et charger la toolchain de base du bundle. |
| 3. Kodi | Récupérer le commit amont verrouillé et vérifier son SHA. |
| 4. Plateforme | Définir une cible CMake Orbis compatible avec les abstractions et sources Kodi. |
| 5. Configuration | Générer les fichiers Ninja dans `build/kodi-configure/`, hors des sources. |
| 6. Dépendances | Construire uniquement les dépendances exigées, une par une. |
| 7. Kodi | Compiler Kodi avec les options minimales validées. |
| 8. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## Répertoires générés

- `upstream/kodi/` : checkout amont au commit verrouillé.
- `build/orbis-sdk-inspection/` : archive, SDK extrait et inventaire.
- `build/kodi-configure/` : cache CMake, fichiers Ninja et journaux de configuration.

Ces répertoires sont ignorés par Git. Ils ne sont pas des sources du projet et ne doivent pas être versionnés.

## CI

Le workflow `Kodi Configure` installe LLVM 18, vérifie le bundle, récupère Kodi Omega 21.3 et exécute uniquement la configuration CMake. Les compilateurs C, C++ et ASM sont détectés. La configuration s'arrête actuellement parce que Kodi classe la cible en `generic` et ne fournit aucune plateforme CMake correspondante.

La configuration FreeBSD/GBM n'est pas réutilisée : elle active des définitions FreeBSD et des dépendances Linux GBM/DRM qui ne sont pas démontrées compatibles avec Orbis. La décision sur une cible Orbis dédiée est suivie dans [l'issue Action Humaine](https://github.com/Nabouna32/Kodi-PS4/issues/32).

Aucune compilation Kodi n'a encore été lancée.

## Références

- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](../toolchain/kodi-omega-21.3.lock)
- [Toolchain](../toolchain/README.md)
- [Issue de suivi](https://github.com/Nabouna32/Kodi-PS4/issues/18)
