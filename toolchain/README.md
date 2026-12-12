# 🧰 OrbisSDK

> Version : 1.53 | Dernière mise à jour : 2026-12-12 10:15 (Europe/Paris)

## Bundle

Le projet utilise le bundle officiel `orbis-sdk-v1`, défini dans [`orbis-sdk-v1.lock`](orbis-sdk-v1.lock). La version de l'archive et son SHA-256 sont la référence unique.

Téléchargement : [release orbis-sdk-v1](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

Après extraction, le bundle expose `verify.sh` à sa racine. La CI exécute ce contrôle et inventorie son contenu avant toute préparation Kodi.

## Toolchain

La toolchain partagée du projet est [`cmake/orbis-sdk-base.cmake`](cmake/orbis-sdk-base.cmake). Elle sélectionne les composants du bundle vérifié et impose l'ABI C++ Orbis avec `wchar_t` sur 16 bits. Le fichier CMake fournisseur reste dans le bundle SDK.

La configuration Kodi utilise [`cmake/kodi-orbis.cmake`](cmake/kodi-orbis.cmake), un wrapper propre au projet. Il conserve `CMAKE_SYSTEM_NAME=Generic` défini par le SDK et définit séparément `CORE_SYSTEM_NAME=orbis` et `CORE_PLATFORM_NAME=orbis` pour Kodi. Le toolchain fournisseur et ses fichiers ne sont pas modifiés.

Le bundle fournit les bibliothèques et en-têtes PS4, mais pas les outils hôtes. Le PC et la CI installent le même jeu verrouillé : LLVM/Clang/LLD 22.1.2, CMake 4.5.1, Ninja 1.13.2, Meson 1.10.1, pkg-config 2.5.1, Python 3.14.4, GNU Make 4.4.1, NASM 3.01, gperf 3.3 et les outils Autotools verrouillés (Autoconf 2.72, Automake 1.18.1, Gettext 0.23.2, Libtool 2.5.4). TexturePacker et JsonSchemaBuilder sont construits séparément avec ces outils hôtes dans `build/kodi-host-tools` ; le profil fournit explicitement les exécutables natifs à CMake.

## Environnement hôte verrouillé

L'environnement de référence local et CI est Ubuntu 26.04. Les versions des paquets APT sont épinglées dans `native-tools.lock`, dont Ninja ; CMake 4.5.1 est verrouillé dans `host-binaries.lock` avec son URL officielle et son SHA-256.

| Outil | Version |
| --- | --- |
| Clang / LLVM / LLD | 22.1.2 |
| CMake | 4.5.1 |
| Ninja | 1.13.2 |
| Meson | 1.10.1 |
| pkg-config | 2.5.1 |
| Python | 3.14.4 |
| GNU Make | 4.4.1 |
| NASM | 3.01 |
| gperf | 3.3 |
| Autoconf | 2.72 |
| Automake | 1.18.1 |
| Gettext | 0.23.2 |
| Libtool / libtoolize | 2.5.4 |

Sur un poste Ubuntu 26.04, exécuter :

```bash
bash toolchain/scripts/install-host-tools.sh
```

Le script installe les paquets APT exacts, télécharge CMake 4.5.1 si nécessaire, vérifie son SHA-256 et l'installe durablement dans `/opt/kodi-host-tools/cmake-4.5.1-linux-x86_64/`. Il valide ensuite les versions réellement résolues dans le PATH et exporte un identifiant HOST_TOOLCHAIN_ID dérivé des versions verrouillées. Sur un runner GitHub Actions éphémère, l'installation est effectuée à chaque job ; sur le PC Ubuntu local, les outils restent installés entre les builds. Les répertoires de compilation sont suffixés par cet identifiant : un cache d'une autre toolchain n'est jamais réutilisé. Les anciens caches sont retirés de l'environnement actif et les scripts recréent les répertoires correspondant à la toolchain courante. Chaque script de build source `scripts/host-tools-env.sh` et refuse de continuer si Ubuntu ou un outil ne correspond aux verrous. Aucun fallback de version ni second répertoire pkg-config n'est accepté. Les fichiers `*.lock`, `*.sh` et `*.patch` sont forcés en LF par `.gitattributes` : les fins de ligne CRLF injectées par `core.autocrlf` sous Windows cassent les valeurs AWK et l’exécution Bash (`set -o pipefail`). Le test du profil refuse les deux cas. Le checkout Kodi verrouillé reçoit aussi `core.autocrlf=false` et `core.eol=lf` localement, puis ses fichiers suivis sont réécrits en LF uniquement après vérification que le worktree est propre ; aucune configuration Git globale n’est modifiée. Les patches appliqués à Kodi sont eux aussi normalisés en LF afin que `git apply` ne compare pas des hunks LF à des sources CRLF.

La CI utilise le même script d'installation sur `ubuntu-26.04`. Les outils hôtes sont installés, jamais reconstruits depuis leurs sources dans le workflow. Les exécutables hôtes requis par Kodi (par exemple `flatc`) doivent être obtenus depuis un paquet ou binaire officiel précompilé, verrouillé et vérifié ; TexturePacker est un outil natif propre à Kodi et reste traité séparément. Si l'image du runner évolue, le build échoue explicitement au lieu de basculer silencieusement vers un autre outil.

## Préfixe de dépendances Orbis

Les bibliothèques tierces ciblant la PS4 sont installées dans `build/deps-orbis/`, hors du bundle SDK. Le chemin peut être redéfini par `ORBIS_DEPS_PREFIX` ; aucun chemin personnel n'est imposé. Le répertoire `build/` est ignoré par Git.

Le script `scripts/prepare-orbis-deps.sh` vérifie les composants attendus du bundle puis génère `build/deps-orbis/meson/orbis.ini` à partir du modèle officiel `toolchain/orbis.ini.in` livré dans le bundle verrouillé. Il remplace uniquement les chemins d'outils, du SDK, de l'overlay et du préfixe ; le modèle fournisseur n'est jamais modifié. Le modèle garde `cmake = 'false'` pour interdire à Meson de retomber sur les configurations CMake des bibliothèques hôtes.

Le script génère aussi `build/deps-orbis/bin/orbis-pkg-config`. Ce lanceur utilise le binaire pkg-config hôte mais supprime systématiquement `PKG_CONFIG_PATH` et `PKG_CONFIG_SYSROOT_DIR`, puis impose uniquement `build/deps-orbis/lib/pkgconfig`. Le cross-file Meson et CMake utilisent ce même répertoire canonique ; Meson 1.10.1 est verrouillé sur le poste et dans la CI. Un environnement hérité ne peut donc pas ajouter des métadonnées Linux hôtes.

Exception ciblée : le wrapper de liaison FFmpeg interne à Kodi doit lire à la fois ses propres fichiers `.pc` générés dans `build/kodi/build/lib/pkgconfig` et les métadonnées des dépendances Orbis. Pour cette seule liaison, `FindFFMPEG.cmake` utilise le binaire hôte `pkg-config` découvert explicitement par la toolchain, après suppression de `PKG_CONFIG_PATH` et `PKG_CONFIG_SYSROOT_DIR`, avec `PKG_CONFIG_LIBDIR` limité à ces deux répertoires cibles. Le wrapper global `orbis-pkg-config` reste strict et inchangé ; aucun répertoire pkg-config Ubuntu n'est ajouté. Le profil FFmpeg Orbis cible explicitement FreeBSD, cohérent avec l'ABI FreeBSD 12 de l'OrbisSDK, et désactive les autodétections LZMA et Xlib : ces fonctions ne sont pas fournies par notre préfixe cible et leur détection par lien brut peut récupérer des bibliothèques de l'hôte. Son test des atomiques C11 privilégie le lien sans `-latomic` : sur x86-64 Orbis, Clang émet les opérations atomiques directement, tandis que le test avec `-latomic` pouvait valider à tort une bibliothèque hôte absente du SDK.

La toolchain inclut [`cmake/orbis-deps.cmake`](cmake/orbis-deps.cmake) après le fichier fournisseur :

- `CMAKE_FIND_ROOT_PATH` et `CMAKE_PREFIX_PATH` incluent le préfixe cible.
- `CMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER` conserve les exécutables sur l'hôte.
- Les modes Include, Library et Package sont limités aux racines cibles.
- `PKG_CONFIG_EXECUTABLE` pointe vers le lanceur du préfixe ; les appels directs héritent également d'un environnement nettoyé.
- Une absence du préfixe ou du lanceur est une erreur explicite.

Les recettes Meson doivent utiliser le cross-file généré. Le wrapper et `pkg_config_libdir` ne déclarent que `lib/pkgconfig`. Une absence de métadonnée cible reste une erreur visible ; aucun second emplacement n'est sondé.

Le test [`scripts/test-orbis-deps-isolation.sh`](scripts/test-orbis-deps-isolation.sh) crée des paquets factices présents uniquement côté hôte et côté cible. Il vérifie que CMake/pkg-config/Meson trouvent le paquet cible, refusent le paquet hôte et conservent la découverte d'un outil natif.

## Outils natifs Kodi

Les versions des paquets hôtes sont verrouillées dans [`native-tools.lock`](native-tools.lock) pour le runner Ubuntu 26.04. TexturePacker et JsonSchemaBuilder sont des outils natifs propres à Kodi, pas des dépendances hôtes génériques fournies par Ubuntu. Aucun binaire Ubuntu précompilé/officiel compatible n'est fourni pour JsonSchemaBuilder : le script construit donc ces deux outils depuis les sources Kodi verrouillées, avec Clang hôte 22.1.2, dans `build/kodi-host-tools`. Ils sont explicitement fournis à CMake ; aucun outil hôte ne reçoit la toolchain Orbis.

Meson 1.10.1, Python 3.14.4, pkg-config 2.5.1 et GNU Make 4.4.1 sont vérifiés par `scripts/verify-host-tools.sh` avant les compilations.

## Stratégie CMake interne Kodi 21.3 pour Orbis

Le profil `configure-kodi.sh` active les recettes internes Kodi pour Spdlog, TagLib, TinyXML2 et Udfread. FlatBuffers (headers), Fmt, Fstrcmp, RapidJSON et PCRE utilisent leurs recettes externes Orbis verrouillées ; leurs options internes sont explicitement désactivées dans le profil. CrossGUID, DVDRead et DVDNav utilisent également leurs modules internes. `flatc` reste un outil Ubuntu ; seuls les headers FlatBuffers ciblent Orbis.

| Composant | Stratégie Orbis | Adaptation vérifiée |
| --- | --- | --- |
| Fmt | Recette externe Orbis 9.1.0 | Archive statique, headers et config CMake dans le préfixe ; sélection externe par le profil Orbis |
| Spdlog | ExternalProject CMake interne, archive statique | Propagation explicite du SDK et du préfixe cible au sous-projet |
| FlatBuffers | Headers externes Orbis ; `flatc` hôte séparé | Headers 23.3.3 dans le préfixe ; `flatc` officiel précompilé |
| RapidJSON | Headers externes Orbis | Headers et config CMake 1.1.0 dans le préfixe ; sélection externe par le profil Orbis |
| Fstrcmp | Recette externe Orbis 0.7.D001 | Archive statique et headers dans le préfixe ; sélection externe par le profil Orbis |
| TagLib / TinyXML2 | ExternalProject CMake | TinyXML2 utilise `fseeko`/`ftello`, disponibles dans la libc Orbis |
| CrossGUID | ExternalProject CMake | UUID v4 par `getentropy()` ; aucune dépendance `libuuid` |
| Udfread | Autotools interne | `ENABLE_UDFREAD=AUTO` résout à `Yes` ; bibliothèque/headers installés, `udfls` omis |
| DVDRead / DVDNav | Autotools interne | Archives statiques ; DVDRead ne sonde pas `fstab` sur Orbis |
| PCRE 8.45 | Recette externe Orbis ; `ENABLE_INTERNAL_PCRE=OFF` | Le CMake interne amont demande CMP0026=OLD, retirée par CMake 4.5.1 |

`cmake/scripts/common/ModuleHelpers.cmake` transmet `ORBIS_SDK_BUNDLE_ROOT` et `ORBIS_DEPS_PREFIX` aux ExternalProjects. Pour Orbis, le `CMAKE_PREFIX_PATH` d'un sous-projet est limité à son `DEP_LOCATION` ; le préfixe externe est fourni par les racines du toolchain, sans liste hôte héritée. Les projets CMake historiques reçoivent `CMAKE_POLICY_VERSION_MINIMUM=3.5`.

Les tests Autotools de configuration reçoivent les options de lien du SDK. La construction des archives est ensuite lancée avec `LDFLAGS=` pour ne pas imbriquer `crt1.o` ou `liborbis-compat.a` dans une archive statique. Les exécutables d'exemple non consommés par Kodi ne sont pas construits. Les bibliothèques installées sont contrôlées par `llvm-ar` et leurs objets par `llvm-readelf` ; la vérification locale a confirmé ELF64 x86-64 avec OS/ABI FreeBSD pour les neuf archives internes.

Le banc d'essai interne utilise des placeholders SQLite3/TinyXML historique uniquement pour générer les ExternalProjects ; ils ne sont jamais liés à Kodi. Le configure Kodi réel détecte SQLite3 3.39.4 et TinyXML 2.6.2_2 depuis le préfixe externe et génère `build/kodi/build.ninja`. Le cache confirme les cinq options internes ciblées à OFF ; FMT_DIR, PCRE_DIR et RapidJSON_DIR pointent dans le préfixe, `flatc` pointe vers le binaire hôte officiel et la commande de liaison de `kodi.bin` référence les archives Fmt, Fstrcmp et PCRE externes. Aucun ExternalProject interne pour ces cinq composants n'apparaît dans le graphe Ninja. Le blocage FFmpeg de #124 est corrigé : FFmpeg 6.0.1 est configuré, compilé et installé. Le backend GLES 3/EGL est maintenant détecté depuis le bundle Mesa et les unités GUI ciblées compilent. Le patch #128 adapte XBTFReader à fseeko avec off_t Orbis 64 bits et son objet compile. Le build complet atteint ensuite 1176/1365 avant un défaut statfs indépendant dans Filesystem.cpp (#131). Le window system Kodi natif reste à intégrer (#129). L'état courant et les avertissements de fonctionnalités sont tenus à jour dans [`docs/workflow-build.md`](../docs/workflow-build.md).

## zlib Orbis

La recette Kodi Omega 21.3 déclare libpng: zlib et libass dépend de libpng. Le verrou zlib-1.3.lock reprend la version 1.3, l'archive Kodi zlib-1.3.tar.xz et son SHA-512. Le script scripts/build-zlib-orbis.sh construit uniquement la cible statique dans le préfixe build/deps-orbis/.

Les patches 0001-disable-example-programs.patch et 0002-install-static-library-only.patch reprennent les adaptations de la recette Kodi : les programmes d'exemple ne sont pas construits et seule l'archive statique est installée. Le patch projet 0003-name-static-library-libz.patch corrige le nom de sortie pour la plateforme CMake Generic : la recette Kodi attend libz.a, alors que la déclaration CMake amont produit autrement libzlibstatic.a hors des plateformes reconnues comme UNIX. Ce patch ne change ni l'API ni le contenu de la bibliothèque.

Le script vérifie l'archive par SHA-512, applique et contrôle les patches sur la copie extraite, associe le cache CMake à la toolchain et aux entrées, puis vérifie libz.a, zlib.h, zconf.h et zlib.pc. Le smoke test utilise FindZLIB, exige que headers et archive proviennent du préfixe cible, puis lie compress2 et uncompress dans un ELF Orbis vérifié. Il n'exécute pas ce binaire sur le PC ni sur PS4.

## libpng Orbis

La recette Kodi Omega 21.3 fixe libpng 1.6.37 comme dépendance directe de libass, avec zlib. Le verrou libpng-1.6.37.lock reprend l'archive du miroir Kodi et son SHA-512. Le script scripts/build-libpng-orbis.sh construit la bibliothèque statique avec CMake/Ninja dans build/deps-orbis/.

Les options reproduisent la recette Kodi : PNG_SHARED=OFF, PNG_STATIC=ON, PNG_TESTS=OFF, PNG_DEBUG=OFF, PNG_HARDWARE_OPTIMIZATIONS=ON et PNG_BUILD_ZLIB=ON. Les chemins ZLIB_LIBRARY et ZLIB_INCLUDE_DIR sont imposés vers le zlib 1.3 du préfixe cible ; le cache CMake est contrôlé avant compilation. CMake 4.5.1 reçoit CMAKE_POLICY_VERSION_MINIMUM=3.5 car libpng 1.6.37 annonce une compatibilité historique antérieure à 3.5 ; aucune source amont n'est modifiée.

Le script vérifie libpng16.a, l'alias libpng.a, les headers, libpng.pc, la version et le préfixe pkg-config. Le smoke test utilise FindPNG et FindZLIB, exige les archives et headers du préfixe Orbis, puis lie les API libpng/zlib dans un ELF Orbis vérifié avec readelf. Il n'exécute pas le binaire sur PS4 réelle. Les journaux, le résumé et les empreintes SHA-256 restent dans build/deps-orbis/logs/.
## Expat Orbis

La recette Kodi Omega 21.3 déclare Expat 2.4.9 comme dépendance directe de libass et de Fontconfig (fontconfig: freetype2 expat ...). Le verrou expat-2.4.9.lock reprend l’archive Kodi et son SHA-512. Le script scripts/build-expat-orbis.sh construit la cible statique avec CMake/Ninja dans le préfixe build/deps-orbis/.

Les options suivent la recette Kodi : outils, exemples, tests et documentation désactivés ; bibliothèque partagée désactivée ; fichier pkg-config activé. Le script vérifie libexpat.a, expat.h, expat_external.h et expat.pc, la version et le préfixe pkg-config, puis utilise FindEXPAT pour exiger que les headers et l’archive proviennent exclusivement du préfixe cible. Aucun outil hôte xmlwf n’est installé.

Entropie sécurisée : la toolchain conserve CMAKE_SYSTEM_NAME=Generic, donc CMake ne définit pas UNIX pour cette cible FreeBSD/Orbis. Expat active normalement EXPAT_DEV_URANDOM par défaut sous UNIX ; le script active explicitement EXPAT_DEV_URANDOM=ON, puis contrôle XML_DEV_URANDOM dans expat_config.h. Il n’active jamais XML_POOR_ENTROPY et ne modifie pas les sources amont. L’ELF smoke lie les API XML et est vérifié avec readelf ; il n’est pas exécuté sur une PS4 réelle, donc la disponibilité runtime de /dev/urandom reste à valider sur matériel.


## Fontconfig Orbis

La recette Kodi Omega 21.3 fixe Fontconfig 2.14.0 comme dépendance de libass, avec Expat et FreeType. Le verrou fontconfig-2.14.0.lock reprend l'archive officielle freedesktop et son SHA-512. Le script scripts/build-fontconfig-orbis.sh vérifie les deux prérequis dans le préfixe cible, puis utilise le cross-file Meson officiel, le wrapper pkg-config isolé et les options Kodi : documentation, tests et outils désactivés, bibliothèque statique. NLS est aussi désactivé explicitement car les traductions ne sont pas nécessaires au profil minimal. gperf 3.3 est verrouillé comme outil hôte de génération.

Meson choisit libdata/pkgconfig pour cette cible FreeBSD si l'emplacement n'est pas explicite. Le patch versionné patches/fontconfig/0001-force-canonical-pkgconfig-dir.patch fixe l'installation de fontconfig.pc dans le seul répertoire autorisé lib/pkgconfig. Il est appliqué et vérifié par empreinte sur la copie extraite ; le SDK et les sources amont restent intacts. La recette Kodi ne demande pas libuuid pour Orbis ; libiconv reste conditionnel à NEED_LIBICONV et n'est pas ajouté sans exigence effective.

Le script vérifie libfontconfig.a, les headers, fontconfig.pc, sa version et ses dépendances transitives FreeType/Expat. Le smoke test CMake utilise le wrapper pkg-config et lie FcInitLoadConfigAndFonts, FcPatternCreate et FcPatternDestroy dans un ELF Orbis vérifié avec readelf. Le binaire n'est pas exécuté sur PS4 réelle. Les journaux, le résumé et les empreintes restent dans build/deps-orbis/logs/.
## BZip2 Orbis

La recette Kodi Omega 21.3 déclare BZip2 comme dépendance directe de FreeType final et impose `FT_REQUIRE_BZIP2=ON`. Le bundle OrbisSDK ne fournit pas BZip2 ; la recette `scripts/build-bzip2-orbis.sh` construit donc la version 1.0.8 verrouillée dans `bzip2-1.0.8.lock` depuis l'archive officielle Sourceware, avec le SHA-512 de la recette Kodi.

Le script utilise le Makefile amont sans le modifier, transmet explicitement le compilateur Clang, `llvm-ar`, `llvm-ranlib` et les options Orbis, puis construit uniquement la cible `libbz2.a`. Le `Makefile.patch` Kodi n'est pas appliqué : ses modifications des valeurs par défaut hôtes sont remplacées par les variables de ligne de commande et sa suppression des exécutables de test est inutile puisque la cible `all` n'est jamais appelée. Seuls `libbz2.a` et `bzlib.h` sont installés dans le préfixe cible ; aucun exécutable BZip2 hôte n'y est copié.

CMake `FindBZip2` doit résoudre le header et l'archive depuis `build/deps-orbis/`. Le smoke test compile et lie les API de compression/décompression dans un ELF Orbis, puis vérifie l'architecture ELF et la dépendance à `libkernel.so`. Il ne peut pas exécuter ce binaire sur le poste hôte ; l'exécution PS4 réelle reste une validation séparée.

## Bootstrap FreeType / HarfBuzz

La recette Kodi Omega 21.3 déclare un cycle explicite : harfbuzz dépend de freetype2-noharfbuzz, puis freetype2 dépend de harfbuzz. Le script scripts/build-freetype-bootstrap.sh construit donc FreeType 2.13.2 une première fois avec le support HarfBuzz désactivé et les intégrations zlib externe, bzip2, PNG et Brotli désactivées, à partir de la version et du SHA-512 de toolchain/freetype-2.13.2.lock.

Cette première archive statique, ses headers et freetype2.pc sont installés dans build/deps-orbis/. Un test C compilé et lié avec le vrai toolchain Orbis vérifie le symbole d'initialisation et l'ELF produit. Cette archive est un prérequis temporaire pour HarfBuzz ; FreeType sera reconstruit avec HarfBuzz activé dans une étape ultérieure. Aucun fichier du SDK ni de la source amont n'est modifié.

FreeType 2.13.2 déclare une politique CMake historique antérieure à 3.5 ; CMake 4.5.1 reçoit explicitement CMAKE_POLICY_VERSION_MINIMUM=3.5, mécanisme CMake prévu pour relever ce minimum sans modifier la source amont.

Le script conserve les sources téléchargées dans build/sources/ après vérification SHA-512 et les journaux dans build/deps-orbis/logs/. Les répertoires de compilation sont suffixés par HOST_TOOLCHAIN_ID. Seuls les caches de la toolchain courante restent dans l'environnement actif ; les caches obsolètes sont supprimés.

Le projet transmet explicitement `TARGET_POSIX` à cette compilation native, comme le fait le contexte Kodi lorsqu'il ajoute TexturePacker en sous-répertoire.

## Préparation Kodi

Le script `scripts/configure-kodi.sh --prepare-only` récupère le commit Kodi épinglé, vérifie et applique les patches Kodi Orbis, prépare le préfixe et son cross-file Meson, puis construit TexturePacker pour l'hôte. Son résumé distingue cette préparation de la configuration CMake cible.

Le mode normal lance CMake même si `libass.a` ou d'autres dépendances cibles manquent : CMake expose le premier blocage réel au lieu d'être arrêté par un pré-contrôle artificiel. Le checkout `upstream/kodi/` est réutilisé uniquement si son commit verrouillé, son remote et son patch versionné sont conformes. La configuration et le build Ninja partagent le répertoire incrémental unique `build/kodi/` ; `scripts/build-kodi.sh` ne démarre qu'après une configuration réussie. Le cycle est explicite : `bash scripts/configure-kodi.sh configure`, puis, uniquement si CMake réussit, `bash scripts/build-kodi.sh` pour lancer Ninja. Les journaux sont conservés dans `build/kodi/configure.log` et `build/kodi/build.log`.

## Compatibilité MSVCRT Orbis

Le patch Kodi Orbis adapte les interfaces 64 bits de l'émulation MSVCRT à la libc Orbis : off_t est déjà un entier 64 bits, lseek est l'API native et fpos_t est une union SDK de 16 octets. Les alias stat64/fstat64 suivent les interfaces POSIX natives. Pour fpos64_t, l'émulation stocke explicitement la position dans le membre __lldata du type fourni par le SDK ; les autres octets sont initialisés à zéro. Des assertions de compilation verrouillent les tailles ABI attendues.

Le test ciblé scripts/test-kodi-msvcrt-orbis.sh compile l'objet emu_msvcrt.cpp avec la configuration Kodi/Orbis réelle et vérifie que l'objet est produit. Il ne valide pas l'exécution sur PS4 réelle.

## ABI et intégration CMake

Le test autonome `scripts/test-orbis-sdk-kodi.sh` prépare le préfixe puis configure et compile le projet de contrôle avec la vraie toolchain `cmake/orbis-sdk-base.cmake`. Il vérifie l’ELF, la liaison à `libkernel.so` et `wchar_t` sur 16 bits. Il ne lance pas l’exécutable sur une PS4. Le configure FFmpeg imbriqué reçoit la toolchain Orbis, qui fournit déjà CMAKE_C_STANDARD_LIBRARIES (-lc -lkernel -lc++ et crt1.o). Le patch Kodi dédié évite de recopier ces bibliothèques dans CMAKE_EXE_LINKER_FLAGS pour Orbis ; les autres plateformes conservent le comportement amont. Le CRT reste transmis une seule fois via le mécanisme CMake prévu.

## Outils

Le test ABI requiert Linux, Bash, CMake, Ninja, Clang, LLVM, LLD, pkg-config, Python 3 et readelf. Le chemin du bundle est fourni par `ORBIS_SDK_BUNDLE`.

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
bash toolchain/scripts/install-host-tools.sh
scripts/test-orbis-sdk-kodi.sh
```

## HarfBuzz Orbis

La recette `scripts/build-harfbuzz.sh` construit HarfBuzz 8.3.0 depuis l’archive officielle verrouillée dans `harfbuzz-8.3.0.lock`. Elle vérifie le SHA-512, exige le FreeType bootstrap déjà installé dans le préfixe Orbis, puis utilise le cross-file Meson officiel du bundle et le wrapper pkg-config isolé.

Meson 1.10.1 choisit automatiquement `libdata/pkgconfig` pour une machine hôte FreeBSD, alors que le préfixe Orbis du projet n'accepte que `lib/pkgconfig`. Le patch versionné `patches/harfbuzz/0001-force-canonical-pkgconfig-dir.patch` fixe explicitement `install_dir` sur `lib/pkgconfig` pour toutes les métadonnées HarfBuzz. Il est appliqué et vérifié par empreinte sur la copie de source extraite ; aucun fallback ni deuxième répertoire n'est ajouté.

Les options suivent Kodi Omega 21.3 : `freetype=enabled`, `icu_builtin=false`, tests/docs/introspection désactivés et bibliothèque statique. Le script contrôle `libharfbuzz.a`, `harfbuzz.pc`, les headers `hb.h`/`hb-ft.h`, le symbole `hb_ft_font_create_referenced`, puis compile un smoke test Orbis qui lie HarfBuzz et FreeType. Le cache Meson est associé à ses entrées ; les caches incompatibles avec la toolchain active ne sont pas réutilisés.

La CI reconstruit sur un runner vierge BZip2, FreeType bootstrap, HarfBuzz puis FreeType final ; elle ne réutilise aucun artefact local. Le script final réutilise un cache CMake indépendant du bootstrap et vérifie les deux smoke ELF après remplacement de FreeType. FriBidi est ensuite construit par `scripts/build-fribidi-orbis.sh`.



## FriBidi Orbis

La recette Kodi Omega 21.3 déclare FriBidi comme dépendance directe de libass. Le verrou `fribidi-1.0.11.lock` reprend la version 1.0.11, l'archive officielle GitHub Releases et le SHA-512 de la recette Kodi. Le script `scripts/build-fribidi-orbis.sh` vérifie l'archive, utilise le cross-file Meson officiel du bundle et installe uniquement la bibliothèque statique et ses headers dans le préfixe Orbis.

Les options suivent exactement la recette Kodi : `docs=false`, `tests=false`, `bin=false`, `default_library=static` et buildtype release. Aucun outil, test, documentation ni exécutable FriBidi hôte n'est construit ou installé. Les caches Meson sont liés à la source, au patch, au SDK, au préfixe, à Meson et à HOST_TOOLCHAIN_ID ; les entrées de build incluent la source, le patch et la toolchain ; un changement d'entrée utilise un répertoire distinct, tandis que les anciens répertoires peuvent être supprimés sans toucher aux sources ni aux bibliothèques installées.

Meson 1.10.1 choisit `libdata/pkgconfig` pour la cible FreeBSD si le chemin d'installation n'est pas explicite. Le patch versionné `patches/fribidi/0001-force-canonical-pkgconfig-dir.patch` fixe `install_dir` sur `lib/pkgconfig`, seul répertoire autorisé par le préfixe Orbis. Le patch est appliqué et vérifié sur la copie extraite de l'archive ; le dépôt Kodi amont et le bundle SDK ne sont pas modifiés.

Le script vérifie `libfribidi.a`, les headers publics, `fribidi.pc`, la résolution pkg-config dans le préfixe cible et les symboles publics. Le smoke test C configure et lie `fribidi_log2vis` dans un ELF Orbis vérifié avec readelf. Il n'est pas exécuté sur le PC ni sur PS4.

La CI Ubuntu 26.04 vierge reconstruit dans l'ordre les dépendances zlib, libpng, Expat, BZip2, FreeType bootstrap, HarfBuzz, FreeType final, FriBidi, Fontconfig et libass, puis publie leurs résumés, journaux et empreintes SHA-256. La configuration Kodi peut ensuite diagnostiquer le prochain prérequis obligatoire ; le build Ninja attend une configuration réussie.

## FreeType final Orbis

La recette Kodi Omega 21.3 exige `FT_REQUIRE_BZIP2=ON` et `FT_REQUIRE_HARFBUZZ=ON`, tout en désactivant zlib, PNG et Brotli pour ce profil. Le script `scripts/build-freetype-final-orbis.sh` construit FreeType 2.13.2 après BZip2 et HarfBuzz, depuis la même archive SHA-512 verrouillée que le bootstrap. Il utilise un répertoire CMake indépendant suffixé par HOST_TOOLCHAIN_ID et refuse un cache associé à une autre source, toolchain ou préfixe ; les caches obsolètes sont supprimés et les scripts recréent ceux de la toolchain courante.

La configuration vérifie que CMake résout `libbz2.a`, `libharfbuzz.a` et leurs headers exclusivement dans le préfixe Orbis. Les options effectives sont contrôlées dans le cache ; les headers installés doivent exposer les intégrations BZip2 et HarfBuzz. L'installation finale remplace le FreeType bootstrap dans le préfixe uniquement après la construction de HarfBuzz.

Le smoke final lie les trois archives statiques dans un groupe de résolution, car FreeType référence BZip2 et HarfBuzz tandis que HarfBuzz expose son intégration FreeType. Le smoke HarfBuzz existant est également reconstruit après remplacement de FreeType et lie désormais BZip2 explicitement. Les deux résultats sont des ELF Orbis vérifiés avec `readelf` ; ils ne sont pas exécutés sur une PS4. Aucun patch de source amont n'est nécessaire.

## libass Orbis

La recette Kodi Omega 21.3 fixe libass 0.17.1 comme dépendance directe. Le verrou `libass-0.17.1.lock` reprend l'archive du miroir Kodi et son SHA-512. Le script `scripts/build-libass-orbis.sh` suit la recette amont : configuration Autotools avec `--disable-shared`, bibliothèque statique et fonctionnalités par défaut conservées. Il exige Fontconfig, FreeType, FriBidi et HarfBuzz depuis le seul préfixe Orbis ; Expat, BZip2 et les autres dépendances transitives restent résolues par leurs métadonnées cibles.

Autoconf doit pouvoir lier son programme de test avec la toolchain Orbis : les options de lien du SDK sont donc transmises uniquement à `configure`. Pendant la création de l'archive statique, Make reçoit un `LDFLAGS` limité au préfixe cible. Cela évite d'incorporer accidentellement `liborbis-compat.a` dans `libass.a` ; le script contrôle explicitement le contenu de l'archive. NASM 3.01 est épinglé comme outil hôte dans `native-tools.lock`, car la recette libass active automatiquement ses routines assembleur x86_64 lorsque NASM est disponible. Sa version participe à `HOST_TOOLCHAIN_ID`.

Le smoke test CMake utilise le vrai toolchain Orbis et `pkg-config` isolé, puis lie l'API libass et ses dépendances dans un ELF Orbis. Le script vérifie les headers, `libass.a`, les symboles publics, la version et le préfixe pkg-config, l'architecture ELF et `libkernel.so`. Il ne lance pas le binaire sur PS4 réelle. Les journaux et l'empreinte de l'archive statique sont conservés dans `build/deps-orbis/logs/`.


## libcdio Orbis

La recette Kodi Omega 21.3 fixe libcdio 0.80 et l'archive du miroir Kodi dans le verrou libcdio-0.80.lock. Le script scripts/build-libcdio-orbis.sh reproduit les options de la recette : pilotes CD/DVD et outils d'exemple désactivés, C++ désactivé et bibliothèque partagée désactivée. Joliet reste activé : la toolchain Orbis fournit iconv et nl_langinfo(CODESET), vérifiés par la configuration croisée.

Les deux patches Kodi ont été audités séparément. configure.patch ne corrige que la détection Linux et ne s'applique pas au triplet cible FreeBSD/Orbis. Le patch cross.patch supprime des tests d'exécution qui ne sont pas valides en cross-compilation ; le patch projet remplace les tests S_ISLNK/S_ISSOCK par des contrôles de compilation, les sondes de variables timezone par des tests de liaison, et déclare explicitement l'ordre des bitfields uniquement pour l'ABI x86_64 little-endian Orbis. Il remplace aussi AM_LANGINFO_CODESET, absent des macros Autotools disponibles, par son test de liaison équivalent. Aucune source Kodi n'est modifiée.

Les outils Autoconf, Automake, Gettext et Libtool sont épinglés dans native-tools.lock et participent à HOST_TOOLCHAIN_ID, car autoreconf -vif régénère le système de configuration. Les options de lien du SDK sont transmises à configure uniquement ; Make reçoit ensuite un LDFLAGS limité au préfixe cible afin de ne pas incorporer liborbis-compat.a ou crt1.o dans les archives statiques. Le script contrôle le contenu de libcdio.a, installe headers, archive et libcdio.pc, puis valide la résolution pkg-config, les chemins d’installation et la liaison de cdio_open dans un ELF Orbis. La configuration CMake réelle détecte libcdio 0.80, mais signale que la version libcdio++ ne correspond pas et que le binding C++ n'est pas utilisé. Le smoke ELF n'est pas exécuté sur PS4 réelle. La configuration réelle trouve désormais SQLite3 3.39.4 ; le blocage suivant est TinyXML 2.6.2_2 (#97). dav1d est suivi dans #84 et le binding libcdio++ dans #85. OpenSSL 3.5.10, nghttp2 1.46.0 et Curl 8.10.0 sont suivis respectivement par les issues #66, #67 et la PR #68.

## OpenSSL Orbis

Le Kodi amont actuel utilise OpenSSL 3.5.10 LTS. Le port conserve la base Kodi Omega 21.3 et son Curl 8.10.0, mais remplace volontairement le verrou historique OpenSSL 1.1.1w (EOL public depuis septembre 2023) par 3.5.10, maintenu jusqu'au 8 avril 2030. Le test local a confirmé que Curl 8.10.0 configure et compile contre OpenSSL 3.5.10 ; le smoke final de cette issue vérifie séparément la liaison TLS Orbis. Cette mise à niveau est un choix de maintenance sécurité, pas une mise à niveau générale de Kodi.

Le verrou openssl-3.5.10.lock utilise l'archive officielle OpenSSL. Le SHA-512 correspond au verrou du Kodi amont actuel et le SHA-256 est vérifié contre le fichier de checksum officiel. SOURCE_DATE_EPOCH est fixé au 1er décembre 2026 à 14:28:04 UTC pour stabiliser la date de build intégrée à OpenSSL.

La cible Configure est BSD-x86_64 avec le triple compilateur Orbis x86_64-pc-freebsd12-elf. Le patch patches/openssl/0001-orbis-use-sdk-ipv6-address-layout.patch corrige l'hypothèse FreeBSD __u6_addr dans crypto/bio/bss_dgram.c ; le SDK Orbis expose __in6_union.__s6_addr32. Le patch ne modifie le chemin du membre que sous __ORBIS__.

Options de construction : no-shared, zlib, no-tests, no-module, no-devcryptoeng, no-async, no-apps et no-docs. L'assembleur x86-64 reste activé. no-async évite les appels POSIX makecontext/setcontext absents du SDK Orbis ; no-devcryptoeng exclut le moteur devcrypto qui dépend de crypto/cryptodev.h, absent du SDK ; no-module intègre les providers statiques dans libcrypto sans modules dynamiques. Le provider default est vérifié par le smoke via OSSL_PROVIDER_load et EVP_MD_fetch.

Le staging reste build/deps-orbis, mais les chemins runtime sont ceux de la cible : OPENSSLDIR=/usr/local/ssl, ENGINESDIR=/usr/local/lib/engines-3 et MODULESDIR=/usr/local/lib/ossl-modules. Le script scripts/build-openssl-orbis.sh installe uniquement libssl.a, libcrypto.a, headers et fichiers pkg-config. Aucun exécutable OpenSSL, aucune bibliothèque partagée et aucun provider dynamique ne sont installés.

Le smoke CMake/Ninja OpenSSL vérifie les versions pkg-config exactes, l'origine des headers et archives dans le préfixe, le chargement du provider default, la récupération SHA-256 et les API TLS/certificats utilisées par Curl. Il lie zlib et libSceNet.so dans un ELF Orbis et vérifie libSceNet.so et libkernel.so. Curl 8.10.0 a ensuite été compilé contre OpenSSL 3.5.10 et nghttp2 1.46.0 ; son smoke ELF valide ensemble TLS, HTTP/2 et zlib après adaptation socket Orbis. Aucun ELF smoke n'a été exécuté sur PS4 réelle.

> [!NOTE]
> OpenSSL 1.1.1w n'est pas conservé dans le préfixe ni dans le dépôt. La branche 3.5 LTS est maintenue jusqu'au 8 avril 2030 selon la stratégie officielle : https://www.openssl-library.org/policies/releasestrat/.


## nghttp2 1.46.0 Orbis

La recette Kodi Omega 21.3 exige nghttp2 1.46.0 avant Curl 8.10.0 (--with-nghttp2=$(PREFIX)). Le verrou nghttp2-1.46.0.lock fixe l'archive GitHub Releases officielle et ses SHA-512/SHA-256, vérifiés sur l'archive téléchargée. Le script scripts/build-nghttp2-orbis.sh construit avec la toolchain CMake Orbis et Ninja dans un répertoire associé à HOST_TOOLCHAIN_ID et au SHA-512 de la source.

Les options suivent la recette Kodi : ENABLE_DEBUG=OFF, ENABLE_FAILMALLOC=OFF, ENABLE_LIB_ONLY=ON, ENABLE_STATIC_LIB=ON et ENABLE_SHARED_LIB=OFF. Applications, outils HPACK, exemples, bindings Python, bibliothèque Asio et HTTP/3 sont désactivés explicitement. Les options de dépendances non requises (Libxml2/Jemalloc) restent désactivées. CMake 4.5.1 exige CMAKE_POLICY_VERSION_MINIMUM=3.5 pour accepter le minimum historique de nghttp2 1.46.0 ; aucune source amont n'est modifiée.

Seuls libnghttp2.a, les headers publics et libnghttp2.pc sont nécessaires au préfixe. Le script contrôle la version et le préfixe pkg-config, les symboles publics, l'absence de bibliothèque partagée et l'absence d'objets du SDK dans l'archive. Le smoke test CMake vérifie que headers et archive proviennent exclusivement du préfixe Orbis, puis lie les API HPACK dans un ELF Orbis vérifié avec readelf. Le binaire n'est pas exécuté sur PS4 réelle. Les journaux, le résumé et les empreintes sont conservés dans build/deps-orbis/logs/.

La CI Ubuntu 26.04 reconstruit nghttp2 après OpenSSL et publie le log, les traces CMake/Ninja et le résumé.

## Curl 8.10.0 Orbis

La recette Kodi Omega 21.3 fixe Curl 8.10.0, construit en bibliothèque statique avec IPv6, OpenSSL, nghttp2 et zlib. Le verrou curl-8.10.0.lock fixe l'archive officielle curl.se et son SHA-512. Le script scripts/build-curl-orbis.sh vérifie les versions exactes OpenSSL 3.5.10, nghttp2 1.46.0 et zlib 1.3 dans le préfixe cible avant de configurer Autotools pour le host x86_64-pc-freebsd12.0 et le triple Clang x86_64-pc-freebsd12-elf.

Deux patches versionnés sont appliqués à une copie propre des sources : 0001-orbis-use-ipproto-ip.patch remplace SOL_IP, absent du SDK Orbis, par IPPROTO_IP pour IP_BIND_ADDRESS_NO_PORT ; 0002-match-kodi-static-pkgconfig.patch reprend l'adaptation Kodi qui retire les champs Requires de libcurl.pc. Les options non reconnues par Curl 8.10.0 ne sont pas passées à configure. Les fonctionnalités TLS OpenSSL 3, HTTP/2 nghttp2, zlib et IPv6 sont contrôlées dans le résumé de configuration.

Le script construit et installe uniquement libcurl.a, les headers publics et libcurl.pc. Les options de lien du SDK servent aux tests configure ; les objets liborbis-compat.a et crt1.o ne sont jamais incorporés dans l'archive Curl. Le contrôle pkg-config exige les dépendances statiques transitives -lssl, -lcrypto, -lnghttp2 et -lz. Le smoke CMake utilise FindCURL, FindOpenSSL et FindZLIB, vérifie l'origine de toutes les archives et headers dans le préfixe, puis lie Curl/TLS/HTTP2/zlib dans un ELF Orbis vérifié avec readelf. Il ne lance pas l'ELF sur PS4 réelle.

Build local validé : libcurl.a (1 531 248 octets, SHA-256 6a8d4322e0df6daaf5c1cf989f56bf28b51945fdda58c861ae14ad2df961f642). La configuration réelle Kodi détecte Curl 8.10.0, FlatBuffers 23.3.3, SQLite3 3.39.4 et TinyXML 2.6.2_2 ; le configure complet réussit. Le configure Kodi réel confirme le profil externe : headers FlatBuffers depuis le préfixe, `flatc` hôte 23.3.3 et aucun ExternalProject FlatBuffers interne. La CI Ubuntu 26.04 reconstruit Curl après OpenSSL et nghttp2 et publie les journaux et le résumé.

## FlatBuffers 23.3.3 Orbis

Le verrou `flatbuffers-23.3.3.lock` reprend la recette Kodi Omega 21.3 et le SHA-512 des sources, ainsi que l'archive officielle Linux de `flatc` et son SHA-256. Le script `scripts/build-flatbuffers-orbis.sh` installe le binaire hôte précompilé dans `/opt/kodi-host-tools/flatbuffers-23.3.3/bin/flatc`, puis installe uniquement les headers pour Orbis dans `build/deps-orbis/include/flatbuffers/`. Le profil Orbis suit les options Kodi : `FLATBUFFERS_BUILD_FLATLIB=OFF`, `FLATBUFFERS_BUILD_FLATC=OFF`, tests, outils supplémentaires et bibliothèques partagées désactivés. FlatBuffers reste header-only pour la cible.

`flatc` est installé depuis l'archive binaire Linux officielle de la release FlatBuffers 23.3.3, verrouillée par SHA-256 dans `flatbuffers-23.3.3.lock`. Il est installé durablement dans `/opt/kodi-host-tools/flatbuffers-23.3.3/bin/` ; aucune compilation native de FlatBuffers n'est effectuée. `configure-kodi.sh` vérifie sa version puis transmet explicitement `FLATBUFFERS_FLATC_EXECUTABLE` à CMake : Kodi ne peut donc pas sélectionner un binaire hôte résiduel ou construire implicitement une seconde copie. La configuration des headers utilise `orbis-sdk-base.cmake` et le préfixe cible isolé. La recette externe smoke-teste l'inclusion et l'usage de `FlatBufferBuilder` en ELF Orbis. Le profil Kodi désactive `ENABLE_INTERNAL_FLATBUFFERS` et consomme ces headers externes ; le `flatc` hôte reste fourni séparément. Les logs et le résumé sont conservés dans `build/deps-orbis/logs/`. Aucun test sur PS4 réelle.


## Fmt 9.1.0 Orbis

La recette Kodi Omega 21.3 verrouille Fmt 9.1.0 dans `upstream/kodi/tools/depends/target/fmt/FMT-VERSION`, avec l'archive `fmt-9.1.0.tar.gz` et son SHA-512. Le script `toolchain/scripts/build-fmt-orbis.sh` construit la bibliothèque statique pour Orbis avec C++17, extensions C++ désactivées, documentation/tests désactivés et installation activée, comme dans le Makefile Kodi.

Le patch projet `toolchain/patches/fmt/0001-disambiguate-integral-chrono-isfinite.patch` ajoute `has_isfinite<T>::value` à la contrainte de la surcharge intégrale `fmt::detail::isfinite` de `chrono.h`. Sans cette contrainte, Clang 22.1.2 avec la libc++ Orbis voit simultanément la surcharge chrono intégrale et le fallback générique de `format.h` lorsque `std::isfinite` ne fournit pas de candidat détectable pour le type concerné. Le patch conserve les deux chemins : la surcharge chrono est retenue lorsque `has_isfinite` est vrai ; sinon, le fallback générique reste disponible. Cette forme correspond à l'implémentation actuelle amont de Fmt.

Le script vérifie le SHA-512 de l'archive, applique le patch une seule fois à la copie extraite, contrôle son empreinte et vérifie son application inverse lors des exécutions suivantes. Le SHA-256 du patch participe à l'identité du répertoire de travail : un cache compilé sans ce patch ne peut pas être réutilisé silencieusement.

Le smoke test C++ inclut `fmt/chrono.h` et compile les formats de `std::chrono::seconds` et `std::chrono::milliseconds`, en plus du format numérique existant. Il vérifie la détection exacte de Fmt 9.1.0, lie `fmt::fmt` dans un ELF Orbis et contrôle l'architecture et `libkernel.so` avec `readelf`. Le profil Orbis désactive `ENABLE_INTERNAL_FMT` et consomme la recette externe ; Spdlog reste interne.

Validation locale du correctif #123 : recette Fmt réussie, bibliothèque statique installée (238 408 octets, SHA-256 a0b8e9a907a184cebb873955ecefa450b20fb6901e504236d27684235056b19a), smoke Orbis compilé et lié, puis compilation directe de `RepositoryUpdater.cpp` réussie avec le header Fmt externe patché. Le blocage FFmpeg initial a ensuite été corrigé dans #124 ; le build a progressé jusqu'aux unités GUI, puis le backend GLES 3/EGL a été intégré dans #126. L'état ultérieur est maintenant le blocage fseeko64 de #128.

## Fstrcmp 0.7.D001 Orbis

La recette Kodi Omega 21.3 verrouille Fstrcmp 0.7.D001 dans upstream/kodi/tools/depends/target/fstrcmp/FSTRCMP-VERSION. Le script scripts/build-fstrcmp-orbis.sh vérifie l'archive et son SHA-512, régénère les fichiers Autotools, puis construit lib/libfstrcmp.la pour x86_64-pc-freebsd12-elf. Le LDFLAGS=-static appliqué à l'étape Makefile est essentiel : le libtool générique hôte tente sinon une liaison partagée et peut incorporer à tort des objets du SDK dans l'archive. La bibliothèque statique est construite avec les objets Orbis seulement ; les liens de configuration Autotools utilisent séparément les paramètres de l'OrbisSDK.

La recette externe installe l'archive statique et ses headers. Le profil Orbis désactive `ENABLE_INTERNAL_FSTRCMP` et consomme cette recette externe. Le configure Kodi réel confirme `libfstrcmp.a` dans la commande de liaison de `kodi.bin` ; le graphe Ninja ne contient plus de cible interne Fstrcmp. Le lien effectif reste à valider par le build Ninja.

## LZO2 2.10 Orbis

La recette Kodi Omega 21.3 verrouille LZO2 2.10 dans le fichier upstream/kodi/tools/depends/target/liblzo2/LIBLZO2-VERSION, avec l'archive lzo-2.10.tar.gz et son SHA-512. Le script scripts/build-lzo2-orbis.sh construit la cible lzo_static_lib avec CMake/Ninja et les options Kodi ENABLE_STATIC=ON, ENABLE_SHARED=OFF, Release. Il ne construit ni les exécutables d'exemple ni les tests amont.

Seuls liblzo2.a et les headers publics include/lzo/*.h sont installés dans build/deps-orbis/. Cette installation ciblée évite de déployer les exécutables d'exemple que le CMake amont inclut dans sa règle install. Le script vérifie les symboles publics, l'absence d'objets SDK dans l'archive, puis vérifie avec find_path/find_library les mêmes noms, suffixes et chemins que le module Kodi FindLzo2.cmake, dans un smoke CMake/Ninja lié en ELF Orbis. Ce smoke reste autonome, car la CI construit les dépendances avant de récupérer le clone Kodi ; la configuration CMake locale de Kodi a ensuite confirmé la détection par son vrai FindLzo2.cmake.


## PCRE 8.45 Orbis

La recette Kodi Omega 21.3 verrouille PCRE 8.45 dans pcre-8.45.lock, avec l’archive pcre-8.45.tar.bz2 de mirrors.kodi.tv et son SHA-512. Les cinq patches appliqués par le chemin Kodi non-Apple sont versionnés dans patches/pcre/kodi/ depuis le commit a3a448d26b8d560a65655dab2cd122994dc4e146 ; leur empreinte de contenu est verrouillée dans pcre-8.45.lock. Le script ne dépend donc pas du clone Kodi, qui est récupéré plus tard dans le workflow CI. Le script scripts/build-pcre-orbis.sh reprend les cinq patches de la recette Kodi utilisés pour Orbis : 001-all-cmakeconfig, 002-all-enable_docs_pc, 003-all-postfix, 004-win-pdb et jit_aarch64. Les patches tvOS/iOS sont exclus, car FindPCRE.cmake ne les ajoute que pour darwin_embedded. Le script construit ensuite PCRE 8 statiquement pour x86_64-pc-freebsd12-elf avec Clang 22.1.2 et CMake/Ninja hôtes verrouillés. Les variantes PCRE16/32, grep et les tests amont sont désactivés ; PCRE C++ est conservé comme dans la recette Kodi. La configuration reprend aussi PCRE_NEWLINE=ANYCRLF, PCRE_NO_RECURSE=ON, PCRE_MATCH_LIMIT_RECURSION=1500, UTF, propriétés Unicode et JIT.

Le patch patches/pcre/0001-cmake4-cmp0026.patch retire la politique CMP0026 obsolète, supprimée par CMake 4. Le minimum de politique CMake 3.5 est déclaré à la configuration pour éviter de réactiver les anciennes politiques. Les patches Kodi et le patch projet sont empreintés et appliqués à une extraction propre ; le cache est associé à l’archive, aux patches, au SDK, au préfixe et à HOST_TOOLCHAIN_ID.

Le préfixe reçoit libpcre.a, libpcrecpp.a, libpcreposix.a et leurs headers publics, ainsi que les fichiers CMake et pkg-config installés par la recette. Le smoke C vérifie les symboles publics et lie libpcre.a ; le smoke C++ exerce pcrecpp::RE et lie libpcrecpp.a avec libpcre.a. Les trois archives sont vérifiées pour exclure les objets du SDK ; les deux exécutables sont contrôlés comme ELF Orbis avec libkernel.so. Build local validé : libpcre.a (868 760 octets, SHA-256 ca78d88ca61947d1feff0cbc6f4f79fcbd4cb1542ac79223a42aeef01a137139), libpcrecpp.a (66 944 octets) et libpcreposix.a (5 526 octets). PCRE 8.45 est sélectionné explicitement en externe dans le profil Orbis via `ENABLE_INTERNAL_PCRE=OFF`, pour empêcher qu'un ancien cache CMake réactive le build interne. Le CMake interne PCRE 8.45 demande CMP0026=OLD, supprimée par CMake 4.5.1. La recette externe est compilée et smoke-testée ; le configure Kodi réel confirme `PCRE_DIR` dans le préfixe, `libpcre.a` dans la commande de liaison et aucune cible PCRE interne dans le graphe Ninja. Le lien effectif reste à valider par le build Ninja. Voir docs/workflow-build.md.


## SQLite3 3.39.4 Orbis

La recette Kodi Omega 21.3 verrouille SQLite3 3.39.4 (source `sqlite-autoconf-3390400.tar.gz`, SHA-512 `cc1de214e69ef677cac3f6dd2000ccfcf4b672ab464a115d96f24707009a408630e762c3cda89741b728ab34c4d9f5b8f8b12e9b11448e8364642b4421c3393d`). Les deux patches issus du commit Kodi verrouillé sont versionnés dans `toolchain/patches/sqlite3/` : suppression du programme CLI et adaptation mmap Orbis. Le verrou `sqlite-3.39.4.lock` fixe aussi le commit Kodi et l'empreinte SHA-256 agrégée des patches.

Le script `scripts/build-sqlite3-orbis.sh` construit uniquement `libsqlite3.a` avec `--disable-shared --enable-threadsafe --disable-readline`. Il reprend les options Kodi `SQLITE_ENABLE_COLUMN_METADATA=1`, `SQLITE_TEMP_STORE=3` et `SQLITE_DEFAULT_MMAP_SIZE=0x10000000`, utilise le cross-target `x86_64-pc-freebsd12-elf` et installe `sqlite3.h`, `sqlite3ext.h` et `sqlite3.pc` dans `build/deps-orbis/`. Le binaire CLI hôte n'est pas construit. Le cache est lié au hash du bundle SDK, à la toolchain, au commit Kodi, à la source et aux patches ; aucune suppression automatique d'un cache incompatible n'est faite.

Le smoke CMake utilise le pkg-config cible, vérifie la version exacte, compile les API d'ouverture, requête et métadonnées de colonnes, puis lie un ELF Orbis contrôlé par readelf. Build local validé : `libsqlite3.a` (2 122 344 octets, SHA-256 `c9e75a3a57c1ba3b66560bc92faa1a38c2f0b496db8d76e5545b0521aa83458d`) ; smoke ELF lié (SHA-256 `86e110f74a621ff4ef555fef23c9e316154ea7472c1e2f4b6233d6515ec36798`). La configuration réelle Kodi trouve `Sqlite3` 3.39.4 depuis `build/deps-orbis/lib/libsqlite3.a` et TinyXML 2.6.2_2 depuis le même préfixe ; le configure complet réussit. Le warning `gate=unproven` affiché par `orbis-sdk.cmake` est un faux positif : son motif matche un commentaire du manifeste alors que le champ actif vaut `gate=pass` (#98). Aucun test sur PS4 réelle et aucun build Ninja Kodi ne sont encore validés.

## RapidJSON 1.1.0 Orbis

La recette Kodi Omega 21.3 fixe RapidJSON 1.1.0 dans upstream/kodi/tools/depends/target/rapidjson/RAPIDJSON-VERSION, avec l’archive officielle du miroir Kodi et son SHA-512. Le verrou rapidjson-1.1.0.lock fixe la source et l’empreinte. RapidJSON est header-only : le préfixe cible reçoit uniquement ses headers et ses fichiers de configuration CMake.

Les trois patches nécessaires à Orbis sont versionnés dans patches/rapidjson/ : retrait de -march=native et des options de compilation hôte, normalisation du chemin d’installation CMake vers lib/cmake/RapidJSON, et installation conditionnelle des docs/exemples. Le patch Windows ARM64 de la recette est exclu car sans rapport avec la cible. Le script scripts/build-rapidjson-orbis.sh vérifie les empreintes, applique les patches sur une extraction dédiée, lie le cache à la source, aux patches, au SDK, au préfixe et à HOST_TOOLCHAIN_ID, puis installe les headers et les fichiers RapidJSONConfig.cmake/version.

Le smoke C++ exerce les API SAX Reader/Writer réellement utilisées par Kodi, vérifie find_package(RapidJSON 1.1.0 EXACT CONFIG), puis compile et lie un ELF Orbis contrôlé avec readelf. Aucun test sur PS4 réelle. Build local validé : headers installés, SHA-256 de rapidjson.h f2a9af92f880ec8ed2ddc0ff9ae6d6f15adfa9137eaac9658bfe39ecdebc21f0, smoke ELF lié. Le profil Orbis désactive `ENABLE_INTERNAL_RapidJSON` pour consommer les headers et la config CMake externes. Le configure Kodi réel confirme `RapidJSON_DIR` et les headers depuis le préfixe, avec `ENABLE_INTERNAL_RapidJSON=OFF` et aucune cible interne. La compilation des consommateurs reste à valider par Ninja. Voir docs/workflow-build.md. Un probe CMake isolé exécutant le vrai `FindRapidJSON.cmake` du commit Kodi verrouillé confirme la version exacte 1.1.0, les headers depuis le préfixe externe et l’absence de cible ExternalProject interne lorsque `ENABLE_INTERNAL_RapidJSON=OFF`.


## TinyXML 2.6.2_2 Orbis

La recette Kodi Omega 21.3 verrouille TinyXML 2.6.2_2 dans `tinyxml-2.6.2_2.lock`, avec l’archive du miroir Kodi et son SHA-512. Le suffixe `_2` désigne la révision de packaging Kodi ; `configure.ac` et `tinyxml.pc` annoncent la version bibliothèque `2.6.2`. Le script `scripts/build-tinyxml-orbis.sh` suit le Makefile Kodi : Autoreconf, configuration croisée avec `--disable-shared`, puis compilation et installation de `src/` uniquement. Le programme hôte `xmltest` et les tests amont ne sont pas construits.

Les options C++ reproduisent l’ordre d’inclusion du bundle Orbis : libc++ avant orbis-compat et les headers SDK, `orbis_prefix.h` pré-inclus et `-fshort-wchar`. L’archive statique `libtinyxml.a` contient uniquement `tinystr.o`, `tinyxml.o`, `tinyxmlerror.o` et `tinyxmlparser.o`, vérifiés ELF64 FreeBSD. Les headers `tinyxml.h` et `tinystr.h` ainsi que `tinyxml.pc` sont installés dans `build/deps-orbis/`. Le smoke CMake/Ninja parse un document XML et lie un ELF Orbis avec `libkernel.so` ; il n’est pas exécuté sur matériel.

La configuration CMake réelle Kodi a détecté TinyXML par son propre `FindTinyXML.cmake` et s’est terminée avec succès, en générant `build/kodi/build.ninja`. La commande de liaison utilise TinyXML externe et TinyXML2 interne, conformément au profil. Le blocage FFmpeg signalé à cette étape a été corrigé dans #124. Après sélection du backend GLES 3/EGL dans #126, le build avait atteint 834/1366 et s'arrêtait dans XBTFReader.cpp sur fseeko64 ; le correctif est maintenant apporté dans #128 ; le nouveau blocage statfs est suivi dans #131.

### FFmpeg — éviter la double injection du CRT

Le module Kodi FindFFMPEG.cmake transmettait à la fois CMAKE_EXE_LINKER_FLAGS et CMAKE_C_STANDARD_LIBRARIES dans les flags de lien du sous-projet. Avec la toolchain Orbis, les bibliothèques standard sont déjà définies dans CMAKE_C_STANDARD_LIBRARIES ; cette concaténation ajoutait donc crt1.o une deuxième fois au try_compile. Le patch dédié limite la concaténation historique aux plateformes non-Orbis. Le script scripts/configure-kodi.sh applique les patches Kodi dans un ordre déterministe, vérifie leur empreinte et refuse les modifications non répertoriées du checkout amont.

### Propagation des outils dans les try_compile Orbis

Les tests CMake temporaires réincluent le fichier toolchain. Les chemins CMAKE_AR, CMAKE_RANLIB, CMAKE_LINKER et CMAKE_STRIP sont donc propagés via CMAKE_TRY_COMPILE_PLATFORM_VARIABLES avec la racine du SDK et le préfixe de dépendances. Cela évite qu'un try_compile dépende du PATH hôte pour retrouver les outils LLVM déjà résolus par le configure parent.
