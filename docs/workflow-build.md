# 🔁 Compilation de Kodi PS4

> Version : 2.0 | Dernière mise à jour : 2026-12-09 17:01 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner Ubuntu 24.04 vierge et reconstruit les étapes depuis zéro.
- Les sources Kodi et le SDK sont épinglés et vérifiés avant utilisation.
- Les versions des paquets hôtes sont verrouillées dans `toolchain/native-tools.lock`.
- La toolchain hôte LLVM 18 est installée explicitement ; le bundle fournit les bibliothèques et en-têtes PS4, pas le compilateur hôte.
- Les outils exécutés pendant le build Kodi sont compilés pour l'hôte ; ils ne doivent pas recevoir la toolchain Orbis.
- Le SDK conserve `CMAKE_SYSTEM_NAME=Generic`. Kodi reçoit une identité distincte `CORE_SYSTEM_NAME=orbis` via un wrapper propre au projet.
- Toute adaptation Kodi est un patch versionné, appliqué après vérification au commit amont exact ; le clone de référence n'est jamais édité directement.
- Les fonctionnalités optionnelles ne sont désactivées que lorsqu'elles sont réellement facultatives pour le profil visé.
- La configuration CMake et la compilation sont deux validations distinctes.
- Une erreur observée est corrigée à sa cause, dans une PR ciblée.
- Une CI verte ne valide que les commandes réellement exécutées ; le fonctionnement sur PS4 nécessite un test matériel.

## Étapes

| Étape | Validation |
| --- | --- |
| 1. OrbisSDK | Télécharger l'archive épinglée, vérifier SHA-256, exécuter `verify.sh`, inventorier son contenu. |
| 2. Toolchain | Installer LLVM 18, vérifier les outils hôtes et charger la toolchain de base du bundle. |
| 3. Kodi | Récupérer le commit amont verrouillé et vérifier son SHA. |
| 4. Plateforme | Appliquer le patch Orbis versionné et vérifier sa propreté. |
| 5. Outils natifs | Construire TexturePacker pour l'hôte avec `TARGET_POSIX` et ses bibliothèques de développement natives. |
| 6. Préfixe cible | Construire les dépendances Orbis hors du SDK et isoler CMake/pkg-config. |
| 7. Configuration | Générer les fichiers Ninja dans `build/kodi-configure/`, hors des sources. |
| 8. Kodi | Compiler Kodi avec les options minimales validées. |
| 9. Backend console | Implémenter et valider fenêtre, rendu, entrées et audio Orbis. |
| 10. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## Répertoires générés

- `upstream/kodi/` : checkout amont au commit verrouillé, puis patch appliqué par le script.
- `build/orbis-sdk-inspection/` : archive, SDK extrait et inventaire.
- `build/kodi-host-tools/` : outils natifs exécutés pendant la configuration et le build.
- `build/deps-orbis/` : préfixe des bibliothèques cibles, séparé du SDK.
- `build/kodi-configure/` : cache CMake, fichiers Ninja et journaux de configuration.

Ces répertoires sont ignorés par Git. Ils ne sont pas des sources du projet et ne doivent pas être versionnés.

## CI actuelle

Le workflow `Kodi Platform Prerequisites` installe les versions verrouillées de LLVM 18 et des bibliothèques natives TexturePacker, vérifie le bundle, récupère Kodi Omega 21.3 au commit verrouillé, vérifie et applique le patch Orbis, puis construit TexturePacker pour l'hôte. Il publie les journaux et un résumé explicite. Il ne lance pas la configuration CMake de Kodi : celle-ci a été tentée et s'arrête sur la dépendance obligatoire `ASS>=0.15.0`, absente du préfixe Orbis.

La chaîne de dépendances et l'isolation du préfixe cible sont suivies dans [l'issue #33](https://github.com/Nabouna32/Kodi-PS4/issues/33). Après leur construction, la CI reprendra la configuration CMake puis lancera `cmake --build` uniquement si la configuration passe.

La cible CMake Orbis réutilise la base POSIX sans activer les macros FreeBSD ni la pile Linux GBM/DRM. Elle ne fournit pas encore de backend fenêtre, de rendu, d'entrée ou d'audio Orbis. Une compilation éventuelle ne prouverait donc pas que Kodi est exécutable sur PS4.

## Références

- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](../toolchain/kodi-omega-21.3.lock)
- [Verrou outils natifs](../toolchain/native-tools.lock)
- [Toolchain](../toolchain/README.md)
- [Issue de suivi](https://github.com/Nabouna32/Kodi-PS4/issues/18)
