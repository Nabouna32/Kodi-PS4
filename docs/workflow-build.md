# 🔁 Compilation de Kodi PS4

> Version : 2.28 | Dernière mise à jour : 2026-12-11 06:12 (Europe/Paris)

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
- La chaîne de dépendances du port suit les recettes Kodi Omega 21.3, avec un backport de sécurité ciblé pour OpenSSL 3.5.10 (la recette Omega 21.3 épingle 1.1.1w, désormais EOL) : zlib 1.3, libpng 1.6.37, Expat 2.4.9, BZip2 1.0.8, FreeType bootstrap, HarfBuzz, FreeType final, FriBidi 1.0.11, Fontconfig 2.14.0, libass 0.17.1, libcdio 0.80, OpenSSL 3.5.10, nghttp2 1.46.0 et Curl 8.10.0. Curl est statique avec TLS OpenSSL, HTTP/2 nghttp2, zlib et IPv6. NASM 3.01 est verrouillé comme outil hôte pour libass.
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

La CI reconstruit aussi OpenSSL 3.5.10, nghttp2 1.46.0, Curl 8.10.0, FlatBuffers 23.3.3, Fmt 9.1.0, Fstrcmp 0.7.D001, LZO2 2.10, PCRE 8.45 et RapidJSON 1.1.0 dans l’ordre des dépendances. Les sept patches PCRE provenant du commit Kodi verrouillé sont versionnés dans le dépôt afin que la construction PCRE reste autonome avant le checkout Kodi en CI. Curl est configuré en statique avec OpenSSL, nghttp2, zlib et IPv6 ; le patch Orbis SOL_IP vers IPPROTO_IP et le patch pkg-config repris de Kodi sont versionnés. Chaque bibliothèque est compilée depuis son archive verrouillée et liée dans un smoke ELF Orbis. Le smoke Curl utilise FindCURL, FindOpenSSL et FindZLIB, vérifie les dépendances transitives et lie TLS/HTTP2 dans un ELF Orbis. La configuration CMake Kodi détecte PCRE 8.45 puis RapidJSON 1.1.0 depuis le préfixe Orbis ; le blocage suivant observé est Spdlog 1.10.0 (SPDLOG_LIBRARY et SPDLOG_INCLUDE_DIR absents). La configuration reste incomplète et Ninja Kodi n’est pas lancé.

La chaîne de dépendances reste suivie dans l'issue #33 et le prérequis commun d'isolation CMake/pkg-config/Meson dans l'issue #34. Les bibliothèques cibles sont construites par des scripts distincts avec caches et smoke tests dédiés. OpenSSL 3.5.10, nghttp2 1.46.0, Curl 8.10.0, FlatBuffers 23.3.3, Fmt 9.1.0, Fstrcmp 0.7.D001, LZO2 2.10, PCRE 8.45 (C, C++ et POSIX) et RapidJSON 1.1.0 sont compilés/installés et validés par leurs smoke ELF Orbis. CMake Kodi détecte PCRE 8.45 puis RapidJSON 1.1.0 ; le blocage suivant est Spdlog 1.10.0 (SPDLOG_LIBRARY et SPDLOG_INCLUDE_DIR absents). Ninja Kodi n'est pas lancé. La configuration Kodi et le build Ninja restent deux étapes distinctes : lancer Ninja seulement après une configuration réussie.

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


## RapidJSON 1.1.0 Orbis

La recette Kodi Omega 21.3 verrouille RapidJSON 1.1.0 dans upstream/kodi/tools/depends/target/rapidjson/RAPIDJSON-VERSION, avec l’archive rapidjson-1.1.0.tar.gz et son SHA-512. Le verrou projet rapidjson-1.1.0.lock reprend la source, son empreinte et le commit Kodi de référence. RapidJSON est header-only : aucune archive cible n’est nécessaire.

Trois patches de la recette Kodi sont versionnés dans toolchain/patches/rapidjson/ : suppression des options hôte -march=native, chemin d’installation CMake canonique et installation conditionnelle de la documentation/exemples. Le patch Windows ARM64 est exclu, car il ne concerne pas Orbis. Le script toolchain/scripts/build-rapidjson-orbis.sh vérifie l’archive, l’empreinte agrégée des patches, leur applicabilité et l’identité du cache ; il configure avec la vraie toolchain Orbis, installe les headers et les fichiers RapidJSONConfig.cmake/version dans build/deps-orbis/.

Le smoke C++ reprend les API SAX rapidjson::Reader et rapidjson::Writer utilisées par Kodi dans JSONVariantParser.cpp et JSONVariantWriter.cpp. Il vérifie la détection exacte de RapidJSON 1.1.0 par find_package(CONFIG), compile et lie un ELF Orbis contrôlé avec readelf. Le test ne lance pas l’ELF sur PS4 réelle.

La configuration CMake réelle de Kodi détecte maintenant RapidJSON 1.1.0 depuis le préfixe cible. Le blocage obligatoire suivant est Spdlog 1.10.0 (SPDLOG_LIBRARY et SPDLOG_INCLUDE_DIR absents). Ninja Kodi n’a pas été lancé : la configuration CMake reste incomplète.
