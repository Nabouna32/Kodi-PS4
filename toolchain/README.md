# 🧰 Intégration de la chaîne de compilation

> Version : 2.2 | Dernière mise à jour : 2026-12-09 13:47 (Europe/Paris)

Cette documentation couvre le bundle `orbis-sdk-v1`, son intégration CMake et les outils de packaging. Le SDK reste une dépendance externe : aucun binaire du bundle n'est commité.

## 📦 Bundle SDK épinglé

La référence canonique est `toolchain/orbis-sdk-v1.lock`. L'archive officielle `orbis-sdk-v1.tar.gz` est épinglée par SHA-256 :

```text
f4f079a4df334b46a76996f895283904283d6a006f97102aafaa53d4ecfc9622
```

Le bundle intègre les fichiers SDK issus d'OpenOrbis 0.5.4, `orbis-compat` et Mesa 26.3.0-devel/RADV. Cette provenance ne signifie pas qu'un second SDK OpenOrbis doit être installé : **`orbis-sdk-v1` est l'unique bundle à installer et à utiliser**. `verify.sh` vérifie les empreintes, la cohérence de la paire Mesa/orbis-compat et le gate de publication. Après extraction, exécuter `./verify.sh` depuis sa racine.

Le bundle est installé localement hors du dépôt. Tous les scripts et wrappers reçoivent son chemin via `ORBIS_SDK_BUNDLE` ; aucun chemin personnel n'est codé en dur. Le wrapper CMake dérive lui-même les chemins internes du SDK, notamment la variable fournisseur `OO_PS4_TOOLCHAIN` : ne pas exporter cette variable manuellement ni pointer vers une autre installation.

> [!WARNING]
> Ne pas sourcer `env.sh` dans la procédure CMake : ce script matérialise `toolchain/orbis.ini` à partir de `orbis.ini.in` directement dans le bundle. Ce fichier généré n'est pas dans `SHA256SUMS` et fait échouer `verify.sh`. Les scripts du projet n'en ont pas besoin. Si `env.sh` a été utilisé pour un build Meson, supprimer uniquement le `toolchain/orbis.ini` généré après ce build, puis relancer `./verify.sh <racine-du-bundle>`.

## 🔧 Toolchain CMake du projet

Le nom du fichier fournisseur est `toolchain/orbis-sdk.cmake` (et non `orbis.cmake`). Utiliser `toolchain/cmake/orbis-sdk-kodi.cmake`, pas directement la toolchain fournisseur. Le wrapper force les quatre composants (`sdk`, `orbis-compat`, sources Mesa et archives Mesa) à provenir du même bundle et ajoute `-fshort-wchar` aux compilations C++. Le test ABI impose `sizeof(wchar_t) == 2` et lie un programme utilisant `std::wstring`. Le renderer doit être explicite : `APP_RENDER_SYSTEM=gles`. Le wrapper rejette `gl`, car le bundle ne fournit pas de frontend desktop `libGL.a`. Les variables de plateforme `ORBIS_SDK_BUNDLE_ROOT`, `DEPENDS_PATH`, `NATIVEPREFIX` et `APP_RENDER_SYSTEM` sont propagées aux projets `try_compile` de CMake.

Pour préparer le worktree Kodi Omega 21.3 épinglé, exécuter :

```bash
toolchain/scripts/apply-kodi-omega-overlay.sh build/worktrees/kodi-omega-orbis-sdk
```

Le script vérifie le commit amont et exige un worktree propre, applique les patches versionnés puis copie l’overlay. Il modifie volontairement le worktree de build ; ne pas l’exécuter sur le clone de référence.

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH

