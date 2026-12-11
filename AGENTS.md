# 🤖 AGENTS.md — Règles de travail de l'agent

## 📌 Résumé

Ce fichier fixe les règles de travail de tout agent ou contributeur sur ce dépôt. Il est organisé en trois blocs : le noyau vital (à lire en premier), les règles communes à tous les dépôts, puis les règles propres au portage Kodi PS4. En cas d'écart avec les instructions personnelles de l'agent, ce fichier fait foi et l'écart est signalé.

---

## 🔴 Noyau vital

> [!IMPORTANT]
> Ces 10 règles sont volontairement reprises dans les instructions personnelles de l'agent. Elles priment sur tout le reste.

1. **Rien seulement en local** — Tout travail est commité et poussé sur une branche distante à chaque étape cohérente (environ 15 min ou 10 fichiers au maximum), même incomplet ou en échec (commit WIP). La validation conditionne la fusion, jamais le commit.
2. **Une issue, une branche, une PR** — Une issue existe avant tout travail. Une évolution = une branche dédiée = une PR, ouverte en brouillon dès le premier push et liée à son issue. Fusion en squash pour garder un historique lisible malgré les commits WIP.
3. **Fusion par l'agent** — Jamais de push direct sur la branche principale. L'agent fusionne lui-même dès que les vérifications locales pertinentes sont réussies. Après fusion : `checkout main`, `pull`, suppression des branches locale et distante.
4. **Autonomie sur les erreurs** — Une erreur de build, test ou lint dans le périmètre de la PR se traite seule : lire les logs soi-même, corriger, relancer, sans demander. Ne jamais faire copier-coller à Benjamin ce que l'agent peut lire. Après 3 essais sur la même erreur ou 15 min sans progrès : stop et rapport de blocage dans l'issue (cause probable, essais, options, recommandation).
5. **Arrêts obligatoires** — Stop immédiat avant toute action destructrice, risque pour l'environnement réel (données, bannissement, console), dépense, décision produit ou test réel.
6. **Visibilité** — Benjamin ne voit pas le poste : après chaque build, test ou push, une ligne « fait · en cours · suite » ; jamais plus de 10 min de silence ; toute opération de plus de 2 min est annoncée avant d'être lancée.
7. **STOP après chaque PR** — Une PR à la fois. Vérifications locales réussies : fusion, rapport de fin avec la PR suivante proposée, puis arrêt jusqu'au « go » de Benjamin. Aucun chantier de sa propre initiative.
8. **Fin de réponse propre** — Avant toute réponse finale : `git status` propre, aucune branche locale sans équivalent distant, SHA local = SHA distant. Sinon, corriger d'abord.
9. **Vérité des résultats** — Ne jamais annoncer une réussite non vérifiée. Distinguer proposé, compilé, testé en local et testé en réel ; seul ce que Benjamin a testé lui-même est validé en réel.
10. **Sources protégées** — Aucun secret dans le dépôt, les issues, les PR ou les logs. Aucune édition directe d'une source amont : toute adaptation est un patch versionné, exporté aussitôt.

---

## 🧰 Règles communes

### 🔧 Outils : terminal et connecteur GitHub

- **Terminal Windows (MCP)** — PowerShell, `git` et `gh` (si installé et connecté : vérifier avant) servent à exécuter, compiler, tester, pousser, supprimer des branches et fusionner.
- **Connecteur GitHub** — Lire et écrire issues et PR. Il ne peut pas supprimer de branche : utiliser `git push origin --delete <branche>` ou `gh`.
- **Une limite d'outil n'est jamais un blocage** — Ce qu'un outil ne peut pas faire, l'autre le fait. Ne demander à Benjamin que si aucun des deux n'y arrive.

### 🔀 Git et PR

- **État avant intervention** — Consulter les issues ouvertes, l'état Git, les branches et les changements locaux avant toute modification. Ne jamais écraser de changements locaux.
- **Validation locale** — Pendant le travail : build incrémental et tests du périmètre modifié. Avant toute fusion : contrôle complet (tests, analyses, compilation, sécurité) avec les outils natifs du projet.
- **CI** — Ne pas attendre systématiquement la CI si les vérifications locales sont réussies et la PR relue. La consulter quand le changement le justifie ; si elle échoue, diagnostiquer et corriger.
  - **Pas d’attente post-merge** — Lorsque tous les contrôles requis de la CI de la PR sont verts sur le commit proposé et que les autres critères de fusion sont satisfaits, fusionner sans attendre ni consulter la CI post-merge. Nous travaillons une seule PR à la fois : la validation de la PR est la barrière de fusion. La CI post-merge reste consultable à titre de diagnostic si un problème apparaît, mais ne constitue jamais une attente normale ni un motif pour retarder la suite.
