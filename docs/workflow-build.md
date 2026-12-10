# 🔁 Compilation de Kodi PS4

> Version : 2.25 | Dernière mise à jour : 2026-12-10 21:50 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner Ubuntu 26.04 vierge et reconstruit les étapes depuis zéro.
- Les sources Kodi et le SDK sont épinglés et vérifiés avant utilisation.
- Les paquets APT hôtes, dont Ninja, sont verrouillés dans `toolchain/native-tools.lock` ; CMake 4.5.1 est verrouillé par SHA-256 dans `toolchain/host-binaries.lock`.
- Le PC et la CI utilisent Ubuntu 26.04, LLVM/Clang/LLD 22.1.2, CMake 4.5.1, Ninja 1.13.2, Meson 1.10.1, pkg-config 2.5.1, Python 3.14.4, GNU Make 4.4.1 et Autotools verrouillés pour les dépendances Autotools. `toolchain/scripts/install-host-tools.sh` installe et vérifie ces versions ; tout écart bloque le build. L'identifiant HOST_TOOLCHAIN_ID identifie la toolchain active. Kodi conserve un cache unique dans `build/kodi/`, recréé automatiquement si l'identifiant change ; les caches incompatibles ne sont jamais réutilisés.
- Les outils exécutés pendant le build Kodi sont compilés pour l'hôte ; ils ne doivent pas recevoir la toolchain Orbis.
- Le SDK conserve `CMAKE_SYSTEM_NAME=Generic`. Kodi reçoit une identité distincte `CORE_SYSTEM_NAME=orbis` via un wrapper propre au projet.
- Toute adaptation Kodi est un patch versionné, appliqué après vérification au commit amont exact ; le clone de référence n'est jamais édité directement.
- Les fonctionnalités optionnelles ne sont désactivées que lorsqu'elles sont réellement facultatives pour le profil visé.
- Le préfixe cible `build/deps-orbis/` reste hors du SDK et hors du contrôle de version.
- CMake et pkg-config recherchent les bibliothèques cibles dans ce préfixe ; les programmes restent recherchés sur l'hôte.
- Un lanceur pkg-config dédié nettoie les variables héritées et ne consulte que les fichiers .pc du préfixe dans le répertoire canonique `lib/pkgconfig`. Meson 1.10.1 est verrouillé ; aucun second chemin n'est recherché.
- Meson utilise le modèle officiel `toolchain/orbis.ini.in` livré dans le bundle vérifié. Le cross-file généré interdit le fallback CMake hôte et utilise le même lanceur pkg-config. Un patch HarfBuzz versionné force l'installation de ses fichiers .pc dans le seul répertoire cible lib/pkgconfig.
- La chaîne de dépendances du port suit les recettes Kodi Omega 21.3, avec un backport de sécurité ciblé pour OpenSSL 3.5.10 (la recette Omega 21.3 épingle 1.1.1w, désormais EOL) : zlib 1.3, libpng 1.6.37, Expat 2.4.9 (prérequis de Fontconfig), BZip2 1.0.8, FreeType 2.13.2 bootstrap sans HarfBuzz, HarfBuzz 8.3.0, FreeType final avec BZip2 et HarfBuzz, puis FriBidi 1.0.11, Fontconfig 2.14.0, libass 0.17.1, libcdio 0.80, OpenSSL 3.5.10 (profil statique, patch IPv6 Orbis, SOURCE_DATE_EPOCH reproductible), nghttp2 1.46.0 (bibliothèque statique seule, smoke ELF Orbis) et Curl 8.10.0. NASM 3.01 est verrouillé comme outil hôte pour les routines assembleur de libass. Autoconf 2.72, Automake 1.18.1, Gettext 0.23.2 et Libtool 2.5.4 sont verrouillés pour régénérer libcdio.
- Un smoke test configure et compile un programme C++ avec la vraie toolchain CMake Orbis ; il contrôle l'ELF et l'ABI 16 bits sans exécuter le programme sur PS4.
- La configuration CMake est lancée même si une dépendance cible est absente : CMake doit révéler le premier blocage réel. Aucun pré-contrôle spécifique à libass ne préempte le diagnostic.
- La configuration CMake et la compilation Ninja sont deux validations distinctes : Ninja ne démarre qu’après une configuration réussie.
- Le checkout amont est réutilisé uniquement si son commit verrouillé, son remote et son patch versionné sont conformes. Le cache CMake/Ninja Kodi unique est `build/kodi/` et reste incrémental tant que la toolchain est identique.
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
| 6. Diagnostic CMake | Lancer CMake même si des dépendances sont absentes et relever les erreurs réelles ; ne pas pré-filtrer libass. |
| 7. Kodi | Récupérer le commit amont verrouillé et vérifier son SHA. |
| 8. Plateforme | Appliquer le patch Orbis versionné et vérifier sa propreté. |
| 9. Outils natifs | Construire TexturePacker pour l'hôte avec `TARGET_POSIX` et ses bibliothèques natives. |
| 10. Dépendances | Construire zlib 1.3, libpng 1.6.37, Expat 2.4.9, BZip2 1.0.8, FreeType bootstrap sans HarfBuzz, HarfBuzz 8.3.0, FreeType final, FriBidi 1.0.11, Fontconfig 2.14.0, libass 0.17.1, libcdio 0.80, OpenSSL 3.5.10, nghttp2 1.46.0 et Curl 8.10.0 dans des PR ciblées ; vérifier headers, archives et métadonnées à chaque étape. |
| 11. Configuration | Lancer `bash toolchain/scripts/configure-kodi.sh configure` ; générer le cache CMake et `build.ninja` dans `build/kodi/`. |
| 12. Kodi | Après configuration réussie, lancer `bash toolchain/scripts/build-kodi.sh` pour compiler avec Ninja dans `build/kodi/`. |
| 13. Backend console | Implémenter et valider fenêtre, rendu, entrées et audio Orbis. |
| 14. Packaging | Préparer et valider un PKG à partir des fichiers réellement disponibles. |

