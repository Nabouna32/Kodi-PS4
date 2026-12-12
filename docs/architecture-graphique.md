# 🎮 Architecture graphique PS4

> Version : 2.2 | Dernière mise à jour : 2026-12-12 03:20 (Europe/Paris)

## Choix du renderer Kodi

Le renderer Kodi ciblé est **OpenGL ES 3**, pas le renderer OpenGL desktop.

La plateforme Orbis configure explicitement :
- `APP_RENDER_SYSTEM=gles` ;
- la dépendance Kodi `OpenGLES`, qui crée `OpenGL::GLES` et définit `HAS_GLES=3` ;
- la dépendance `EGL`, qui crée `EGL::EGL` et définit `HAS_EGL=1`.

Ces définitions sont reliées aux vrais headers et archives du bundle `orbis-sdk-v1`. Elles ne sont pas ajoutées artificiellement pour contourner les erreurs GUI.

## Chaîne de rendu visée

```mermaid
flowchart TD
  A[Kodi GUI / renderer GLES 3] --> B[libGLESv2.a]
  B --> C[Mesa Gallium]
  C --> D[Zink]
  D --> E[Vulkan]
  E --> F[RADV]
  F --> G[GPU PS4 Liverpool]
  H[EGL Orbis] --> A
  H --> I[Surface EGL native Orbis]
  I --> D
```

Le bundle fournit les composants statiques suivants :
- `libGLESv2.a` : frontend GLES ;
- `libEGL.a` : EGL, dont l'objet `drivers_dri2_platform_orbis.c.o` ;
- `libgallium-26.3.0-devel.a` : implémentation Gallium, dont Zink ;
- `libvulkan_radeon.a` : pilote RADV ;
- le `libz.a` construit avec ce bundle Mesa.

La plateforme CMake Orbis importe explicitement ces artefacts et les ajoute à la liaison finale. Les headers GLES3 proviennent du même bundle Mesa. Le choix GLES évite d'activer le chemin GL desktop et ses hypothèses de fenêtre Linux/FreeBSD.

## Renderer et window system Kodi : deux chantiers distincts

La sélection CMake du renderer et la compilation des unités GUI ne fournissent pas, à elles seules, un window system Kodi fonctionnel.

Le port possède actuellement `CPlatformOrbis`, dérivé de `CPlatformPosix`, mais aucune classe `CWinSystemOrbis` enregistrée dans `CWindowSystemFactory`. L'intégration de la fenêtre EGL native, de la présentation, des événements et du cycle de vie est suivie dans [l'issue #129](https://github.com/Nabouna32/Kodi-PS4/issues/129).

## Validation matérielle connue

Le smoke matériel KODI26004 de [l'issue #13](https://github.com/Nabouna32/Kodi-PS4/issues/13) confirme EGL 1.5, OpenGL ES 3.2, `GL_RENDERER=zink Vulkan 1.3 (PlayStation 4 Liverpool / RADV ORBIS)`, la création du contexte et la soumission d'une frame.

La présentation visible n'est toutefois **pas validée** : l'écran reste noir malgré l'entrée dans la file de présentation. Le log signale aussi un timeout de suspension distinct d'un crash GPU. Le test multi-frame KODI26005 reste à confirmer sur PS4 réelle.

## Validation de compilation

La configuration CMake locale trouve OpenGLES et EGL dans le bundle. Les commandes GUI contiennent `HAS_GLES=3` et `HAS_EGL=1`.

Les unités `GUIFontCache.cpp`, `GUIFontTTF.cpp`, `GUIFontTTFGLES.cpp`, `GUITextureGLES.cpp`, `GLUtils.cpp` et `EGLUtils.cpp` compilent. Le défaut fseeko64 de XBTFReader.cpp a été corrigé dans [l'issue #128](https://github.com/Nabouna32/Kodi-PS4/issues/128) : Orbis utilise fseeko avec un off_t 64 bits. L'objet compile ; le build complet atteint 1176/1365 avant un défaut statfs indépendant dans Filesystem.cpp, suivi dans [l'issue #131](https://github.com/Nabouna32/Kodi-PS4/issues/131).

Aucun binaire Kodi final ni lancement de Kodi complet sur PS4 n'est validé à ce stade.

## ABI

Le SDK cible une ABI où `wchar_t` mesure 16 bits. Les compilations C++ destinées à Orbis doivent respecter cette ABI et utiliser des bibliothèques C++ compatibles.
