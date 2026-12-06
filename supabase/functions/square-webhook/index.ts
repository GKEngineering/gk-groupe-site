// ════════════════════════════════════════════════════════════════
//  GK Groupe inc — Fonction « square-webhook »
//  Reçoit les notifications de Square et met à jour les réservations :
//    payment.created / payment.updated → paiement COMPLETED : paiement_statut = 'payee'
//
//  À déployer SANS vérification JWT (Square n'envoie pas de jeton Supabase) :
//  l'authenticité est vérifiée avec la signature HMAC de Square.
//  Secrets : SQUARE_WEBHOOK_SIGNATURE_KEY, SQUARE_WEBHOOK_URL (l'URL exacte de cette fonction)
// ════════════════════════════════════════════════════════════════
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.118.0';
import { isValidSignature } from './signature.js';

const SIGNATURE_KEY = Deno.env.get('SQUARE_WEBHOOK_SIGNATURE_KEY') ?? '';
const WEBHOOK_URL = Deno.env.get('SQUARE_WEBHOOK_URL') ?? '';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('ok');
  const raw = await req.text();
  const signature = req.headers.get('x-square-hmacsha256-signature') ?? '';
  if (!(await isValidSignature(SIGNATURE_KEY, WEBHOOK_URL, raw, signature))) {
    return new Response('Signature invalide', { status: 401 });
  }

  const event = JSON.parse(raw);
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });

  if (event.type === 'payment.updated' || event.type === 'payment.created') {
    const p = event.data?.object?.payment;
    if (p?.status === 'COMPLETED' && p.order_id) {
      const { error } = await db.from('reservations').update({ paiement_statut: 'payee' }).eq('square_order_id', p.order_id);
      // Échec d'écriture : on répond 500 pour que Square renvoie l'avis plus tard, sinon le paiement serait perdu.
      if (error) return new Response('Erreur base de données : ' + error.message, { status: 500 });
    }
  }

  // Événement authentique traité (ou sans intérêt) : 200, sinon Square le renvoie en boucle.
  return new Response('ok');
});
