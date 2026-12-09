# AGENTS.md

## Portée

Ces règles sont les règles de travail communes à tous les dépôts. Elles s'appliquent à toute intervention humaine ou automatisée, sauf contrainte de sécurité ou instruction explicite plus restrictive du propriétaire du dépôt.

## Règles universelles de travail

1. **Langue et conventions** — Répondre, documenter et rédiger les commits, PR et issues en français. Conserver les identifiants du code en anglais.
2. **État avant intervention** — Consulter les issues ouvertes, l'état Git, les branches et les changements locaux avant toute modification.
3. **Protection du travail existant** — Ne jamais écraser de changements locaux, supprimer des données utilisateur ou committer des secrets.
4. **Workflow Git** — Une évolution = une branche dédiée et une PR vers la branche principale. Ne jamais pousser directement sur la branche principale.
5. **Validation locale** — Exécuter localement les tests, analyses, compilations/builds et contrôles de sécurité pertinents avant toute fusion.
6. **CI** — Ne pas attendre systématiquement la CI GitHub si les vérifications locales pertinentes sont réussies et que la PR a été relue. Consulter la CI lorsque le changement le justifie ; si une CI consultée échoue, diagnostiquer et corriger.
7. **Issues, source de vérité** — Le corps de chaque issue est la source de vérité et doit refléter l'état actuel. Le mettre à jour plutôt que multiplier les commentaires de suivi.
8. **Commentaires utiles** — Ajouter un commentaire uniquement s'il apporte une décision, une information durable ou un échange qui ne se prête pas au corps de l'issue.
9. **Nettoyage des issues** — Retirer les sections, consignes et statuts devenus obsolètes. Ne pas conserver un journal de progression redondant.
10. **Fermeture des issues** — Fermer les issues terminées ou devenues sans objet, avec le motif approprié, après vérification des critères de fin.
11. **Documentation** — Maintenir la documentation à jour lorsqu'une règle durable, une décision ou le fonctionnement du projet change.
12. **Qualité rédactionnelle** — Utiliser un Markdown simple et cohérent, des titres utiles, des listes lisibles et des critères de fin explicites. Vérifier le rendu avant publication.
13. **Clôture au bon moment** — Fermer une issue dès que tous ses critères de fin sont vérifiés et que les livrables associés sont à jour.
14. **Issues obsolètes** — Fermer les issues abandonnées, remplacées ou devenues sans objet en indiquant clairement le motif ; ne pas les laisser ouvertes sans raison.
15. **Doublons** — Repérer les doublons, conserver une issue de référence et fermer les autres comme doublons en les reliant à l'issue conservée.
16. **Préservation de l'historique utile** — Ne jamais supprimer un commentaire qui contient une décision, une preuve ou une information encore utile.
17. **Suppression des commentaires obsolètes** — Supprimer un commentaire uniquement lorsque son contenu a été transféré dans le corps de l'issue ou qu'il n'a plus aucune utilité. Vérifier le transfert avant suppression.
18. **Pas de commentaires de bruit** — Ne pas publier de commentaires « je commence », « en cours » ou « terminé » lorsque le corps de l'issue suffit à suivre le travail.
19. **Issues bloquées** — Décrire le blocage, sa cause, son impact et les conditions nécessaires à sa résolution.
20. **Contrôle avant fermeture** — Vérifier les critères de fin, les dépendances, les preuves et la documentation associée avant de fermer une issue.
21. **PR transparentes** — Décrire dans chaque PR le problème, les changements, les validations réellement exécutées, leurs résultats et les limites restantes.
22. **Sécurité** — Appliquer le principe du moindre privilège, protéger les secrets et ne jamais exposer de données sensibles dans le code, les issues, les PR ou les logs.
23. **Cause racine** — Rechercher et corriger la cause racine plutôt que masquer un défaut par une rustine fragile ou un fallback silencieux.
24. **Autonomie contrôlée** — Exécuter les inspections, tests et corrections non destructives sans attendre inutilement la CI lorsque les contrôles locaux pertinents sont concluants. Obtenir un accord explicite avant toute suppression, désinstallation, désactivation, migration irréversible ou modification sensible. Ne jamais annoncer une réussite sans l'avoir vérifiée.
25. **Langue des téléchargements** — Pour tout fichier téléchargé (logiciel, installateur, documentation, ressource ou autre), privilégier en priorité une version française officielle lorsqu'elle existe. Si aucune version française officielle n'est disponible, utiliser la version officielle dans une autre langue, généralement l'anglais ; ne jamais privilégier une traduction non officielle ou une source non fiable.

26. **Présentation des documents canoniques** — Les documents de référence du projet peuvent utiliser des émojis pertinents, des encadrés, tableaux, schémas, exemples visuels et une mise en page Markdown soignée pour améliorer leur lisibilité et leur compréhension. Garder une hiérarchie cohérente, un contenu accessible et sobre ; chaque élément visuel doit aider à comprendre, jamais remplacer une information précise ni surcharger la page.

27. **Tests sur PS4 réelle** — Ne pas hésiter à proposer activement un test sur une vraie PS4 lorsqu'il apporte une validation utile que l'environnement local ne peut pas fournir (installation, lancement, affichage, manette, audio, vidéo, stabilité ou comportement matériel). Ne pas attendre que le propriétaire le réclame. Avant le test, vérifier que le PKG correspond à l'état testé et peut être produit sans risque ; le déposer dans `build/output/ps4/` avec un nom explicite et identifiable (par exemple `Kodi-PS4-test.pkg`), emplacement généré à garder ignoré par Git. Communiquer le chemin exact, les étapes d'installation et d'exécution, le résultat attendu ainsi que l'emplacement des logs utiles, puis demander le retour du propriétaire. Ne jamais présenter le test réel comme effectué ou réussi avant sa confirmation. Distinguer systématiquement compilation/édition de liens, création/validation du PKG, installation/lancement sur console et validation de chaque fonctionnalité. Si aucun PKG exploitable n'existe encore, expliquer ce qui manque au lieu de fabriquer un paquet de substitution.