- **PR transparentes** — Décrire le problème, les changements, les validations réellement exécutées, leurs résultats et les limites restantes.
- **Après chaque push** — Vérifier que la PR affiche bien le changement, puis mettre à jour immédiatement le corps de la PR et l'issue avec les validations réelles.
- **Une PR = un sujet** — Ne jamais accumuler plusieurs sujets indépendants dans un même diff.

### 🗂️ Issues (suivi strict : une issue pour tout)

- **Une issue pour tout travail** et pour tout ce qui n'est pas terminé en fin de session. Chercher les doublons avant de créer ; en cas de doublon, garder une issue de référence et fermer les autres en les reliant.
- **Le corps est la source de vérité** — Il reflète l'état actuel (résumé, objectif, critères de fin, avancement, décisions). Le mettre à jour plutôt que multiplier les commentaires.
- **Commentaires** — Uniquement pour une décision, une preuve ou une information durable. Jamais « je commence », « en cours » ou « terminé ». Ne jamais supprimer un commentaire encore utile ; ne supprimer qu'après transfert dans le corps.
- **Nettoyage** — Retirer les sections, consignes et statuts obsolètes. Pas de journal de progression redondant.
- **Issue bloquée** — Décrire le blocage, sa cause, son impact et les conditions de résolution.
- **Fermeture** — Fermer dès que les critères de fin, dépendances, preuves et documentation associée sont vérifiés, avec le motif. Fermer aussi les issues abandonnées ou remplacées, avec leur motif.

### 📝 Documentation et présentation

- **Documentation à jour** — Toute règle durable, décision ou évolution du fonctionnement met à jour la documentation concernée dans la même PR.
- **Documents canoniques** — Émojis pertinents, encadrés, tableaux, schémas et exemples visuels sont bienvenus s'ils aident à comprendre. Hiérarchie cohérente, contenu sobre : un élément visuel ne remplace jamais une information précise.
- **Markdown** — Simple et cohérent, titres utiles, critères de fin explicites. Vérifier le rendu avant publication.

### 🔒 Sécurité et qualité

- **Moindre privilège** — Protéger les secrets ; ne jamais exposer de données sensibles ni committer de secrets.
- **Cause racine** — Corriger la cause, pas masquer le défaut par une rustine ou un fallback silencieux.
- **Accord explicite requis** avant toute suppression, désinstallation, désactivation, migration irréversible ou modification sensible. La suppression d'une branche fusionnée n'en demande pas.

### 🌍 Langue et téléchargements

- **Français** pour les réponses, la documentation, les commits, PR et issues. Identifiants du code en anglais.
- **Téléchargements** — Privilégier la version française officielle si elle existe, sinon la version officielle (généralement en anglais). Jamais de traduction non officielle ni de source non fiable.

---

## 🎮 Spécifique Kodi PS4
### 🖥️ Outils hôtes et bibliothèques Orbis

- **Outils hôtes installés, jamais reconstruits par défaut** — Les outils de la toolchain exécutés sur Ubuntu (Clang/LLVM/LLD, CMake, Ninja, Meson, pkg-config, Python, Make, Autotools, NASM, etc.) sont installés depuis les paquets Ubuntu verrouillés ou des distributions binaires officielles épinglées et vérifiées. Ne pas les compiler depuis leurs sources dans le workflow Kodi.
- **Runner CI éphémère** — Sur chaque runner GitHub Actions Ubuntu 26.04 neuf, installer les versions exactes au début du job avec `toolchain/scripts/install-host-tools.sh`. Le cache n'est jamais un substitut à cette installation.
- **Poste local persistant** — Sur le PC de Benjamin, installer une fois les mêmes versions dans l'environnement Ubuntu 26.04 utilisé pour le build. Les paquets système et les outils installés dans un emplacement système versionné persistent entre les sessions ; les scripts de build vérifient ensuite leurs versions sans les reconstruire.
- **Outils hôtes précompilés** — Pour tout exécutable requis pendant la compilation (par exemple `flatc`), rechercher d'abord un paquet ou un binaire officiel précompilé de la version compatible, avec version et empreinte verrouillées. Ne pas compiler automatiquement cet outil depuis les sources. Si aucun binaire hôte compatible n'existe, documenter le cas et son exception dans une issue avant de choisir une solution.
- **Séparation ABI stricte** — Une bibliothèque liée à Kodi/Orbis doit être construite pour Orbis avec OrbisSDK et installée dans le préfixe cible. Une bibliothèque Ubuntu, même de même nom et version, ne peut jamais satisfaire une dépendance cible. Les outils hôtes et les bibliothèques Orbis ont des préfixes, contrôles et artefacts distincts.
- **Outils natifs propres à Kodi** — Les programmes que le graphe Kodi doit explicitement construire pour être exécutés sur l'hôte (par exemple TexturePacker) sont distincts de la toolchain générale. Leur construction native est autorisée uniquement si la recette Kodi l'exige et si aucun binaire officiel compatible n'est prévu ; ils ne reçoivent jamais la toolchain Orbis.

