# 🎮 Architecture graphique PS4

> Version : 1.6 | Dernière mise à jour : 2026-12-09 05:46 (Europe/Paris)

## 📌 Résumé

Le portage conserve le renderer standard de Kodi. EGL Orbis relie Zink/Kopper à l'ICD RADV, puis au WSI `sceVideoOut`. Les deux premiers essais ont isolé deux problèmes successifs : modules runtime absents du PKG, puis dispatch RADV nul pendant `eglInitialize`. Le nouveau PKG `KODI26003` est validé localement ; son retest sur PS4 reste attendu.

## 🧱 Chaîne retenue

```mermaid
flowchart TD
  A[ Kodi : RenderSystemGLES ] --> B[ EGL : plateforme Orbis ]
  B --> C[ Mesa Zink / Kopper ]
  C --> D[ ICD Vulkan RADV ]
  D --> E[ GPU Liverpool ]
  E --> F[ WSI Orbis : VK_EXT_headless_surface ]
  F --> G[ sceVideoOut : affichage ]
```

- **Kodi** : utiliser `RenderSystemGLES` avec le bundle actuel. `RenderSystemGL` attendra la construction d'un frontend desktop `libGL.a`. Aucun traducteur maison d'instructions graphiques.
- **EGL Orbis** : `eglGetDisplay(EGL_DEFAULT_DISPLAY)` sélectionne la plateforme native du build. Pour créer une fenêtre, le pilote Orbis exige une valeur `EGLNativeWindowType` non nulle ; la convention documentée par Mesa est `(EGLNativeWindowType)1`.
- **Zink/Kopper** : le contexte OpenGL est traduit en commandes Vulkan. La plateforme EGL Orbis choisit explicitement `zink` et refuse l'initialisation si Kopper est désactivé ; aucun fallback logiciel silencieux.
- **RADV** : pilote Vulkan ciblant le GPU PS4 Liverpool. Zink charge directement son ICD ; la sonde OpenGL ne lie pas le shim `vkloader` destiné aux applications qui appellent Vulkan directement.
- **WSI Orbis** : utilise `VK_EXT_headless_surface` comme surface Vulkan et réalise le scan-out avec `sceVideoOut`. L'application n'ouvre pas elle-même une fenêtre Sony ; le WSI possède le cycle de vie vidéo.

La chaîne décrite dans le code Mesa est : `eglSwapBuffers` → Kopper → `vkQueuePresentKHR` → `VK_EXT_headless_surface` → `wsi_orbis` → `sceVideoOut`.

