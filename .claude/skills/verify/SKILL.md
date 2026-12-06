---
name: verify
description: How to verify changes to this static HTML site (GK Groupe inc) end-to-end in a real browser.
---

# Verifying the GK Groupe site

Static site: `index.html`, `espace-client.html`, `confidentialite.html` + `style.css`, `espace-client.css/js`.
No build step, no dev server. Git repo; a push to `main` publishes on GitHub Pages (gkgroupeinc.com).

## Playwright

Installed globally (`npm i -g playwright`, Chromium downloaded). Node does not see global modules by
default, so run scripts with:

```bash
NODE_PATH="$(npm root -g)" node script.js
```

Put scripts in the session scratchpad, never in the repo.

```js
const { chromium } = require('playwright');
const base = 'file:///c:/Users/karim/Desktop/GK GROUPE inc/GK website/';
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } }); // also test 390x844
page.on('pageerror', e => console.log('pageerror', e.message));
await page.goto(base + 'index.html');
```

## Checks that matter here

- Console/page errors on every page (inline `onclick=` handlers break silently).
- Mobile 390 px: no horizontal scroll (`documentElement.scrollWidth > innerWidth`), burger opens `#mobileNavOverlay.open`.
- Reveal animations: `[data-reveal]` gets `.in` on scroll; wait ~1 s before screenshots or cards look half-faded.
- Partner logos: `.partner-logo img` all have `naturalWidth > 0`.
- Chatbot: click `#chatbot-btn`, wait for `#chatbot-bubble.open`; `#chat-choices` is re-rendered each step, re-query.
- Pack modal: click a `.pack-btn`, check `#modal-soumission.open` and the prefilled `select[name=service]`.
- Cache: every `<link>/<script>` to a changed asset must have a new `?v=` (the Stop hook checks this too).

## Limits

- The client/admin portal behind login needs a real Supabase account; it can't be tested from `file://`.
- Supabase SQL (`supabase/*.sql`) is not live until run in the Supabase SQL Editor.
- Font files load from Google Fonts: offline runs fall back to system fonts.
