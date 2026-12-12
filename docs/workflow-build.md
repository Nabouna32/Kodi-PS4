# 🔁 Compilation de Kodi PS4

> Version : 2.46 | Dernière mise à jour : 2026-12-12 03:20 (Europe/Paris)

## Objectif

Configurer puis compiler Kodi Omega 21.3 pour Orbis OS avec le bundle `orbis-sdk-v1`. Chaque étape doit réussir avant d'activer la suivante.

## Méthode

- La CI utilise un runner Ubuntu 26.04 vierge et reconstruit les étapes depuis zéro.
- Les sources Kodi et le SDK sont épinglés et vérifiés avant utilisation.
- Les paquets APT hôtes, dont Ninja, sont verrouillés dans `toolchain/native-tools.lock` ; CMake 4.5.1 est verrouillé par SHA-256 dans `toolchain/host-binaries.lock`.
- Le PC et la CI utilisent Ubuntu 26.04 et les versions hôtes verrouillées. `toolchain/scripts/install-host-tools.sh` installe les paquets APT exacts et installe CMake 4.5.1 dans `/opt/kodi-host-tools/` après vérification SHA-256. Sur GitHub Actions, cette installation est répétée sur chaque runner éphémère ; sur le PC, elle persiste entre les builds. Les outils hôtes ne sont pas reconstruits depuis leurs sources pour les besoins de Kodi. Les outils hôtes précompilés requis (dont `flatc`) doivent être fournis par des paquets ou binaires officiels verrouillés ; les outils natifs propres à Kodi comme TexturePacker restent une catégorie distincte. L'identifiant HOST_TOOLCHAIN_ID identifie la toolchain active. Kodi conserve un cache CMake/Ninja unique dans `build/kodi/`, recréé automatiquement si l'identifiant change ; ce cache n'est pas un cache d'installation des outils.
- Les outils exécutés pendant le build Kodi sont compilés pour l'hôte ; ils ne doivent pas recevoir la toolchain Orbis.
- Le SDK conserve `CMAKE_SYSTEM_NAME=Generic`. Kodi reçoit une identité distincte `CORE_SYSTEM_NAME=orbis` via un wrapper propre au projet.
- Toute adaptation Kodi est un patch versionné, appliqué après vérification au commit amont exact ; le clone de référence n'est jamais édité directement.
- Les fonctionnalités optionnelles ne sont désactivées que lorsqu'elles sont réellement facultatives pour le profil visé.
- Le préfixe cible `build/deps-orbis/` reste hors du SDK et hors du contrôle de version.
- CMake et pkg-config recherchent les bibliothèques cibles dans ce préfixe ; les programmes restent recherchés sur l'hôte.
- Un lanceur pkg-config dédié nettoie les variables héritées et ne consulte que les fichiers .pc du préfixe dans le répertoire canonique `lib/pkgconfig`. Meson 1.10.1 est verrouillé ; aucun second chemin n'est recherché.
- Meson utilise le modèle officiel `toolchain/orbis.ini.in` livré dans le bundle vérifié. Le cross-file généré interdit le fallback CMake hôte et utilise le même lanceur pkg-config. Un patch HarfBuzz versionné force l'installation de ses fichiers .pc dans le seul répertoire cible lib/pkgconfig.
- La chaîne de dépendances du port suit les recettes Kodi Omega 21.3, avec un backport de sécurité ciblé pour OpenSSL 3.5.10 (la recette Omega 21.3 épingle 1.1.1w, désormais EOL) : zlib 1.3, libpng 1.6.37, Expat 2.4.9, BZip2 1.0.8, FreeType bootstrap, HarfBuzz, FreeType final, FriBidi 1.0.11, Fontconfig 2.14.0, libass 0.17.1, libcdio 0.80, OpenSSL 3.5.10, nghttp2 1.46.0, Curl 8.10.0 et SQLite3 3.39.4. Curl est statique avec TLS OpenSSL, HTTP/2 nghttp2, zlib et IPv6. NASM 3.01 est verrouillé comme outil hôte pour libass. TexturePacker et JsonSchemaBuilder sont des outils propres au code Kodi (pas des paquets hôtes Ubuntu) ; ils sont construits depuis les sources Kodi verrouillées pour Ubuntu 26.04 dans `build/kodi-host-tools`, puis fournis explicitement à CMake. Aucun binaire Orbis ne peut être exécuté sur l’hôte.
- Pour Kodi 21.3, les recettes internes restent privilégiées lorsqu’aucune recette externe Orbis équivalente n’existe : Spdlog, TagLib, TinyXML2, CrossGUID, Udfread, DVDRead et DVDNav. FlatBuffers 23.3.3 (headers), Fmt 9.1.0, Fstrcmp 0.7.D001, RapidJSON 1.1.0 et PCRE 8.45 utilisent leurs recettes externes Orbis verrouillées et cacheables ; `flatc` reste un outil hôte précompilé séparé. Les options internes FlatBuffers, Fmt, Fstrcmp, RapidJSON et PCRE sont désactivées explicitement dans le profil Orbis, y compris pour neutraliser les valeurs de cache héritées. Le CMake interne PCRE 8.45 utilise CMP0026=OLD, supprimée par CMake 4.5.1 ; la recette externe évite ce chemin.
- Les sous-projets CMake Orbis reçoivent explicitement `ORBIS_SDK_BUNDLE_ROOT` et `ORBIS_DEPS_PREFIX`. Leur `CMAKE_PREFIX_PATH` est limité au préfixe du sous-projet ; le préfixe externe est découvert via les racines du toolchain. Les projets CMake historiques reçoivent `CMAKE_POLICY_VERSION_MINIMUM=3.5`.
- Les archives Autotools sont construites avec `LDFLAGS=` après les tests `configure`, pour ne pas incorporer `crt1.o` ou `liborbis-compat.a` dans une archive statique. Udfread ne construit que la bibliothèque et ses headers, pas l'outil hôte `udfls` ; le module marque maintenant la cible interne comme trouvée et `ENABLE_UDFREAD=AUTO` devient `Yes`.
- Les adaptations Orbis ciblées sont versionnées : CrossGUID utilise `getentropy()` pour UUID v4 ; TinyXML2 sélectionne `fseeko`/`ftello` ; DVDRead ignore uniquement la détection de montage `fstab`, indisponible sur Orbis.
- Le test `test-kodi-feature-profile.sh` compare les options fonctionnelles `ENABLE_*` à la branche de base et contrôle la liste interne autorisée. Il garantit que cette stratégie ne change pas le profil fonctionnel existant.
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
| 10. Dépendances | Construire zlib 1.3, libpng 1.6.37, Expat 2.4.9, BZip2 1.0.8, FreeType bootstrap sans HarfBuzz, HarfBuzz 8.3.0, FreeType final, FriBidi 1.0.11, Fontconfig 2.14.0, libass 0.17.1, libcdio 0.80, OpenSSL 3.5.10, nghttp2 1.46.0, Curl 8.10.0 et SQLite3 3.39.4 dans des PR ciblées ; vérifier headers, archives et métadonnées à chaque étape. |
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

