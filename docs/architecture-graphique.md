# 🎮 Architecture graphique PS4

> Version : 2.0 | Dernière mise à jour : 2026-12-09 15:36 (Europe/Paris)

## Architecture cible

Kodi utilise son renderer GLES. EGL fournit la surface Orbis, Mesa Zink traduit OpenGL ES vers Vulkan, RADV pilote le GPU Liverpool et le WSI Orbis présente les images via `sceVideoOut`.

```mermaid
flowchart TD
  A[Kodi GLES] --> B[EGL Orbis]
  B --> C[Mesa Zink]
  C --> D[Vulkan RADV]
  D --> E[GPU Liverpool]
  E --> F[WSI Orbis / sceVideoOut]
```

## Capacités du bundle

Le bundle `orbis-sdk-v1` regroupe le SDK Orbis, `orbis-compat` et Mesa/RADV dans une distribution épinglée. Les frontends GLES sont fournis par le bundle. La présence d'un frontend desktop `libGL.a` n'est pas requise pour le profil GLES visé.

## ABI

Le SDK cible une ABI où `wchar_t` mesure 16 bits. Les compilations C++ destinées à Orbis doivent respecter cette ABI et utiliser des bibliothèques C++ compatibles.

## Validation

La chaîne graphique complète de Kodi n'est pas encore configurée ni compilée par la CI. La validation commencera après l'inspection du bundle et progressera par étapes jusqu'au build minimal de Kodi.

Les résultats des essais sur console et les klogs sont conservés dans le suivi des tests matériels, pas dans cette documentation d'architecture.