Sources épinglées dans le bundle :
- Mesa `orbis-ports/mesa-ps4`, commit `1a59cc147b54e3970814b37313e2f27357672e9d` : [plateforme EGL Orbis](https://github.com/orbis-ports/mesa-ps4/blob/1a59cc147b54e3970814b37313e2f27357672e9d/src/egl/drivers/dri2/platform_orbis.c), [WSI Orbis](https://github.com/orbis-ports/mesa-ps4/blob/1a59cc147b54e3970814b37313e2f27357672e9d/src/vulkan/wsi/wsi_orbis.c) et [liaison GL de référence](https://github.com/orbis-ports/mesa-ps4/blob/1a59cc147b54e3970814b37313e2f27357672e9d/build-support/orbis/tools/glrun.sh).
- Bundle `orbis-sdk-v1`, construit le 2026-09-18 ; manifest et empreintes vérifiés par `verify.sh`.

## 🧭 Choix GL ou GLES

Zink est présenté par le port Mesa comme un pilote OpenGL 4.6 sur Vulkan. Toutefois, le bundle livré ne contient actuellement que les frontends `libGLESv1_CM.a` et `libGLESv2.a` : aucune archive `libGL.a` desktop n'est présente. La sonde et l'overlay Kodi ciblent donc explicitement GLES2 ; passer simplement `APP_RENDER_SYSTEM=gl` ne suffirait pas. Un renderer desktop GL exigerait de construire et valider le frontend Mesa correspondant. La sonde de projet utilise `EGL_OPENGL_ES_API` et demande un contexte GLES 2.0 afin de vérifier cette variante sur le matériel.

**Recommandation actuelle :** valider d'abord `APP_RENDER_SYSTEM=gles`, seule API cliente effectivement construite dans le bundle. Si le test GLES2 échoue, diagnostiquer le pilote ou construire le frontend desktop GL avant de reconsidérer `gl` ; ne pas basculer vers une bibliothèque qui n'existe pas dans le bundle.

## ⚙️ ABI `wchar_t`

Le SDK Orbis expose `wchar_t` sur 16 bits, alors que le Clang Linux hôte le traite sur 32 bits par défaut. Les compilations C++ ciblées doivent donc utiliser `-fshort-wchar` et les bibliothèques C++ précompilées doivent correspondre à cette ABI.

Le wrapper CMake du projet épingle `OO_PS4_TOOLCHAIN`, `ORBIS_COMPAT_DIR`, `ORBIS_MESA_SRC` et `ORBIS_MESA_BUILD` sur le même bundle et ajoute `-fshort-wchar` aux flags C++. Le test `toolchain/scripts/test-orbis-sdk-kodi.sh` compile et lie un programme C++ qui impose `static_assert(sizeof(wchar_t) == 2)` et utilise `std::wstring`.

## 🧪 Tests reproductibles

Prérequis hôtes vérifiés : Clang/LLD/LLVM 21.1.8, CMake 4.2.3, Ninja 1.13.2 et glslang 16.2.0.

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export OO_PS4_TOOLCHAIN=/chemin/vers/orbis-sdk-v1/sdk
export PATH=/chemin/vers/llvm/bin:$PATH

toolchain/scripts/test-orbis-sdk-kodi.sh
toolchain/scripts/test-orbis-sdk-kodi-toolchain.sh  # après tools/depends/configure
toolchain/scripts/test-orbis-egl-zink.sh
```

Le test `test-orbis-sdk-kodi-toolchain.sh` lie aussi une cible minimale avec le véritable overlay Kodi : il vérifie l'interpréteur FreeBSD, le lien RADV en `--whole-archive`, l'absence de `vkloader` et le rejet du renderer desktop GL.

La sonde EGL/GLES :
1. récupère `EGL_DEFAULT_DISPLAY` et initialise EGL ;
2. choisit une configuration `EGL_WINDOW_BIT` compatible GLES2 ;
3. crée le contexte GLES2 et une surface fenêtre Orbis ;
4. lit `GL_VERSION` et `GL_RENDERER`, efface l'image et appelle `eglSwapBuffers`.

**Règle de liaison RADV :** la bibliothèque `libvulkan_radeon.a` doit être encadrée par `--whole-archive` / `--no-whole-archive`, avec `--allow-multiple-definition`. Les tables de dispatch générées par Mesa référencent faiblement certaines fonctions ; `--start-group` seul ne force pas l'extraction des objets et laisse des pointeurs nuls. La sonde vérifie maintenant que `vk_common_GetPhysicalDeviceProperties2` est défini dans l'ELF et non laissé non résolu.

## 📦 Résultats des essais sur PS4

- **KODI26001 — échec de packaging :** le titre s'installait et se lançait, mais `libSceFios2.prx` manquait dans `/app0/sce_module/`. Le manifeste GP4 n'incluait pas les modules runtime. Ce défaut a été corrigé dans la [PR #15](https://github.com/Nabouna32/Kodi-PS4/pull/15), fusionnée. Le correctif ajoute `libSceFios2.prx`, `libc.prx` et `sce_sys/about/right.sprx` avec vérification de leurs SHA-256.
- **KODI26002 — échec pendant `eglInitialize` :** les modules `libSceFios2.prx` et `libc.prx` sont désormais chargés. Le log montre `SIGSEGV`, `RIP = 0` et un saut indirect depuis `vk_tramp_GetPhysicalDeviceProperties2` vers une adresse nulle. La pile symbolisée passe par `radv_init_wsi` → `wsi_device_init` → `vk_tramp_GetPhysicalDeviceProperties2`. La cause était la définition faible `vk_common_GetPhysicalDeviceProperties2` non extraite de l'archive RADV dans le lien statique.
- **Correction locale :** la sonde lie désormais tout l'ICD RADV et autorise les définitions dupliquées générées également présentes dans Gallium. Elle ne lie plus le shim `vkloader`, inutile au chargement ICD interne de Zink.

### Nouveau PKG à tester

- **Titre :** Kodi PS4 EGL Zink Smoke (RADV link fix)
- **Title ID :** `KODI26003`
- **Fichier :** `build/output/ps4/retest-radv-linkfix/Kodi-PS4-EGL-Zink-smoke.pkg`
- **SHA-256 :** `da7046ed41701cfc435a9a4d468edf8d8857075dfb7148df3edb79ca4db96c8d`
- **Taille :** 48 824 320 octets
- **Validation locale :** EBoot produit par `create-fself`, symbole RADV vérifié dans l'ELF, modules runtime présents dans le GP4, `pkg_validate` réussi.

Le programme doit afficher un fond bleu uniforme, puis écrire dans les logs la version EGL, `GL_VERSION`, `GL_RENDERER` et `PASS`. Suivi du retest matériel : [issue #13](https://github.com/Nabouna32/Kodi-PS4/issues/13).

Pour capturer les logs, démarrer avant le lancement du PKG :

```bash
PS4_IP=<IP_DE_LA_PS4> \
PS4_LOG_DIR="$PWD/build/output/ps4/retest-radv-linkfix/logs" \
/chemin/vers/orbis-sdk-v1/orbis-compat/scripts/ps4/logs.sh klog
```

Installer `KODI26003` depuis Package Installer puis le lancer depuis le menu de la console. Si l'écran reste noir ou si le programme échoue, conserver le log complet et le code d'erreur. Le test doit être interrompu si la console se bloque ; ne pas conclure à un succès à partir du seul lancement de l'application.

> [!IMPORTANT]
> **État réel :** le lien statique corrigé, l'ELF, l'EBoot et le PKG sont compilés et validés localement. `KODI26002` a été exécuté sur la PS4 et a crashé pendant `eglInitialize`. `KODI26003` n'a pas encore été installé ni exécuté sur console. L'initialisation EGL, le renderer réellement sélectionné et l'affichage restent à confirmer.

## ⚠️ Limites et risques connus

- Le triangle officiel du bundle utilise Vulkan/RADV directement ; il ne valide pas à lui seul EGL/Zink.
- Le bundle contient un PkgTool.Core .NET Core 3.0 qui cherche OpenSSL 1.1. Le projet reconstruit PkgTool depuis LibOrbisPkg en .NET 10 pour utiliser OpenSSL 3 ; ne pas télécharger ni installer une ancienne bibliothèque système.
- Le CMake fournisseur émet un avertissement erroné `gate=unproven` parce qu'il cherche cette chaîne dans un commentaire de `BUNDLE.txt`, alors que la valeur effective est `gate=pass`. Le bundle lui-même passe `verify.sh` ; ne pas modifier ses fichiers pour masquer l'avertissement.
- L'audit de licences du bundle mentionne des notices manquantes ou des origines non entièrement établies. Ne pas redistribuer le bundle ni ses composants avant revue.
- Aucun build Kodi complet, audio, manette, décodage vidéo ou stabilité prolongée n'est validé.
