# 🔁 Compilation de Kodi PS4

> Version : 2.11 | Dernière mise à jour : 2026-12-10 09:52 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner Ubuntu 26.04 vierge et reconstruit les étapes depuis zéro.
- Les sources Kodi et le SDK sont épinglés et vérifiés avant utilisation.
- Les paquets APT hôtes, dont Ninja, sont verrouillés dans `toolchain/native-tools.lock` ; CMake 4.5.1 est verrouillé par SHA-256 dans `toolchain/host-binaries.lock`.
- Le PC et la CI utilisent Ubuntu 26.04, LLVM/Clang/LLD 22.1.2, CMake 4.5.1, Ninja 1.13.2, Meson 1.10.1, pkg-config 2.5.1, Python 3.14.4 et GNU Make 4.4.1. `toolchain/scripts/install-host-tools.sh` installe et vérifie ces versions ; tout écart bloque le build. L'identifiant HOST_TOOLCHAIN_ID sépare les caches par toolchain sans supprimer les anciens.
- Les outils exécutés pendant le build Kodi sont compilés pour l'hôte ; ils ne doivent pas recevoir la toolchain Orbis.
- Le SDK conserve `CMAKE_SYSTEM_NAME=Generic`. Kodi reçoit une identité distincte `CORE_SYSTEM_NAME=orbis` via un wrapper propre au projet.
- Toute adaptation Kodi est un patch versionné, appliqué après vérification au commit amont exact ; le clone de référence n'est jamais édité directement.
- Les fonctionnalités optionnelles ne sont désactivées que lorsqu'elles sont réellement facultatives pour le profil visé.
- Le préfixe cible `build/deps-orbis/` reste hors du SDK et hors du contrôle de version.
- CMake et pkg-config recherchent les bibliothèques cibles dans ce préfixe ; les programmes restent recherchés sur l'hôte.
- Un lanceur pkg-config dédié nettoie les variables héritées et ne consulte que les fichiers .pc du préfixe dans le répertoire canonique `lib/pkgconfig`. Meson 1.10.1 est verrouillé ; aucun second chemin n'est recherché.
- Meson utilise le modèle officiel `toolchain/orbis.ini.in` livré dans le bundle vérifié. Le cross-file généré interdit le fallback CMake hôte et utilise le même lanceur pkg-config. Un patch HarfBuzz versionné force l'installation de ses fichiers .pc dans le seul répertoire cible lib/pkgconfig.
- La chaîne amont est explicite : BZip2 1.0.8, FreeType 2.13.2 bootstrap sans HarfBuzz, HarfBuzz 8.3.0, FreeType final avec BZip2 et HarfBuzz, puis FriBidi 1.0.11 avant libass.
- Un smoke test configure et compile un programme C++ avec la vraie toolchain CMake Orbis ; il contrôle l'ELF et l'ABI 16 bits sans exécuter le programme sur PS4.
- Le mode de configuration normal exige `libass.a` et `libass.pc` avant tout checkout Kodi ; une absence bloque sans créer de source ni de build Kodi.
- La configuration CMake et la compilation sont deux validations distinctes.
- Une erreur observée est corrigée à sa cause, dans une PR ciblée.
- Une CI verte ne valide que les commandes réellement exécutées ; le fonctionnement sur PS4 nécessite un test matériel.

## Étapes

| Étape | Validation |
| --- | --- |
| 1. OrbisSDK | Télécharger l'archive épinglée, vérifier SHA-256, exécuter `verify.sh`, inventorier son contenu. |
| 2. Toolchain | Exécuter `bash toolchain/scripts/install-host-tools.sh` ; les versions exactes des outils hôtes sont vérifiées avant chaque build. |
| 3. Préfixe | Créer `build/deps-orbis/` hors du SDK et générer le cross-file Meson officiel. |
| 4. CMake/ABI | Configurer et compiler le smoke test C++ avec la vraie toolchain Orbis ; vérifier ELF, libkernel et wchar_t 16 bits. |
| 5. Isolation | Tester les recherches CMake/pkg-config/Meson avec des paquets factices hôte et cible. |
| 6. Garde-fou | Vérifier que la configuration refuse de démarrer avant le checkout Kodi si libass est absent. |
| 7. Kodi | Récupérer le commit amont verrouillé et vérifier son SHA. |
| 8. Plateforme | Appliquer le patch Orbis versionné et vérifier sa propreté. |
| 9. Outils natifs | Construire TexturePacker pour l'hôte avec `TARGET_POSIX` et ses bibliothèques natives. |
| 10. Dépendances | Construire BZip2 1.0.8, FreeType bootstrap sans HarfBuzz, HarfBuzz 8.3.0, FreeType final, FriBidi 1.0.11 et libass dans des PR ciblées ; vérifier headers, archives et métadonnées à chaque étape. |
| 11. Configuration | Générer les fichiers Ninja dans `build/kodi-configure/` après installation de libass. |
| 12. Kodi | Compiler Kodi avec les options minimales validées. |
| 13. Backend console | Implémenter et valider fenêtre, rendu, entrées et audio Orbis. |
| 14. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## Répertoires générés

