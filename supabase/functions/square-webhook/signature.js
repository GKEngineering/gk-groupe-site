// Square signe « URL de notification + corps brut » en HMAC-SHA256, encodé en base64.
// Module à part pour pouvoir le tester avec Node (tests/run.mjs).
export async function isValidSignature(key, url, rawBody, signature) {
  if (!key || !url || !signature) return false;
  const k = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const mac = await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(url + rawBody));
  const expected = btoa(String.fromCharCode(...new Uint8Array(mac)));
  if (expected.length !== signature.length) return false;
  let diff = 0;   // comparaison à temps constant
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
  return diff === 0;
}
