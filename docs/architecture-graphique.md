# 🎮 Architecture graphique PS4

> Version : 1.1 | Dernière mise à jour : 2026-12-09 04:54 (Europe/Paris)

## 📌 Résumé

Le portage utilise le renderer OpenGL standard de Kodi. La plateforme EGL Orbis de Mesa relie les surfaces de fenêtre à Zink/Kopper, puis à RADV et au WSI `sceVideoOut`. Cette chaîne est présente dans le bundle et la sonde a été compilée, liée et packagée ; son exécution sur console reste à confirmer.

## 🧱 Chaîne retenue

```mermaid
flowchart TD
  A[ Kodi : RenderSystemGL / GLES ] --> B[ EGL : plateforme Orbis ]
  B --> C[ Mesa Zink / Kopper ]
  C --> D[ Vulkan loader Orbis ]
  D --> E[ RADV : GPU Liverpool ]
  E --> F[ WSI Orbis : VK_EXT_headless_surface ]
  F --> G[ sceVideoOut : affichage ]
```

- **Kodi** : conserver `RenderSystemGL` ou `RenderSystemGLES`. Aucun traducteur maison d'instructions graphiques.
- **EGL Orbis** : `eglGetDisplay(EGL_DEFAULT_DISPLAY)` sélectionne la plateforme native du build. Pour créer une fenêtre, le pilote Orbis exige une valeur `EGLNativeWindowType` non nulle ; la convention documentée par Mesa est `(EGLNativeWindowType)1`.
- **Zink/Kopper** : le contexte OpenGL est traduit en commandes Vulkan. La plateforme EGL Orbis choisit explicitement `zink` et refuse l'initialisation si Kopper est désactivé ; aucun fallback logiciel silencieux.
- **RADV** : pilote Vulkan ciblant le GPU PS4 Liverpool.
- **WSI Orbis** : utilise `VK_EXT_headless_surface` comme surface Vulkan et réalise le scan-out avec `sceVideoOut`. L'application n'ouvre pas elle-même une fenêtre Sony ; le WSI possède le cycle de vie vidéo.

La chaîne décrite dans le code Mesa est : `eglSwapBuffers` → Kopper → `vkQueuePresentKHR` → `VK_EXT_headless_surface` → `wsi_orbis` → `sceVideoOut`.