## Répertoires générés

- `upstream/kodi/` : checkout amont au commit verrouillé, puis patch appliqué par le script.
- `build/orbis-sdk-inspection/` : archive, SDK extrait et inventaire.
- `build/kodi-host-tools/` : outils natifs exécutés pendant la configuration et le build.
- `build/deps-orbis/` : préfixe des bibliothèques cibles, wrapper pkg-config, cross-file Meson et journaux de contrôle.
- `build/smoke/orbis-sdk-kodi-abi-<HOST_TOOLCHAIN_ID>/` : configuration et compilation du smoke test ABI C++.
- `build/kodi/` : cache CMake unique, fichiers Ninja, `configure.log`, `build.log` et résumé. Le répertoire est réutilisé pour les builds incrémentaux.

Ces répertoires sont ignorés par Git. Ils ne sont pas des sources du projet et ne doivent pas être versionnés.

## CI actuelle

Le workflow `Kodi Platform Prerequisites` exécute `toolchain/scripts/install-host-tools.sh` : il installe les paquets hôtes verrouillés, télécharge CMake 4.5.1 avec SHA-256 vérifié et installe Ninja 1.13.2 depuis le paquet Ubuntu verrouillé, puis vérifie l'environnement avant le build. Il vérifie le bundle, prépare le préfixe et le cross-file Meson à partir du modèle officiel, configure et compile le smoke test ABI avec la vraie toolchain CMake Orbis, exécute les contrôles négatifs d'isolation CMake/pkg-config/Meson, récupère ou vérifie le checkout Kodi Omega 21.3 au commit verrouillé, vérifie et applique une seule fois le patch Orbis, puis construit TexturePacker pour l'hôte. La CI valide cette préparation ; la configuration CMake complète et le build Ninja Kodi sont lancés localement lorsque le diagnostic est requis et les dépendances se résolvent.