- `upstream/kodi/` : checkout amont au commit verrouillé, puis patch appliqué par le script.
- `build/orbis-sdk-inspection/` : archive, SDK extrait et inventaire.
- `build/kodi-host-tools/` : outils natifs exécutés pendant la configuration et le build.
- `build/deps-orbis/` : préfixe des bibliothèques cibles, wrapper pkg-config, cross-file Meson et journaux de contrôle.
- `build/smoke/orbis-sdk-kodi-abi-<HOST_TOOLCHAIN_ID>/` : configuration et compilation du smoke test ABI C++.
- `build/kodi-configure/` : cache CMake, fichiers Ninja et journaux de configuration.

Ces répertoires sont ignorés par Git. Ils ne sont pas des sources du projet et ne doivent pas être versionnés.

## CI actuelle

Le workflow `Kodi Platform Prerequisites` exécute `toolchain/scripts/install-host-tools.sh` : il installe les paquets hôtes verrouillés, télécharge CMake 4.5.1 avec SHA-256 vérifié et installe Ninja 1.13.2 depuis le paquet Ubuntu verrouillé, puis vérifie l'environnement avant le build. Il vérifie le bundle, prépare le préfixe et le cross-file Meson à partir du modèle officiel, configure et compile le smoke test ABI avec la vraie toolchain CMake Orbis, exécute les contrôles négatifs d'isolation CMake/pkg-config/Meson, vérifie que l'absence de libass bloque la configuration avant tout checkout Kodi, récupère ensuite Kodi Omega 21.3 au commit verrouillé, vérifie et applique le patch Orbis, puis construit TexturePacker pour l'hôte.

La CI construit BZip2 1.0.8, FreeType 2.13.2 bootstrap sans HarfBuzz, HarfBuzz 8.3.0 avec `freetype=enabled`, FreeType final avec BZip2 et HarfBuzz obligatoires, puis FriBidi 1.0.11, conformément aux recettes Kodi 21.3. Chaque bibliothèque est compilée depuis son archive verrouillée et liée dans un smoke ELF Orbis. Les smoke tests HarfBuzz et FreeType final lient explicitement BZip2, requis transitivement par FreeType. La CI ne lance pas la configuration CMake de Kodi, qui reste bloquée par l'absence de libass Orbis. Le mode de configuration normal exige `libass.a` et `libass.pc` avant de cloner Kodi ou de lancer CMake.

La chaîne de dépendances reste suivie dans [l'issue #33](https://github.com/Nabouna32/Kodi-PS4/issues/33). Le prérequis commun d'isolation CMake/pkg-config/Meson est suivi dans [l'issue #34](https://github.com/Nabouna32/Kodi-PS4/issues/34). FreeType bootstrap, HarfBuzz, FreeType final et FriBidi sont construits par des scripts distincts ; chaque dépendance conserve son cache et son smoke test dédiés. libass reste suivi dans une PR séparée. La CI reprendra la configuration Kodi puis lancera `cmake --build` uniquement lorsque toutes les dépendances cibles seront installées.

La cible CMake Orbis réutilise la base POSIX sans activer les macros FreeBSD ni la pile Linux GBM/DRM. Elle ne fournit pas encore de backend fenêtre, de rendu, d'entrée ou d'audio Orbis. Une compilation éventuelle ne prouverait donc pas que Kodi est exécutable sur PS4.

## Références

- [Verrou OrbisSDK](../toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](../toolchain/kodi-omega-21.3.lock)
- [Verrou outils natifs](../toolchain/native-tools.lock)
- [Verrou binaires hôtes](../toolchain/host-binaries.lock)
- [Alignement PC/CI](https://github.com/Nabouna32/Kodi-PS4/issues/46)
- [Toolchain](../toolchain/README.md)
- [Issue de suivi](https://github.com/Nabouna32/Kodi-PS4/issues/18)
- [Préfixe de dépendances](https://github.com/Nabouna32/Kodi-PS4/issues/33)
- [Isolation du préfixe](https://github.com/Nabouna32/Kodi-PS4/issues/34)
