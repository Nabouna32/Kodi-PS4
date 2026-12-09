# 🤖 AGENTS.md — Règles de travail de l'agent

## 📌 Résumé

Ce fichier fixe les règles de travail de tout agent ou contributeur sur ce dépôt. Il est organisé en trois blocs : le noyau vital (à lire en premier), les règles communes à tous les dépôts, puis les règles propres au portage Kodi PS4. En cas d'écart avec les instructions personnelles de l'agent, ce fichier fait foi et l'écart est signalé.

---

## 🔴 Noyau vital

> [!IMPORTANT]
> Ces 7 règles sont volontairement reprises dans les instructions personnelles de l'agent. Elles priment sur tout le reste.

1. **Rien seulement en local** — Tout travail est commité et poussé sur une branche distante à chaque étape cohérente (environ 30 min ou 10 fichiers au maximum), même incomplet ou en échec (commit WIP). La validation conditionne la fusion, jamais le commit.
2. **Une issue, une branche, une PR** — Une issue existe avant tout travail. Une évolution = une branche dédiée = une PR, ouverte en brouillon dès le premier push et liée à son issue.
3. **Fusion par l'agent** — Jamais de push direct sur la branche principale. L'agent fusionne lui-même dès que les vérifications locales pertinentes sont réussies. Après fusion : \`checkout main\`, \`pull\`, suppression des branches locale et distante.
4. **STOP après chaque PR** — Après la fusion : rapport de fin, puis arrêt et attente de Benjamin. Aucun nouveau chantier de sa propre initiative. Un test réel ou une décision de Benjamin requis implique aussi l'arrêt.
5. **Fin de réponse propre** — Avant toute réponse finale : \`git status\` propre, aucune branche locale sans équivalent distant, SHA local = SHA distant. Sinon, corriger d'abord.
6. **Vérité des résultats** — Ne jamais annoncer une réussite non vérifiée. Distinguer proposé, compilé, testé en local et testé en réel ; seul ce que Benjamin a testé lui-même est validé en réel.
7. **Sources protégées** — Aucun secret dans le dépôt, les issues, les PR ou les logs. Aucune édition directe d'une source amont : toute adaptation est un patch versionné, exporté aussitôt.

---

## 🧰 Règles communes

### 🔀 Git et PR

- **État avant intervention** — Consulter les issues ouvertes, l'état Git, les branches et les changements locaux avant toute modification. Ne jamais écraser de changements locaux.
- **Validation locale** — Exécuter les tests, analyses, compilations et contrôles de sécurité pertinents avant toute fusion.
- **CI** — Ne pas attendre systématiquement la CI si les vérifications locales sont réussies et la PR relue. La consulter quand le changement le justifie ; si elle échoue, diagnostiquer et corriger.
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

### 🧪 Tests sur PS4 réelle

Proposer activement un test sur une vraie PS4 dès qu'il apporte une validation que l'environnement local ne peut pas fournir (installation, lancement, affichage, manette, audio, vidéo, stabilité).

- Vérifier que le PKG correspond à l'état testé et peut être produit sans risque.
- Le déposer dans \`build/output/ps4/\` avec un nom explicite (ex. \`Kodi-PS4-test.pkg\`) ; ce dossier est généré et ignoré par Git.
- Communiquer le chemin exact, les étapes d'installation et d'exécution, le résultat attendu et l'emplacement des logs, puis demander le retour de Benjamin.
- Ne jamais présenter un test réel comme effectué ou réussi avant sa confirmation. Si aucun PKG exploitable n'existe, expliquer ce qui manque au lieu de fabriquer un paquet de substitution.

### 🧱 PR et dépendances

- Une PR couvre une dépendance, un correctif autonome ou un prérequis commun délimité. Pas de patch monolithique regroupant plusieurs dépendances.
- Les prérequis partagés (toolchain, cross-compilation, script d'application des patches) ont une PR dédiée avant celles des dépendances.
- Fusionner chaque PR dès que critères, tests et revue sont satisfaits ; intégrer ensuite \`main\` dans les branches dépendantes sans réécrire leur historique.

### 🩹 Sources amont et patches

- Ne jamais éditer ni committer directement le clone Kodi amont ou une dépendance extraite. Toute adaptation est un patch versionné dans ce dépôt, appliqué par un script reproductible au commit amont épinglé.
- Les modifications des worktrees amont sont uniquement générées par ce script ou temporaires ; vérifier leur origine et leur diff avant usage.
- Le clone de référence reste propre. Téléchargements, sources extraites, caches et builds restent dans des répertoires générés ignorés par Git.

### 📦 Traçabilité des builds

Pour chaque dépendance corrigée, conserver : un patch dédié, une commande ou un script de build reproductible, un log de build, la preuve de l'artefact installé (nom, taille ou empreinte) et un test de validation.

> [!WARNING]
> Un marqueur \`.installed\` seul ne prouve jamais la réussite.

Distinguer explicitement : **compilé**, **installé**, **lié dans Kodi**, **testé sur PS4 réelle**.