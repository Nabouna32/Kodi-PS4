# 🧰 Intégration de la chaîne de compilation

Ce répertoire contient les adaptations et scripts propres au portage. Le SDK OpenOrbis reste une dépendance externe : il n'est ni copié dans Git ni supposé installé dans un emplacement fixe.

## 📦 PkgTool.Core sans OpenSSL 1.1

La version Linux fournie avec OpenOrbis 0.5.4 est un ancien binaire .NET Core 3.0 qui cherche les bibliothèques OpenSSL 1.1. Les distributions Linux récentes fournissent OpenSSL 3. Nous ne remplaçons pas les bibliothèques système et ne téléchargeons pas une ancienne bibliothèque cryptographique pour la déposer dans un répertoire privé.

À la place, le projet reconstruit l'outil officiel **LibOrbisPkg / PkgTool.Core** depuis le commit épinglé `72370ca3739e0708250695046b3886e50452dee7`, en ciblant **.NET 10**. Cette version de .NET utilise l'interface OpenSSL 3 sur les distributions modernes.

### Versions et provenance

| Élément | Version / référence |
| --- | --- |
| SDK .NET | `10.0.405` |
| Runtime .NET | `10.0.16` |
| Archive SDK Linux x64 | Microsoft, `builds.dotnet.microsoft.com` |
| SHA-512 de l'archive | `04194d97c08e371b9a91fa0617ad23dc6b228d3f7c776201c01af1433d569f95f3f30c88c6617c3bbc70f54eb8b4c4333a8b02bdb3ec80fb684dce54e2a37da5` |
| Sources LibOrbisPkg | `maxton/LibOrbisPkg`, commit `72370ca3739e0708250695046b3886e50452dee7`, licence LGPL-3.0 |
| Adaptation | `patches/liborbispkg-net10.patch` |

Le SDK .NET 10 est une branche LTS. Les versions 8 et 9 ont atteint leur fin de support en novembre 2026 ; nous ne les utilisons donc pas.

Sources officielles : [téléchargements .NET 10](https://dotnet.microsoft.com/en-us/download/dotnet/10.0), [métadonnées et empreintes des releases Microsoft](https://builds.dotnet.microsoft.com/dotnet/release-metadata/10.0/releases.json), [sources LibOrbisPkg](https://github.com/maxton/LibOrbisPkg/tree/72370ca3739e0708250695046b3886e50452dee7).

### 🚀 Construction

Depuis n'importe quel répertoire :

```bash
./chemin/vers/Kodi-PS4/toolchain/scripts/build-pkgtool.sh
```

Le script :
1. déduit la racine du projet depuis son propre emplacement ;
2. réutilise le SDK .NET 10.0.405 trouvé dans le PATH ou via KODI_PS4_DOTNET ; sinon, télécharge le SDK Microsoft épinglé dans build/ ;
3. vérifie son SHA-512 avant extraction ;
4. récupère LibOrbisPkg au commit exact ;
5. applique le patch de ciblage .NET 10 sans toucher au dépôt Kodi upstream ;
6. compile PkgTool.Core dans le répertoire local ignoré `build/tools/`.

Les téléchargements, sources de travail, caches NuGet et sorties compilées restent sous `build/`, ignoré par Git. Aucun chemin personnel, nom d'utilisateur ou emplacement global n'est codé en dur.

### Utilisation

Le wrapper lance automatiquement la construction si nécessaire. Le script de test effectue un contrôle de fumée sans dépendre d’un sample Orbis :

```bash
toolchain/scripts/pkgtool.sh version
toolchain/scripts/pkgtool.sh pkg_build chemin/vers/projet.gp4 chemin/vers/sortie
toolchain/scripts/test-pkgtool.sh
```

Un SDK .NET 10.0.405 déjà présent dans le PATH est réutilisé automatiquement. Pour un emplacement personnalisé, définir `KODI_PS4_DOTNET` avec le chemin vers son exécutable `dotnet`. Le numéro de version est contrôlé avant compilation.

### Prérequis hôtes

- Linux x86-64 ;
- `bash`, `curl`, `git`, `tar`, `sha512sum`, `cmp`, `readlink` et les utilitaires GNU usuels ;
- bibliothèques système de base et OpenSSL 3 (`libssl.so.3` / `libcrypto.so.3`) ;
- accès réseau à Microsoft et GitHub lors du premier bootstrap.

`DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1` est défini pour rendre le CLI indépendant de la présence du paquet ICU sur les installations minimales. Le CLI de PkgTool n'a pas besoin de services de localisation.

### 🎮 Sonde SDL2 / EGL pour PS4

Le SDK OpenOrbis 0.5.4 fournit un `libSDL2.a` compilé avec les pilotes PS4 (`SDL_ps4video`, `SDL_ps4audio` et le rendu PS4), ainsi que `libScePigletv2VSH.so`, qui exporte les fonctions EGL et OpenGL ES.

Pour vérifier cette base depuis un hôte Linux équipé de Clang et LLD :

```bash
OO_PS4_TOOLCHAIN=/chemin/vers/OpenOrbis toolchain/scripts/probe-ps4-sdl-egl.sh
```

Le script compile puis lie un petit ELF PIE qui initialise SDL2, crée une fenêtre OpenGL ES et appelle `glGetString`. Il vérifie le format ELF et les dépendances dynamiques Sony attendues. Il conserve les sources et l'ELF de test sous `build/experiments/ps4-sdl-egl-probe/`.

Cette sonde valide uniquement la compilation et l'édition de liens. Elle ne prouve ni le démarrage du programme sur une PS4, ni l'intégration de SDL2 dans Kodi. La piste retenue pour le portage est un backend Kodi PS4 dédié autour de `SDL2/Piglet` ; le backend `FreeBSD/GBM` standard n'est pas adapté à la console.

### 🔎 Limites

Cette intégration valide la reconstruction et les fonctions de création/validation de PKG. Elle ne constitue pas une validation du build Kodi complet ni du lancement sur PS4. Le SDK OpenOrbis 0.5.4 continue d'être requis séparément pour les compilations Orbis.

Le code source LibOrbisPkg épinglé émet encore des avertissements d'analyse (`CA2022` sur certaines lectures de flux, `SYSLIB0021` et `SYSLIB0048` sur des API cryptographiques historiques). Ils ne sont ni masqués ni corrigés par le simple changement de framework. Cette intégration valide la création et la validation d'un PKG ainsi que les commandes SFO ; les fonctions d'extraction PFS/PKG et le déchiffrement EEKPfs restent à auditer avant de les considérer comme validés.