toolchain/scripts/test-orbis-sdk-kodi.sh
toolchain/scripts/test-orbis-sdk-kodi-toolchain.sh  # après tools/depends/configure
toolchain/scripts/test-orbis-egl-zink.sh
```

Le test ABI seul conserve ses journaux dans `build/experiments/orbis-sdk-kodi-abi-smoke-base/`. Le test complet du wrapper et de l'overlay conserve ses journaux dans `build/experiments/orbis-sdk-kodi-toolchain-smoke/`, notamment `overlay/build.log`.

> [!NOTE]
> Cet avertissement fournisseur `gate=unproven` est un faux positif documenté plus bas. Les sondes valident le chemin ELF/EGL/GLES/Zink/RADV utilisé ici, mais pas la totalité de Kodi ni son fonctionnement sur PS4 réelle.

## 🧰 Dépendances Kodi et incrémentalité

La toolchain, l'ABI C++ et le lien de l'overlay EGL/GLES/RADV sont validés par les tests isolés ci-dessus. La configuration et la compilation complètes de Kodi ne sont pas encore validées.

Des essais locaux ont permis de compiler CMake natif 3.26.4 ainsi que plusieurs dépendances natives et cible. Toutefois, les adaptations des Makefiles Kodi correspondantes sont en cours de découpage en patches indépendants ; elles ne font pas partie de cette PR tant que leurs PR dédiées ne sont pas fusionnées. Les artefacts locaux ne constituent donc pas encore une installation reproductible depuis `main`.

Pour les tests CMake de ce dépôt, les commandes `cmake --build`/Ninja sont relancées sans supprimer le répertoire de build : le générateur ne recompile que les entrées invalidées. Les exécutions répétées des sondes ont confirmé `ninja: no work to do` lorsqu'aucune entrée ne change. Le graphe complet `tools/depends` reste à valider séparément, dépendance par dépendance. Suivi dans l'issue [#12](https://github.com/Nabouna32/Kodi-PS4/issues/12).


## 🧪 Résultat du test matériel EGL/Zink

Le klog de `KODI26004` confirme `EGL 1.5`, `GL_VERSION=OpenGL ES 3.2` et `GL_RENDERER=zink Vulkan 1.3 (PlayStation 4 Liverpool / RADV ORBIS)`. Le WSI initialise le scan-out 1920×1080 et entre dans `queue_present`, mais l'écran est resté noir. À la fermeture, la PS4 signale `CPU_FAULT_SUBMITDONE_TIMEOUT_IN_SUSPEND_ASYNC` (`0xa0d0c00a`) ; le rapport système précise qu'il ne s'agit pas d'un crash GPU.

Le PKG `KODI26005` (`build/output/ps4/retest-multiframe/Kodi-PS4-EGL-Zink-smoke.pkg`, SHA-256 `682ccaade32e21dbe6949749e7afe0ba8b1dcdbddd0fdf9d9e225b62ea7772f2`) soumet trois frames et appelle `glFinish` pour tester le présent différé d'une frame. Il est validé localement ; le test PS4 reste en attente.

## 🎮 Sonde EGL / GLES / Zink / RADV

Le bundle contient une plateforme EGL Orbis native. Elle sélectionne Zink, expose une surface fenêtre et transmet les swaps via Kopper, Vulkan et le WSI Orbis vers `sceVideoOut`. La sonde de projet crée un contexte GLES2, demande une surface fenêtre et appelle `eglSwapBuffers` :

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
export PATH=/chemin/vers/llvm/bin:$PATH

toolchain/scripts/test-orbis-egl-zink.sh
```

Le test vérifie l'ELF PIE, les dépendances Sony et la présence des symboles EGL, GLES, Zink, RADV et WSI. Il génère un EBoot dans `build/experiments/orbis-egl-zink-smoke-radv-linkfix/build/`. Seul le test sur PS4 confirme l'initialisation EGL et l'image affichée.

Le lien statique embarque l'ICD RADV avec `--whole-archive` et `--allow-multiple-definition`, conformément au script `glrun.sh` du commit Mesa épinglé. Les tables de dispatch générées par Mesa utilisent des références faibles : `--start-group` seul laisse certains pointeurs nuls et provoque un saut à l'adresse zéro dès `eglInitialize`. La sonde OpenGL ne lie pas le shim `vkloader`, réservé aux applications qui appellent directement l'API Vulkan. Le bundle ne fournit pas de frontend desktop `libGL.a` : la configuration Kodi actuelle exige donc `APP_RENDER_SYSTEM=gles`. Pour `gl`, il faudra d'abord construire et valider un frontend Mesa desktop distinct.

## 📦 Packaging et modules runtime PS4

Le script `package-orbis-egl-zink-smoke.sh` est temporairement suspendu. Il attend les modules runtime `libSceFios2.prx`, `libc.prx` et `right.sprx` ; leurs chemins et leur présence dans l'archive `orbis-sdk-v1` doivent encore être vérifiés par une CI fraîche.

> [!WARNING]
> Le script échoue explicitement pendant cette vérification. Il ne doit pas chercher ces fichiers dans une installation OpenOrbis externe : le seul SDK autorisé est le bundle OrbisSDK. Ne pas réinstaller OpenOrbis, ne pas définir `OPENORBIS_SDK_ROOT` ou `OO_PS4_TOOLCHAIN` manuellement et ne pas copier des modules provenant d'une autre installation.

Les empreintes de ces modules dans `toolchain/orbis-sdk-v1.lock` permettent de les identifier, mais ne prouvent ni leur présence ni leur absence dans l'archive. La CI doit inventorier le bundle épinglé, retrouver les chemins exacts et vérifier les empreintes avant de réactiver le packaging. Les anciens PKG KODI26003 à KODI26005 ont été produits avec ces fichiers avant le retrait de l'installation séparée : ils ne démontrent pas que le packaging est reproductible depuis le bundle actuel.

