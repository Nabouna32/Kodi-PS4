# 🎮 Kodi sur PlayStation 4

> Version : 2.15 | Dernière mise à jour : 2026-12-12 03:20 (Europe/Paris)

> [!WARNING]
> **🚧 Projet en développement — Kodi ne compile pas encore pour PS4.**
>
> Ce dépôt documente un portage en cours de Kodi Omega 21.3 vers Orbis OS (PlayStation 4). La configuration CMake complète est validée, FFmpeg 6.0.1 est compilé et le backend GLES 3/EGL est sélectionné ; les unités GUI graphiques ciblées compilent. Le blocage fseeko64 de XBTFReader est corrigé ; le build progresse jusqu'à 1176/1365 avant un nouveau blocage statfs dans Filesystem.cpp (#131), et le window system Kodi natif reste à intégrer (#129). Il n’existe donc pas encore de binaire Kodi final, de PKG utilisable ou de preuve d’affichage de Kodi sur console. Le dépôt s’adresse actuellement aux personnes intéressées par le développement du portage, pas aux utilisateurs cherchant à installer Kodi sur leur PS4.

## 📌 Le projet en bref

L'objectif est de porter [Kodi](https://kodi.tv/) sur PlayStation 4, en s'appuyant sur le bundle [OrbisSDK `orbis-sdk-v1`](https://github.com/orbis-ports/orbis-porting-kit/releases/tag/orbis-sdk-v1).

- 🎯 **Cible :** PlayStation 4 / Orbis OS.
- 🧱 **Base :** Kodi Omega 21.3, commit verrouillé dans [`toolchain/kodi-omega-21.3.lock`](toolchain/kodi-omega-21.3.lock).
- 🛠️ **SDK :** bundle OrbisSDK `orbis-sdk-v1`.
- 📦 **Dépendances :** construites pour Orbis dans `build/deps-orbis/`, séparément du SDK.
- 🧪 **Validation actuelle :** toolchain, isolation, dépendances et configuration CMake Kodi validées. FFmpeg 6.0.1 est compilé ; GLES 3/EGL et les unités GUI ciblées sont validés en compilation. Le correctif fseeko de [XBTFReader (#128)](https://github.com/Nabouna32/Kodi-PS4/issues/128) est compilé ; le build complet s’arrête maintenant sur [statfs dans Filesystem.cpp (#131)](https://github.com/Nabouna32/Kodi-PS4/issues/131).
- 🚧 **À faire :** corriger statfs dans Filesystem.cpp (#131), terminer la compilation et le lien de Kodi, intégrer le window system EGL Orbis (#129), produire un artefact installable, puis valider l’affichage, les entrées et l’audio sur console.

## 🟡 État d'avancement

| Élément | État |
| --- | --- |
| Bundle OrbisSDK et toolchain | Vérifiés par la CI |
| Préfixe et isolation CMake/pkg-config/Meson | Tests dédiés |
| Plusieurs dépendances Orbis | Construites et testées séparément |
| libcdio 0.80 | Compilé, installé et lié dans un smoke ELF Orbis |
| nghttp2 1.46.0 | Compilé, installé et lié dans un smoke ELF Orbis |
| Curl 8.10.0 | Compilé avec TLS OpenSSL et HTTP/2 nghttp2, smoke ELF Orbis lié |
| FlatBuffers 23.3.3 | `flatc` hôte et headers Orbis construits ; smoke ELF Orbis lié avec succès |
| PCRE 8.45 | Compilé, installé et lié dans un smoke ELF Orbis ; détecté par CMake Kodi |
| Configuration CMake complète de Kodi | Réussie ; FFmpeg 6.0.1 configuré et compilé |
| Backend graphique GUI | GLES 3/EGL sélectionné ; unités ciblées compilées |
| Compilation Ninja de Kodi | 1176/1365 ; blocage statfs suivi dans #131 |
| Window system Orbis | À intégrer ; issue #129 |
| Entrées et audio Orbis | À développer |
| PKG et test sur PS4 réelle | Pas disponibles |

> [!NOTE]
> Une dépendance qui compile seule ou un smoke test ELF réussi ne signifie pas que Kodi compile, démarre ou fonctionne sur une PS4. Les validations matérielles ne seront annoncées qu'après un test réel.

## 🚀 Démarrer le travail

### 1. Prérequis

- Windows avec WSL2 et la distribution Ubuntu 26.04, ou Ubuntu 26.04 natif.
- Git et les outils de base du système.
- Un bundle OrbisSDK `orbis-sdk-v1` obtenu depuis sa source officielle autorisée.
- L'accès au dépôt et aux sources nécessaires conformément à leurs licences.

Le chemin du SDK est propre à chaque machine : il n'est pas codé en dur dans le dépôt.

### 2. Récupérer le dépôt

```bash
git clone https://github.com/Nabouna32/Kodi-PS4.git
cd Kodi-PS4
```

### 3. Déclarer le SDK

Adapter le chemin au dossier où le bundle a été extrait :

```bash
export ORBIS_SDK_BUNDLE=/chemin/vers/orbis-sdk-v1
```

### 4. Installer et vérifier les outils hôtes

À faire une fois par environnement :

```bash
bash toolchain/scripts/install-host-tools.sh
```

Le script installe et vérifie les versions verrouillées de CMake, Ninja, LLVM/Clang et des outils nécessaires. Les écarts de versions sont signalés au lieu d'être masqués.

### 5. Configurer puis compiler Kodi

Lorsque toutes les dépendances nécessaires sont présentes, le parcours normal est :

```bash
bash toolchain/scripts/configure-kodi.sh configure
bash toolchain/scripts/build-kodi.sh
```

- 🔎 **CMake d'abord :** configure le projet et expose précisément les dépendances ou fonctionnalités manquantes.
- 🏗️ **Ninja ensuite :** ne lancer que si CMake a terminé avec succès.
- ♻️ Les scripts réutilisent le répertoire incrémental `build/kodi/` et conservent leurs journaux.
- 📄 Les logs et résumés sont écrits dans les répertoires `build/` générés.

> [!WARNING]
> **À ce stade, ces commandes constituent le parcours de développement prévu, pas la promesse d'une compilation réussie.** La configuration Kodi reste bloquée par les dépendances Orbis encore à terminer. Ne lance pas Ninja si la commande CMake échoue.

### 6. Construire une dépendance ciblée

Les scripts dédiés se lancent depuis la racine du dépôt, après déclaration du SDK et installation des outils hôtes. Par exemple, pour libass :

```bash
bash toolchain/scripts/build-libass-orbis.sh
bash toolchain/scripts/build-libcdio-orbis.sh
bash toolchain/scripts/build-nghttp2-orbis.sh
bash toolchain/scripts/build-curl-orbis.sh
```

Le préfixe par défaut est `build/deps-orbis/`. Il peut être personnalisé avec `ORBIS_DEPS_PREFIX`. Les sources, caches et journaux restent dans `build/` et ne sont pas versionnés.

## 🧭 Architecture

- 🧩 Kodi conserve une identité de plateforme Orbis distincte du système CMake générique imposé par le SDK.
- 🔒 Les bibliothèques cibles sont isolées dans `build/deps-orbis/` ; elles ne sont pas mélangées aux bibliothèques Linux hôtes.
- 🧰 Les outils exécutés pendant le build sont compilés pour l'hôte.
- 🩹 Les adaptations des sources amont sont conservées sous forme de patches versionnés et reproductibles.
- 🖥️ Le backend Orbis (fenêtre, présentation graphique, manette et audio) reste un chantier distinct de la compilation des dépendances.

## 📚 Documentation

- [Workflow de compilation](docs/workflow-build.md)
- [Architecture graphique](docs/architecture-graphique.md)
- [Toolchain et dépendances Orbis](toolchain/README.md)
- [Verrou du SDK](toolchain/orbis-sdk-v1.lock)
- [Verrou Kodi Omega 21.3](toolchain/kodi-omega-21.3.lock)
- [Outils natifs](toolchain/native-tools.lock)
- [Règles de contribution et d'automatisation](AGENTS.md)
- [Suivi de la chaîne de dépendances — issue #33](https://github.com/Nabouna32/Kodi-PS4/issues/33)
- [OpenSSL — issue #66](https://github.com/Nabouna32/Kodi-PS4/issues/66) · [nghttp2 — issue #67](https://github.com/Nabouna32/Kodi-PS4/issues/67) · [Curl — issue #68](https://github.com/Nabouna32/Kodi-PS4/issues/68)

## ⚖️ Licences

Kodi et les dépendances conservent leurs licences respectives. Le bundle OrbisSDK contient ses propres conditions et notices : lire `LICENSING.md` et `NOTICE.md` avant toute redistribution. Ce dépôt ne déclare pas de licence globale tant que ce point n'a pas été arbitré.
