# 🔁 Compilation de Kodi PS4

> Version : 1.9 | Dernière mise à jour : 2026-12-09 16:25 (Europe/Paris)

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
- Le profil initial désactive les fonctionnalités optionnelles qui ne sont pas requises pour établir la chaîne de compilation ; elles seront réactivées une par une lorsqu'elles seront nécessaires.
- La configuration CMake et la compilation sont deux validations distinctes.
- Une erreur observée est corrigée à sa cause, dans une PR ciblée.
- Les builds locaux, lorsqu'ils sont disponibles, peuvent rester incrémentaux.
- Une CI verte ne valide que les commandes réellement exécutées ; le fonctionnement sur PS4 nécessite un test matériel.

## Étapes

| Étape | Validation |
| --- | --- |
| 1. OrbisSDK | Télécharger l'archive épinglée, vérifier SHA-256, exécuter `verify.sh`, inventorier son contenu. |
| 2. Toolchain | Installer LLVM 18, vérifier les outils hôtes et charger la toolchain de base du bundle. |
| 3. Kodi | Récupérer le commit amont verrouillé et vérifier son SHA. |
| 4. Plateforme | Appliquer le patch Orbis versionné et sélectionner l'identité CMake Orbis. |
| 5. Outils natifs | Construire TexturePacker pour l'hôte avec `TARGET_POSIX` et ses bibliothèques de développement natives. |
| 6. Configuration | Générer les fichiers Ninja dans `build/kodi-configure/`, hors des sources. |
| 7. Dépendances | Construire uniquement les dépendances exigées, une par une. |
| 8. Kodi | Compiler Kodi avec les options minimales validées. |
| 9. Backend console | Implémenter et valider fenêtre, rendu, entrées et audio Orbis. |
| 10. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## Répertoires générés

- `upstream/kodi/` : checkout amont au commit verrouillé, puis patch appliqué par le script.
- `build/orbis-sdk-inspection/` : archive, SDK extrait et inventaire.
- `build/kodi-host-tools/` : outils natifs exécutés pendant la configuration et le build.
- `build/kodi-configure/` : cache CMake, fichiers Ninja et journaux de configuration.

Ces répertoires sont ignorés par Git. Ils ne sont pas des sources du projet et ne doivent pas être versionnés.

## CI

Le workflow `Kodi Configure` installe les versions verrouillées de LLVM 18 et des bibliothèques natives TexturePacker, vérifie le bundle, récupère Kodi Omega 21.3, vérifie et applique le patch Orbis, construit TexturePacker avec Clang hôte et `TARGET_POSIX`, puis exécute uniquement la configuration CMake cible. XSLT est désactivé dans le profil initial. Le patch protège également `FindASS.cmake` contre l'appel à `set_target_properties` sur une cible pkg-config absente lorsque libass n'est pas installé. La CI publie les journaux même si une étape échoue ; elle ne lance pas `cmake --build` pour Kodi.

La cible CMake Orbis réutilise la base POSIX sans activer les macros FreeBSD ni la pile Linux GBM/DRM. Elle ne fournit pas encore de backend fenêtre, de rendu, d'entrée ou d'audio Orbis. Une compilation éventuelle ne prouverait donc pas que Kodi est exécutable sur PS4.

## Références

- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](../toolchain/kodi-omega-21.3.lock)
- [Verrou outils natifs](../toolchain/native-tools.lock)
- [Toolchain](../toolchain/README.md)
- [Issue de suivi](https://github.com/Nabouna32/Kodi-PS4/issues/18)