La CI construit zlib 1.3, libpng 1.6.37, Expat 2.4.9 (prérequis de Fontconfig), BZip2 1.0.8, FreeType 2.13.2 bootstrap sans HarfBuzz, HarfBuzz 8.3.0 avec `freetype=enabled`, FreeType final avec BZip2 et HarfBuzz obligatoires, puis FriBidi 1.0.11, Fontconfig 2.14.0 et libass 0.17.1, conformément aux recettes Kodi 21.3, sauf OpenSSL 3.5.10 qui remplace le 1.1.1w EOL. NASM 3.01 est verrouillé comme outil hôte pour les sources assembleur libass. Chaque bibliothèque est compilée depuis son archive verrouillée et liée dans un smoke ELF Orbis. Expat active explicitement XML_DEV_URANDOM : CMAKE_SYSTEM_NAME=Generic ne définit pas la condition CMake UNIX, alors que la recette Unix amont active cette source d’entropie sécurisée. zlib est construit avant libpng, qui est lui-même un prérequis direct de libass ; le nom de son archive statique est fixé à libz.a, attendu par la recette Kodi malgré CMAKE_SYSTEM_NAME=Generic. Les smoke tests HarfBuzz et FreeType final lient explicitement BZip2, requis transitivement par FreeType. La CI reconstruit aussi libass, libcdio et OpenSSL 3.5.10, puis lie leurs smoke ELF Orbis. nghttp2 1.46.0 est reconstruit après OpenSSL ; sa recette CMake désactive les applications, outils HPACK, exemples, bindings Python et bibliothèque partagée, et ne conserve que libnghttp2.a, ses headers et libnghttp2.pc. Le minimum de politique CMake 3.5 est relevé via CMAKE_POLICY_VERSION_MINIMUM=3.5, sans patcher les sources amont. Elle ne lance pas encore la configuration CMake complète ni le build Ninja Kodi : elle valide le socle et la chaîne de dépendances. En local, CMake est volontairement lancé sans pré-contrôle spécifique à libass pour révéler les dépendances manquantes.

La chaîne de dépendances reste suivie dans [l'issue #33](https://github.com/Nabouna32/Kodi-PS4/issues/33). Le prérequis commun d'isolation CMake/pkg-config/Meson est suivi dans [l'issue #34](https://github.com/Nabouna32/Kodi-PS4/issues/34). zlib, libpng, Expat, BZip2, FreeType bootstrap, HarfBuzz, FreeType final, FriBidi, Fontconfig, libass et libcdio sont construits par des scripts distincts ; chaque dépendance conserve son cache et son smoke test dédiés. libass et libcdio 0.80 sont construits dans leurs PR dédiées ; CMake détecte maintenant Cdio et s’arrête sur Curl. Les issues #66, #67 et #68 suivent OpenSSL, nghttp2 et Curl. OpenSSL 3.5.10 et nghttp2 1.46.0 sont construits, installés et liés dans leurs smoke ELF Orbis ; Curl 8.10.0 reste à construire dans l'issue #68. La configuration Kodi retrouve ASS et Cdio mais bloque toujours sur Curl (CURL_LIBRARY / CURL_INCLUDE_DIR absents). La configuration Kodi et le build Ninja sont deux étapes locales distinctes : corriger les erreurs remontées par CMake, puis lancer Ninja seulement après une configuration réussie. Pour un développeur, les deux commandes sont `bash toolchain/scripts/configure-kodi.sh configure` puis `bash toolchain/scripts/build-kodi.sh` ; les scripts préparent les outils, réutilisent le cache `build/kodi/` et conservent les journaux.

La cible CMake Orbis réutilise la base POSIX sans activer les macros FreeBSD ni la pile Linux GBM/DRM. Le SDK impose actuellement CMAKE_SYSTEM_NAME=Generic ; Kodi reçoit séparément CORE_SYSTEM_NAME=orbis. L'étude d'un module CMake Platform/Orbis.cmake est suivie dans l'issue #59 ; aucun renommage n'est appliqué avant validation des tests du compilateur et des règles plateforme. Elle ne fournit pas encore de backend fenêtre, de rendu, d'entrée ou d'audio Orbis. Une compilation éventuelle ne prouverait donc pas que Kodi est exécutable sur PS4.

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
