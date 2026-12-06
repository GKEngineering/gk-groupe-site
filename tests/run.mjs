// Tests de l'argent et de la sécurité des paiements. Lancer : node tests/run.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHmac } from 'node:crypto';
import { isValidSignature } from '../supabase/functions/square-webhook/signature.js';

// ── Taxes : soumTotaux vit dans espace-client.js (script de page, pas un module), on extrait son code.
const src = readFileSync(new URL('../espace-client.js', import.meta.url), 'utf8');
const grab = (re) => { const m = src.match(re); assert.ok(m, 'code introuvable : ' + re); return m[0]; };
const code = grab(/var TPS = [^;]+;/) + grab(/function round2\(n\)\{[^\n]+\}/) + grab(/function soumTotaux\(lignes, taxes\)\{[\s\S]*?\n  \}/);
const soumTotaux = new Function(code + '; return soumTotaux;')();

assert.deepEqual(soumTotaux([{ quantite: 1, prix: 100 }], true), { sousTotal: 100, tps: 5, tvq: 9.98, total: 114.98 });
assert.deepEqual(soumTotaux([{ quantite: 2, prix: 49.99 }, { quantite: 0.5, prix: 80 }], true),
  { sousTotal: 139.98, tps: 7, tvq: 13.96, total: 160.94 });
assert.deepEqual(soumTotaux([{ quantite: 3, prix: 25 }], false), { sousTotal: 75, tps: 0, tvq: 0, total: 75 });
assert.deepEqual(soumTotaux([], true), { sousTotal: 0, tps: 0, tvq: 0, total: 0 });
assert.equal(soumTotaux([{ quantite: 'abc', prix: 10 }], true).total, 0);   // saisie invalide = 0, pas NaN

// ── Signature Square : seul un avis signé avec la vraie clé est accepté.
const key = 'cle-secrete', url = 'https://exemple.supabase.co/functions/v1/square-webhook';
const body = '{"type":"payment.updated","data":{"object":{"payment":{"status":"COMPLETED","order_id":"A1"}}}}';
const good = createHmac('sha256', key).update(url + body).digest('base64');

assert.equal(await isValidSignature(key, url, body, good), true);
assert.equal(await isValidSignature(key, url, body.replace('A1', 'B2'), good), false);   // corps modifié
assert.equal(await isValidSignature('autre-cle', url, body, good), false);              // mauvaise clé
assert.equal(await isValidSignature(key, url, body, ''), false);                        // pas de signature
assert.equal(await isValidSignature('', url, body, good), false);                       // clé non configurée

console.log('ok : taxes et signature Square');