Les nouveaux PKG doivent rester dans `build/output/ps4/`. Tant que la CI n'a pas confirmé la présence, les chemins et les empreintes des modules runtime dans le bundle, aucun nouveau PKG de cette sonde ne doit être généré. Une validation locale d'un PKG existant ne remplace jamais l'installation et le lancement sur PS4 réelle. Le suivi de cette migration est dans l'issue [#22](https://github.com/Nabouna32/Kodi-PS4/issues/22).

### ⚠️ PkgTool et OpenSSL

Le bundle inclut encore un PkgTool.Core autonome ciblant .NET Core 3.0, qui cherche OpenSSL 1.1 et ne fonctionne pas directement sur Ubuntu 26.04/OpenSSL 3. Le projet reconstruit LibOrbisPkg depuis le commit épinglé `72370ca3739e0708250695046b3886e50452dee7` avec le SDK .NET `10.0.405`. N'installer ni ne télécharger OpenSSL 1.1 pour contourner ce problème.

### ⚠️ Avertissement CMake fournisseur

Le fichier CMake du bundle cherche la chaîne `gate=unproven` dans tout `BUNDLE.txt` et la trouve dans un commentaire, alors que la valeur effective est `gate=pass`. L'avertissement est donc erroné ; `verify.sh` passe. Le projet ne modifie pas le bundle fournisseur pour le masquer.

### ⚖️ Licences

Lire `LICENSING.md` et `NOTICE.md` dans le bundle avant toute redistribution. Son audit recense encore des incertitudes sur des notices et certaines origines. Ne pas supposer que la réussite de `verify.sh` constitue une validation juridique.

## 🧰 PkgTool.Core : construction .NET 10

Les scripts `build-pkgtool.sh`, `pkgtool.sh` et `test-pkgtool.sh` reconstruisent PkgTool depuis LibOrbisPkg épinglé et valident les opérations SFO et PKG. Ils sont conservés comme outil du projet, indépendamment du binaire .NET Core 3.0 fourni par le bundle.

Prérequis : Linux x86-64, Bash, curl, git, tar, .NET SDK 10.0.405 ou accès à Microsoft pour le bootstrap, et OpenSSL 3. Aucun changement de bibliothèque système n'est requis.

### Versions et provenance

| Élément | Version / référence |
| --- | --- |
| SDK .NET | `10.0.405` |
| Runtime .NET | `10.0.16` |
| Archive Linux x64 | [Microsoft .NET 10](https://dotnet.microsoft.com/en-us/download/dotnet/10.0), SHA-512 vérifié avant extraction |
| SHA-512 | `04194d97c08e371b9a91fa0617ad23dc6b228d3f7c776201c01af1433d569f95f3f30c88c6617c3bbc70f54eb8b4c4333a8b02bdb3ec80fb684dce54e2a37da5` |
| Sources LibOrbisPkg | [commit épinglé](https://github.com/maxton/LibOrbisPkg/tree/72370ca3739e0708250695046b3886e50452dee7), LGPL-3.0 |
| Adaptation | `toolchain/patches/liborbispkg-net10.patch` |

Le script `build-pkgtool.sh` réutilise .NET 10.0.405 s'il est déjà dans le `PATH` ou défini par `KODI_PS4_DOTNET`. Sinon, il télécharge l'archive Microsoft, vérifie son SHA-512 et l'extrait sous `build/tools/`. Les sources, caches NuGet et sorties compilées restent sous `build/`.

Commandes utiles :

```bash
toolchain/scripts/build-pkgtool.sh
toolchain/scripts/pkgtool.sh version
toolchain/scripts/test-pkgtool.sh
```

Le script définit `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1` pour ne pas dépendre du paquet ICU de l'hôte. Les avertissements amont `CA2022`, `SYSLIB0021` et `SYSLIB0048` restent visibles et ne sont pas supprimés. L'extraction PFS/PKG et le déchiffrement EEKPfs restent à auditer avant validation.

## 🔁 Workflow de build

Le déroulement canonique — CI fraîche, corrections ciblées en PR, builds locaux incrémentaux lorsque le poste est disponible — est défini dans [docs/workflow-build.md](../docs/workflow-build.md). Ce document fait foi pour l'ordre des étapes et les preuves attendues.

## 🔎 Références

- [Architecture graphique et statut des tests](../docs/architecture-graphique.md)
- [Issue #22 — alignement OrbisSDK et packaging](https://github.com/Nabouna32/Kodi-PS4/issues/22)
- [Issue #12 — migration SDK et validation Zink/RADV](https://github.com/Nabouna32/Kodi-PS4/issues/12)
