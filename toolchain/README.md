# Chaîne de compilation du projet

Ce répertoire contient uniquement l'intégration propre au portage : fichiers toolchain CMake, scripts pour installation et vérification, documentation des versions requises.

Le SDK OpenOrbis reste hors de Git. L'installation locale de référence est ~/dev/toolchains/OpenOrbis/, avec le lien current pointant vers une version explicite. Les scripts du projet devront vérifier cette version et documenter toutes les dépendances hôtes nécessaires, sans supposer leur présence préalable.

Toute dépendance de compatibilité requise par un outil OpenOrbis (notamment les bibliothèques OpenSSL attendues par PkgTool.Core) devra être détectée, obtenue depuis une source officielle, vérifiée cryptographiquement et installée/utilisée de manière isolée et automatisée par le projet. Une manipulation manuelle propre à une machine ne constitue pas une solution reproductible.