### 🧪 Tests sur PS4 réelle

Proposer activement un test sur une vraie PS4 dès qu'il apporte une validation que l'environnement local ne peut pas fournir (installation, lancement, affichage, manette, audio, vidéo, stabilité).

- Vérifier que le PKG correspond à l'état testé et peut être produit sans risque.
- Le déposer dans `build/output/ps4/` avec un nom explicite (ex. `Kodi-PS4-test.pkg`) ; ce dossier est généré et ignoré par Git.
- Avant le test, lancer soi-même la capture klog vers `build/logs/` (script `logs.sh klog` du SDK, variables `PS4_IP` et `PS4_LOG_DIR`). Si l'IP de la PS4 manque, la demander une seule fois et la conserver dans un fichier local ignoré par Git.
- Communiquer à Benjamin le chemin exact du PKG, les étapes d'installation et d'exécution, et le résultat attendu. Il n'a rien à copier-coller : il écrit « lancé » et ce qu'il voit (écran noir, image, plantage ; une photo suffit).
- Après son retour, lire soi-même le klog complet, conclure et mettre à jour l'issue de test avec le résultat. Ne jamais conclure sans le klog et le retour visuel de Benjamin.
- Ne jamais présenter un test réel comme effectué ou réussi avant sa confirmation. Si aucun PKG exploitable n'existe, expliquer ce qui manque au lieu de fabriquer un paquet de substitution.

### 🧱 PR et dépendances

- Une PR couvre une dépendance, un correctif autonome ou un prérequis commun délimité. Pas de patch monolithique regroupant plusieurs dépendances.
- Les prérequis partagés (toolchain, cross-compilation, script d'application des patches) ont une PR dédiée avant celles des dépendances.
- Fusionner chaque PR dès que critères, tests et revue sont satisfaits ; intégrer ensuite `main` dans les branches dépendantes sans réécrire leur historique.

### 🩹 Sources amont et patches

- Ne jamais éditer ni committer directement le clone Kodi amont ou une dépendance extraite. Toute adaptation est un patch versionné dans ce dépôt, appliqué par un script reproductible au commit amont épinglé.
- Les modifications des worktrees amont sont uniquement générées par ce script ou temporaires ; vérifier leur origine et leur diff avant usage.
- Le clone de référence reste propre. Téléchargements, sources extraites, caches et builds restent dans des répertoires générés ignorés par Git.

### 🔁 Cycle normal de diagnostic et de compilation Kodi

- **Configuration d'abord** — Pour identifier les blocages du portage, lancer la configuration réelle avec `bash toolchain/scripts/configure-kodi.sh configure`. Ne jamais arrêter artificiellement avant CMake parce qu'une dépendance est supposée absente ; laisser CMake effectuer ses recherches et exposer ses erreurs exactes.
- **Ninja ensuite** — Lancer `bash toolchain/scripts/build-kodi.sh` uniquement après une configuration CMake réussie. Le script compile dans le même répertoire `build/kodi/` avec Ninja. Une configuration échouée ne doit jamais être présentée comme un build lancé.
- **Boucle de résolution** — Lire les journaux CMake/Ninja dans `build/kodi/`, corriger la cause racine, puis relancer la configuration et, si elle réussit, la compilation. Ajouter ou construire une dépendance uniquement sur la base d'une erreur CMake/Ninja observée ou d'une exigence explicite vérifiée dans la recette Kodi verrouillée ; pas d'audit spéculatif préalable.
- **Préservation fonctionnelle** — Une PR de dépendance ne modifie pas les options fonctionnelles `ENABLE_*` du profil Orbis. Comparer ces options à `main` avec `toolchain/scripts/test-kodi-feature-profile.sh`. Ne jamais désactiver une capacité pour contourner un blocage CMake ; tout changement fonctionnel doit avoir une issue et une PR dédiées, avec validation explicite.
- **Incrémentalité** — Garder un seul checkout `upstream/kodi/` et un seul répertoire CMake/Ninja `build/kodi/`. Réutiliser le cache lorsque la source, les options et la toolchain restent compatibles ; CMake/Ninja réévaluent les entrées modifiées. Si l'identité de la toolchain hôte change, le script invalide et recrée uniquement le cache généré `build/kodi/`. Ne jamais supprimer les sources, le SDK, les outils natifs, les dépendances installées ou les PKG pour réinitialiser un build.

### 📦 Traçabilité des builds

Pour chaque dépendance corrigée, conserver : un patch dédié, une commande ou un script de build reproductible, un log de build, la preuve de l'artefact installé (nom, taille ou empreinte) et un test de validation.

> [!WARNING]
> Un marqueur `.installed` seul ne prouve jamais la réussite.

Distinguer explicitement : **compilé**, **installé**, **lié dans Kodi**, **testé sur PS4 réelle**.