Le workflow `Kodi Platform Prerequisites` s'exécute sur Ubuntu 26.04. Il verrouille les outils hôtes, vérifie le bundle OrbisSDK, prépare le préfixe et le cross-file Meson, exécute les smoke tests ABI/isolation, reconstruit les dépendances externes et vérifie/applique le patch Kodi sur le commit amont verrouillé. Il exécute aussi `test-kodi-feature-profile.sh` : les options fonctionnelles non internes doivent rester identiques à `main`, tandis que les options internes attendues sont contrôlées explicitement.

La configuration CMake réelle de Kodi réussit localement avec CMake 4.5.1 et le préfixe build/deps-orbis/. Les dépendances externes PCRE, Fmt, Fstrcmp, FlatBuffers, RapidJSON et SQLite3 sont détectées depuis le préfixe ; les dépendances internes prévues par le profil sont construites. Le configure CMake FFmpeg valide les ABI C et C++ avec Clang 22.1.2 et une seule occurrence de crt1.o. Le configure Autoconf FFmpeg reçoit séparément les bibliothèques standard Orbis. FFmpeg 6.0.1 est configuré, compilé et installé dans build/kodi/build/lib/. L'issue #126 sélectionne maintenant GLES 3 et EGL depuis le bundle Mesa Orbis : CMake trouve OpenGLES/EGL, les commandes GUI portent HAS_GLES=3 et HAS_EGL=1, et les unités GUI/GLES/EGL ciblées compilent. La ligne de lien Kodi inclut GLESv2, EGL, Gallium, RADV et le zlib du bundle. Le build complet avait progressé jusqu'à 834/1366 puis s'était arrêté dans XBTFReader.cpp sur fseeko64 non déclaré. Le patch #128 utilise maintenant fseeko avec off_t Orbis 64 bits ; XBTFReader.cpp compile. Le build complet atteint ensuite 1176/1365 avant une erreur indépendante : struct statfs fourni par sys/statfs.h sur Orbis est integre dans le patch #131. Le window system natif Kodi reste à intégrer (#129). Le warning gate=unproven de l'OrbisSDK reste suivi dans #98.

