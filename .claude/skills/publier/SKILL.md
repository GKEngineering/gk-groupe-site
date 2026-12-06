---
name: publier
description: Publie le site GK Groupe - met à jour les versions de cache ?v=, vérifie dans Chromium, commit et push sur main (GitHub Pages).
disable-model-invocation: true
---

# Publier le site

Un push sur `main` met le site public à jour (GitHub Pages, gkgroupeinc.com). Ne publie que ce qui est vérifié.

1. **Voir ce qui part** : `git status -s` et `git diff origin/main --stat`. Si rien n'a changé, dis-le et arrête.
2. **Versions de cache** : pour chaque fichier modifié parmi `style.css`, `espace-client.css`, `espace-client.js`,
   `consent.js`, `vehicules.js`, `supabase-config.js`, mets la même nouvelle valeur `?v=AAAAMMJJHHMM` (heure actuelle)
   dans **toutes** les pages qui le chargent (`index.html`, `espace-client.html`, `confidentialite.html`).
   Vérifie avec `grep -n "?v=" *.html`.
3. **Vérifier** avec le skill `verify` : chaque page modifiée à 1440 px et 390 px, zéro erreur JS, pas de défilement
   horizontal. Regarde au moins une capture.
4. **SQL** : si `supabase/*.sql` a changé, rappelle à l'utilisateur de l'exécuter dans Supabase > SQL Editor
   (git ne l'applique pas).
5. **Commit** en français, sujet court (`Zone : ce qui change`), puces pour le détail, avec la ligne d'attribution.
6. **Push** : `git push`. Si la vérification a échoué, ne pousse pas : explique ce qui bloque.
7. **Résumé** : le hash, ce qui est en ligne, ce qui n'a pas été testé (espace client connecté, paiement Square).
