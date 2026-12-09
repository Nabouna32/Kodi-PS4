# Kodi-PS4

Projet de portage indépendant de [Kodi](https://kodi.tv/) sur PlayStation 4 via [OpenOrbis](https://github.com/OpenOrbis).

> **État du projet :** initialisation. La base source Kodi est fixée à Omega 21.3 ; l'architecture du portage PS4, sa faisabilité complète, les dépendances de plateforme et la méthode de compilation restent à valider. Aucune compatibilité avec une console réelle n'est revendiquée à ce stade.

## Objectifs

- Étudier les possibilités techniques d'exécution de Kodi sur PlayStation 4.
- Définir une architecture et une chaîne de compilation reproductibles.
- Documenter les dépendances, les contraintes de plateforme et les validations.
- Préserver une séparation claire entre les tests locaux, les builds et les essais sur matériel réel.

## Démarrage

Le dépôt est au stade de validation de faisabilité. Consultez [AGENTS.md](AGENTS.md) avant toute intervention. Les instructions de contribution et de signalement de vulnérabilités sont disponibles dans [CONTRIBUTING.md](CONTRIBUTING.md) et [SECURITY.md](SECURITY.md).

La chaîne OpenOrbis permet déjà de compiler l'exemple officiel `hello_world` et l'outil PkgTool a été reconstruit pour fonctionner avec OpenSSL 3. En revanche, la configuration et la compilation de Kodi pour PS4 ne sont pas encore validées. Consultez [toolchain/README.md](toolchain/README.md) pour construire et tester PkgTool. Ces validations partielles ne constituent pas un build Kodi.

## Statut des validations

| Validation | État |
| --- | --- |
| Exemple officiel OpenOrbis `hello_world` | Compilé avec succès |
| PkgTool.Core reconstruit (.NET 10 / OpenSSL 3) | Compilation et tests de fumée réussis |
| Création et validation d'un PKG de test | Réussies sur l'exemple `hello_world` |
| Configuration CMake de Kodi pour PS4 | Échec ; dépendances et chaîne de compilation à diagnostiquer |
| Compilation complète de Kodi | Non réalisée |
| Tests sur émulateur | Non réalisés |
| Tests sur PS4 réelle | Non réalisés |

## Licence

Aucune licence n'est encore déclarée. Les droits sur Kodi, ses composants et les éventuelles contributions tierces restent soumis à leurs licences respectives. Ne présumez pas que le contenu de ce dépôt peut être redistribué sans vérification.

## Structure de l'espace de travail

| Chemin | Rôle |
| --- | --- |
| upstream/kodi-omega/ | Clone de référence Kodi 21.3 (commit a3a448d26b8d560a65655dab2cd122994dc4e146), épinglé et conservé intact. Les adaptations du portage ne doivent jamais y être développées. |
| reference/kodi-ps5/ | Ancien portage PS5, consulté uniquement comme référence technique. |
| build/experiments/ | Échantillons OpenOrbis, outils hôtes et essais de configuration/compilation locaux. Ces résultats ne sont pas des preuves de build Kodi réussi. |
| build/worktrees/ | Worktrees Git temporaires utilisés pour les vérifications isolées. |
| toolchain/ | Intégration, configuration et documentation propres au projet pour la chaîne de compilation. |
| patches/, overlay/, shims/, scripts/ | Emplacements réservés aux adaptations maintenues du portage, scripts et composants spécifiques PS4. |

Le SDK OpenOrbis 0.5.4 reste installé séparément dans ~/dev/toolchains/OpenOrbis/ et sa version doit être déclarée et vérifiable par les scripts du projet. Les dépendances nécessaires à la compilation et à la création des paquets doivent être résolues de façon reproductible par le projet ; aucune correction ne doit dépendre d'une bibliothèque ajoutée manuellement sur un poste particulier.