Un banc d'essai CMake séparé a utilisé des placeholders explicitement réservés à SQLite3 et TinyXML historique pour générer les ExternalProjects internes, sans jamais les lier à Kodi. Il a compilé neuf archives statiques Orbis : Fstrcmp, Udfread, DVDRead, DVDNav, Fmt, Spdlog, TinyXML2, CrossGUID et TagLib. FlatBuffers et RapidJSON ont également franchi leurs étapes d'installation de headers. Les objets des neuf archives ont été vérifiés ELF64 x86-64 avec OS/ABI FreeBSD ; aucun objet CRT ou archive système n'est incorporé. Ce banc d'essai valide les recettes internes, pas Kodi. Le configure Kodi réel trouve maintenant SQLite3 depuis le préfixe externe ; le placeholder SQLite3 du banc interne ne sert qu'à générer les ExternalProjects.

PCRE 8.45 reste externe et est trouvé depuis le préfixe Orbis. La configuration réelle détecte également RapidJSON, SQLite3 3.39.4 et TinyXML 2.6.2_2 depuis le préfixe ; le configure complet réussit et génère build.ninja. Le graphe Ninja confirme l'absence des ExternalProjects Fmt, Fstrcmp, FlatBuffers, RapidJSON et PCRE. FFmpeg 6.0.1 est configuré, compilé et installé. Le backend GLES 3/EGL est désormais sélectionné et les unités GUI ciblées compilent. Le défaut fseeko64 de XBTFReader.cpp est corrigé dans #128 en utilisant fseeko avec off_t 64 bits ; l'objet compile et le build complet atteint 1176/1365 avant le défaut statfs de Filesystem.cpp (#131). L'intégration du window system natif est suivie dans #129. Deux avertissements indépendants restent visibles : dav1d absent signifie que l'FFmpeg interne n'inclut pas AV1 ; la version libcdio++ ne correspond pas à libcdio 0.80 et le binding C++ n'est pas utilisé. ENABLE_XSLT=OFF est déjà présent sur main : cette PR le conserve ; son activation demande un chantier distinct.

## Fmt 9.1.0 Orbis

L'issue #123 corrige l'ambiguïté de `isfinite` rencontrée dans `fmt/chrono.h` pendant l'instanciation des formateurs de durées de `RepositoryUpdater.cpp`. Le patch versionné `toolchain/patches/fmt/0001-disambiguate-integral-chrono-`isfinite`.patch` lie la surcharge chrono intégrale à `has_`isfinite`<T>::value`, afin que le fallback générique de `format.h` et la surcharge chrono ne soient jamais candidats simultanément. Le script de recette vérifie l'archive, applique le patch avec un marqueur d'empreinte, inclut cette empreinte dans l'identité du cache et contrôle l'applicabilité inverse lors des relances.

Le smoke Orbis teste Fmt 9.1.0, std::chrono::seconds et std::chrono::milliseconds. Validation locale : recette complète réussie, libfmt.a installée (238 408 octets, SHA-256 a0b8e9a907a184cebb873955ecefa450b20fb6901e504236d27684235056b19a), smoke ELF lié et compilation directe de RepositoryUpdater.cpp réussie avec le header externe patché. L'ELF smoke est vérifié avec readelf mais n'est pas exécuté sur PS4 réelle. FFmpeg 6.0.1 est configuré, compilé et installé après le correctif #124. La sélection GLES 3/EGL a ensuite permis de compiler les unités GUI ciblées ; le build complet est maintenant bloqué sur fseeko64 dans XBTFReader.cpp (#128), avant le chantier window system natif (#129).

## RapidJSON 1.1.0 Orbis

La recette Kodi Omega 21.3 verrouille RapidJSON 1.1.0 dans upstream/kodi/tools/depends/target/rapidjson/RAPIDJSON-VERSION, avec l’archive rapidjson-1.1.0.tar.gz et son SHA-512. Le verrou projet rapidjson-1.1.0.lock reprend la source, son empreinte et le commit Kodi de référence. RapidJSON est header-only : aucune archive cible n’est nécessaire.

Trois patches de la recette Kodi sont versionnés dans toolchain/patches/rapidjson/ : suppression des options hôte -march=native, chemin d’installation CMake canonique et installation conditionnelle de la documentation/exemples. Le patch Windows ARM64 est exclu, car il ne concerne pas Orbis. Le script toolchain/scripts/build-rapidjson-orbis.sh vérifie l’archive, l’empreinte agrégée des patches, leur applicabilité et l’identité du cache ; il configure avec la vraie toolchain Orbis, installe les headers et les fichiers RapidJSONConfig.cmake/version dans build/deps-orbis/.

Le smoke C++ reprend les API SAX rapidjson::Reader et rapidjson::Writer utilisées par Kodi dans JSONVariantParser.cpp et JSONVariantWriter.cpp. Il vérifie la détection exacte de RapidJSON 1.1.0 par find_package(CONFIG), compile et lie un ELF Orbis contrôlé avec readelf. Le test ne lance pas l’ELF sur PS4 réelle.

Le smoke RapidJSON valide les headers et les API SAX dans un ELF Orbis. Le configure Kodi réel trouve RapidJSON 1.1.0 via `RapidJSON_DIR` dans le préfixe externe ; `ENABLE_INTERNAL_RapidJSON=OFF` est confirmé dans le cache et aucun ExternalProject RapidJSON n’apparaît dans Ninja. La compilation des consommateurs Kodi reste à valider.

## Cache CI des dépendances Orbis

Le workflow `Kodi Platform Prerequisites` restaure et enregistre un cache GitHub Actions pour `build/sources/` et les éléments réutilisables du préfixe Orbis (`include`, `lib`, `share`, `etc`, wrapper pkg-config, cross-file Meson et `work/`). Les répertoires de logs, les artefacts de preuve, le SDK extrait, les outils hôtes et le cache CMake/Ninja de Kodi ne sont pas mis en cache.

La clé `orbis-deps-v1-ubuntu-26.04-*` est calculée à partir des fichiers de verrouillage, recettes de build, préparation du préfixe, scripts d'installation/vérification des outils hôtes, patches et toolchains CMake. Une modification de ces entrées invalide le cache : aucun préfixe de restauration approximatif n'est utilisé. Les scripts de dépendances continuent de vérifier les empreintes des sources, les identités de build, les chemins du SDK/préfixe, les artefacts installés et les smoke tests Orbis ; un cache restauré ne remplace aucune validation.

Les outils hôtes sont toujours installés et vérifiés sur chaque runner Ubuntu 26.04 neuf, avant la restauration du cache. Les builds CMake/Meson de dépendances réutilisent leurs répertoires `work/` lorsque leur identité verrouillée correspond. Le cache est enregistré uniquement après le succès complet du job.

Pour prouver la reproductibilité sans cache, lancer manuellement `Kodi Platform Prerequisites` avec `cache_mode=no-cache`. Le mode normal `cache` est utilisé par les PR, les pushes sur `main` et les lancements manuels par défaut. Le résumé du job indique le hit/miss et la taille des données préparées ; comparer les durées des étapes et le temps total sur plusieurs exécutions avant de quantifier le gain.

Le premier cache restauré a révélé une vérification trop stricte du type CMake `CMAKE_TOOLCHAIN_FILE` dans la recette nghttp2. Le contrôle vérifie désormais le chemin exact indépendamment du type de cache CMake ; les deux caches nghttp2 (build et smoke) restent vérifiés. Les actions cache utilisent la version v6 (Node 24).


## SQLite3 3.39.4 Orbis

La recette externe reproduit les patches et options du Makefile Kodi Omega 21.3. Elle installe uniquement la bibliothèque statique et les headers dans le préfixe Orbis, avec un fichier sqlite3.pc utilisé par FindSqlite3.cmake. Le smoke CMake vérifie la version exacte, les API de requête et de métadonnées de colonnes, et lie un ELF Orbis sans l'exécuter sur Linux ni sur PS4 réelle.

Le build local est réussi : `libsqlite3.a` est installée (2 122 344 octets, SHA-256 `c9e75a3a57c1ba3b66560bc92faa1a38c2f0b496db8d76e5545b0521aa83458d`) et le smoke ELF est lié (SHA-256 `86e110f74a621ff4ef555fef23c9e316154ea7472c1e2f4b6233d6515ec36798`). La configuration réelle Kodi détecte SQLite3 3.39.4 et TinyXML 2.6.2_2 depuis `build/deps-orbis/` et réussit entièrement. Le build Ninja attend la validation d’intégration complète après les bascules ciblées.

## TinyXML 2.6.2_2 Orbis

La recette Kodi Omega 21.3 fixe TinyXML 2.6.2_2 dans `toolchain/tinyxml-2.6.2_2.lock`, avec l’archive `tinyxml-2.6.2_2.tar.gz` et son SHA-512. Le suffixe `_2` est la révision de packaging Kodi ; `configure.ac` et `tinyxml.pc` annoncent la version bibliothèque `2.6.2`. Le script `toolchain/scripts/build-tinyxml-orbis.sh` suit le Makefile Kodi : `autoreconf -vif`, configuration croisée avec `--disable-shared`, puis compilation et installation de `src/` uniquement. Le programme hôte `xmltest` et les tests amont ne sont pas construits.

Les flags C++ suivent l’ordre du bundle Orbis : libc++ avant orbis-compat, puis les headers C du SDK, avec `orbis_prefix.h` pré-inclus et `-fshort-wchar`. Le cache de travail est lié au SDK, à `HOST_TOOLCHAIN_ID`, au verrou et à l’empreinte de la recette ; aucun cache incompatible n’est supprimé automatiquement. Le smoke CMake/Ninja utilise pkg-config, parse un document XML et lie un ELF Orbis. L’archive statique contient les quatre objets TinyXML attendus, vérifiés ELF64 FreeBSD ; l’exécutable smoke est contrôlé comme ELF64 avec `libkernel.so`, sans être exécuté sur PC ni PS4.

La configuration réelle Kodi a confirmé `TINYXML_LIBRARY` et `TINYXML_INCLUDE_DIR` dans `build/deps-orbis/` via le vrai `FindTinyXML.cmake`. Le configure complet réussit et génère `build/kodi/build.ninja`. Le graphe Ninja et la commande de liaison de `kodi.bin` confirment les recettes externes Fstrcmp, Fmt et PCRE ; FlatBuffers et RapidJSON sont consommés en headers externes. À cette étape historique, le configure FFmpeg échouait à cause de la double injection de crt1.o ; ce blocage a été corrigé et fusionné dans #124. L'état ultérieur du build est décrit dans le bilan courant plus haut.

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

## FFmpeg Orbis — transmission des bibliothèques standard

Le configure CMake imbriqué de FFmpeg reçoit la toolchain Orbis. Celle-ci définit CMAKE_C_STANDARD_LIBRARIES avec -lc -lkernel -lc++ et le crt1.o sélectionné. Le module Kodi FindFFMPEG.cmake concaténait également cette variable dans CMAKE_EXE_LINKER_FLAGS, provoquant deux occurrences du CRT pendant les try_compile C et C++.

Le patch toolchain/patches/kodi-omega-21.3-ffmpeg-link-flags.patch conserve la concaténation historique pour les plateformes autres qu'Orbis, mais laisse la toolchain Orbis fournir ses bibliothèques standard à leur emplacement CMake dédié. Le CRT reste donc présent une seule fois dans les liens d'exécutables ; aucune option de lien ni aucun objet de démarrage n'est supprimé du lien final. configure-kodi.sh réapplique les patches Kodi Orbis, FFmpeg, XBTFReader et Filesystem/statfs de façon idempotente, refuse tout changement amont hors patches connus et trace leurs empreintes SHA-256.

Validation locale #124 : try_compile C et C++ réussis ; CMAKE_EXE_LINKER_FLAGS ne contient plus crt1.o, et CMAKE_C_STANDARD_LIBRARIES reste transmis au test de lien ; le configure Autoconf FFmpeg reçoit séparément -lc -lkernel -lc++ et un seul crt1.o. FFmpeg 6.0.1 est configuré, compilé et installé : les huit archives statiques libavcodec, libavdevice, libavfilter, libavformat, libavutil, libpostproc, libswresample et libswscale sont présentes. Après activation du backend GLES 3/EGL dans #126, le build complet atteint 834/1366 et s'arrête dans XBTFReader.cpp sur fseeko64 non déclaré (#128). Le lien final et le fonctionnement sur PS4 restent à valider.