Sources épinglées dans le bundle :
- Mesa `orbis-ports/mesa-ps4`, commit `1a59cc147b54e3970814b37313e2f27357672e9d` : [plateforme EGL Orbis](https://github.com/orbis-ports/mesa-ps4/blob/1a59cc147b54e3970814b37313e2f27357672e9d/src/egl/drivers/dri2/platform_orbis.c) et [WSI Orbis](https://github.com/orbis-ports/mesa-ps4/blob/1a59cc147b54e3970814b37313e2f27357672e9d/src/vulkan/wsi/wsi_orbis.c).
- Bundle `orbis-sdk-v1`, construit le 2026-09-18 ; manifest et empreintes vérifiés par `verify.sh`.

## 🧭 Choix GL ou GLES

Zink est présenté par le port Mesa comme un pilote OpenGL 4.6 sur Vulkan. Le bundle contient également les archives EGL et GLES2. La sonde de projet utilise actuellement `EGL_OPENGL_ES_API` et demande un contexte GLES 2.0 afin de vérifier cette variante sur le matériel.

**Recommandation provisoire :** conserver le renderer Kodi standard et ne fixer `APP_RENDER_SYSTEM` qu'après le test console. Si le test GLES2 réussit, `gles` reste envisageable ; sinon, privilégier `gl`, qui correspond à la capacité OpenGL annoncée de Zink. Ne pas déduire la prise en charge GLES du seul fait que `libGLESv2.a` existe.

## ⚙️ ABI `wchar_t`

Le SDK Orbis expose `wchar_t` sur 16 bits, alors que le Clang Linux hôte le traite sur 32 bits par défaut. Les compilations C++ ciblées doivent donc utiliser `-fshort-wchar` et les bibliothèques C++ précompilées doivent correspondre à cette ABI.

Le fichier fournisseur `toolchain/orbis-sdk.cmake` ne passe pas ce drapeau. Le projet garde le bundle intact et utilise `toolchain/cmake/orbis-sdk-kodi.cmake`, qui :

- épingle `OO_PS4_TOOLCHAIN`, `ORBIS_COMPAT_DIR`, `ORBIS_MESA_SRC` et `ORBIS_MESA_BUILD` sur le même bundle ;
- ajoute `-fshort-wchar` aux flags C++ ;
- refuse un bundle incomplet ou des chemins manquants.

Le test `toolchain/scripts/test-orbis-sdk-kodi.sh` compile et lie un programme C++ qui impose `static_assert(sizeof(wchar_t) == 2)` et utilise `std::wstring`.

## 🧪 Tests reproductibles

Prérequis hôtes vérifiés : Clang/LLD/LLVM 21.1.8, CMake 4.2.3, Ninja 1.13.2 et glslang 16.2.0.

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH

toolchain/scripts/test-orbis-sdk-kodi.sh
toolchain/scripts/test-orbis-egl-zink.sh
```

La sonde EGL/GLES :
1. récupère `EGL_DEFAULT_DISPLAY` et initialise EGL ;
2. choisit une configuration `EGL_WINDOW_BIT` compatible GLES2 ;
3. crée le contexte GLES2 et une surface fenêtre Orbis ;
4. lit `GL_VERSION` et `GL_RENDERER`, efface l'image et appelle `eglSwapBuffers`.

Le lien statique doit contenir les symboles EGL, GLES, Zink, RADV et WSI Orbis, ainsi que les dépendances dynamiques Sony `libSceGnmDriver.so`, `libSceVideoOut.so` et `libkernel.so`.

## 📦 Sonde prête pour la PS4

Le premier PKG `KODI26001` est conservé comme trace du test initial. Le paquet corrigé à retester est généré sous :

`build/output/ps4/retest-fios2/Kodi-PS4-EGL-Zink-smoke.pkg`

Le premier PKG (`KODI26001`) a bien été installé et son exécutable a été lancé, mais le processus a été arrêté avant l'entrée dans le code de la sonde : le log console signale l'absence de `/app0/sce_module/libSceFios2.prx` (`PRX_SCE_MODULE_LOAD_ERROR`, `0xa0020102`). Ce résultat ne valide ni n'invalide EGL/Zink/RADV.

**Cause racine corrigée dans le packaging :** le script créait le répertoire `sce_module/` mais ne déclarait aucun fichier de ce répertoire dans la liste `--files` de `create-gp4`. Il omettait également les deux modules runtime standard et `sce_sys/about/right.sprx` attendus par le modèle de paquet OpenOrbis. Le script inclut maintenant `libSceFios2.prx`, `libc.prx` et `right.sprx`, après vérification de leurs empreintes SHA-256 épinglées. Les binaires proviennent de l'installation OpenOrbis 0.5.4, pas du bundle `orbis-sdk-v1`.

Un nouveau PKG de retest a été créé et validé localement :
- Titre : `Kodi PS4 EGL Zink Smoke (modules)` (`KODI26002`).
- Fichier : `build/output/ps4/retest-fios2/Kodi-PS4-EGL-Zink-smoke.pkg`.
- SHA-256 : `f67ff48d619cb76733c0092eb6ba416214a8d97f6e916a21393f4c079cddf210`.
- GP4 : `build/output/ps4/retest-fios2/Kodi-PS4-EGL-Zink-smoke.gp4` (les trois fichiers runtime figurent dans la liste).
- Validation locale : toutes les empreintes et signatures du PKG passent `pkg_validate`.

Suivi du test matériel : [issue #13](https://github.com/Nabouna32/Kodi-PS4/issues/13). Le programme doit afficher un fond bleu uniforme, puis écrire dans les logs la version EGL, `GL_VERSION`, `GL_RENDERER` et `PASS`.

Pour capturer les logs, démarrer avant le lancement du PKG le récepteur fourni par `orbis-compat` :

```bash
PS4_IP=<IP_DE_LA_PS4> \
PS4_LOG_DIR="$PWD/build/output/ps4/logs" \
/chemin/vers/orbis-sdk-v1/orbis-compat/scripts/ps4/logs.sh klog
```

Lancer ensuite le PKG depuis le menu d'installation des paquets de la PS4. Si l'écran reste noir ou si le programme échoue, conserver le log complet et le code d'erreur EGL. Le test doit être interrompu si la console se bloque ; ne pas conclure à un succès à partir du seul lancement de l'application.

> [!IMPORTANT]
> **État réel :** le premier lancement console a échoué avant l'entrée dans la sonde, à cause des modules PRX absents du PKG. Le packaging a été corrigé et un second PKG a été validé localement ; son installation et son exécution sur PS4 restent à faire. EGL, le renderer réellement sélectionné et l'affichage ne sont donc toujours pas validés.

## ⚠️ Limites et risques connus

- Le triangle officiel du bundle utilise Vulkan/RADV directement ; il ne valide pas à lui seul EGL/Zink.
- Le bundle contient un PkgTool.Core .NET Core 3.0 qui cherche OpenSSL 1.1. Le projet reconstruit PkgTool depuis LibOrbisPkg en .NET 10 pour utiliser OpenSSL 3 ; ne pas télécharger ni installer une ancienne bibliothèque système.
- Le CMake fournisseur émet un avertissement erroné `gate=unproven` parce qu'il cherche cette chaîne dans un commentaire de `BUNDLE.txt`, alors que la valeur effective est `gate=pass`. Le bundle lui-même passe `verify.sh` ; ne pas modifier ses fichiers pour masquer l'avertissement.
- L'audit de licences du bundle mentionne des notices manquantes ou des origines non entièrement établies. Ne pas redistribuer le bundle ni ses composants avant revue.
- Aucun build Kodi complet, audio, manette, décodage vidéo ou stabilité prolongée n'est validé.
