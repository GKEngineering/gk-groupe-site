# GK Groupe inc — site web

Site statique (HTML/CSS/JS, sans build) publié par GitHub Pages sur gkgroupeinc.com. **Un push sur `main` met le
site public à jour.** Textes et commits en français.

## Fichiers
- `index.html` + `style.css` : accueil (services, forfaits, FAQ, carrières, chatbot, formulaires Web3Forms).
- `espace-client.html/.css/.js` : espace client et admin (Supabase auth, réservations, soumissions, factures, Square).
- `confidentialite.html`, `consent.js` : Loi 25, consentement Google Analytics.
- `supabase/*.sql` : schéma, RLS, correctifs (`securite.sql`). `supabase/functions/` : edge functions Square.

## Règles
- **Cache** : quand `style.css`, `espace-client.css/js`, `consent.js`, `vehicules.js`, `supabase-config.js`, `motion.min.js` ou `animations.js` change,
  mettre à jour `?v=` dans chaque page qui le charge. Un hook Stop bloque si c'est oublié.
- **SQL** : modifier `supabase/*.sql` ne change pas la base. Il faut l'exécuter dans Supabase > SQL Editor
  (rappel automatique par hook). Le MCP Supabase est en lecture seule.
- **Sécurité** : la clé Supabase du navigateur est publique ; toute la protection est dans les RLS et les fonctions
  `security definer`. Utiliser l'agent `security-reviewer` avant de publier un changement Supabase/Square.
- **Tests** : `node tests/run.mjs` (taxes TPS/TVQ et signature du webhook Square) avant de publier un changement d'argent ou de paiement.
- **Vérifier** avec le skill `verify` (Playwright global) ; **publier** avec `/publier`.
- `.mcp.json` contient une clé API : il est dans `.gitignore`, ne jamais le commiter.
