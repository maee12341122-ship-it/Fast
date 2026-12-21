import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const ADMOB_KEYS_URL = 'https://www.gstatic.com/admob/reward/verifier-keys.json';
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function base64UrlToBytes(value: string): Uint8Array {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

function base64ToBytes(value: string): Uint8Array {
  const binary = atob(value);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

// WebCrypto uses the fixed-width IEEE-P1363 representation. AdMob signs with
// ASN.1 DER, so convert the DER sequence (r,s) without changing signed bytes.
function derEcdsaToP1363(signature: Uint8Array): Uint8Array {
  let offset = 0;
  if (signature[offset++] !== 0x30) throw new Error('Invalid DER signature');
  let sequenceLength = signature[offset++];
  if (sequenceLength & 0x80) {
    const count = sequenceLength & 0x7f;
    if (count < 1 || count > 2) throw new Error('Invalid DER length');
    sequenceLength = 0;
    for (let i = 0; i < count; i++) sequenceLength = (sequenceLength << 8) | signature[offset++];
  }
  if (offset + sequenceLength !== signature.length) throw new Error('Invalid DER sequence');

  const readInteger = (): Uint8Array => {
    if (signature[offset++] !== 0x02) throw new Error('Invalid DER integer');
    const length = signature[offset++];
    const end = offset + length;
    if (end > signature.length) throw new Error('Invalid DER integer length');
    let integer = signature.slice(offset, end);
    offset = end;
    while (integer.length > 32 && integer[0] === 0) integer = integer.slice(1);
    if (integer.length > 32) throw new Error('Invalid ECDSA integer width');
    const padded = new Uint8Array(32);
    padded.set(integer, 32 - integer.length);
    return padded;
  };

  const r = readInteger();
  const s = readInteger();
  if (offset !== signature.length) throw new Error('Invalid DER trailing bytes');
  const result = new Uint8Array(64);
  result.set(r, 0);
  result.set(s, 32);
  return result;
}

async function verifyAdMobSignature(rawQuery: string): Promise<boolean> {
  const match = rawQuery.match(/&signature=([^&]*)&key_id=(\d+)$/);
  if (!match) return false;
  const signedData = rawQuery.slice(0, match.index);
  const signatureBytes = derEcdsaToP1363(base64UrlToBytes(match[1]));
  const keyId = Number(match[2]);
  if (!Number.isSafeInteger(keyId)) return false;

  const response = await fetch(ADMOB_KEYS_URL, { headers: { 'cache-control': 'no-cache' } });
  if (!response.ok) throw new Error(`AdMob keys returned ${response.status}`);
  const payload = await response.json();
  const key = (payload.keys ?? []).find((candidate: { keyId: number }) => candidate.keyId === keyId);
  if (!key?.base64) return false;

  const publicKey = await crypto.subtle.importKey(
    'spki',
    base64ToBytes(key.base64),
    { name: 'ECDSA', namedCurve: 'P-256' },
    false,
    ['verify'],
  );
  return await crypto.subtle.verify(
    { name: 'ECDSA', hash: 'SHA-256' },
    publicKey,
    signatureBytes,
    new TextEncoder().encode(signedData),
  );
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });
}

Deno.serve(async (request: Request) => {
  if (request.method !== 'GET') return jsonResponse(405, { ok: false });

  try {
    // Google specifies that signature and key_id are the final two query
    // parameters. Preserve the original raw query ordering for verification.
    const rawQuery = request.url.split('?')[1] ?? '';
    const isValid = await verifyAdMobSignature(rawQuery);
    if (!isValid) return jsonResponse(400, { ok: false, error: 'invalid_signature' });

    const params = new URL(request.url).searchParams;
    const playerId = params.get('user_id') ?? '';
    const sessionId = params.get('custom_data') ?? '';
    const transactionId = params.get('transaction_id') ?? '';
    const rewardAmount = Number(params.get('reward_amount'));
    const rewardedAtMs = Number(params.get('timestamp'));
    const adUnit = params.get('ad_unit') ?? '';
    const expectedAdUnit = Deno.env.get('ADMOB_REWARDED_UNIT_ID') ?? '';

    // Guests and offline accounts have local-only hint state. A signed ad view
    // without a server session is acknowledged but never attached to an account.
    if (!playerId || !sessionId) return jsonResponse(200, { ok: true, ignored: true });
    if (!UUID_PATTERN.test(playerId) || !UUID_PATTERN.test(sessionId) ||
        !transactionId || transactionId.length > 160 || !Number.isFinite(rewardAmount) ||
        rewardAmount < 1 || !Number.isFinite(rewardedAtMs) ||
        Math.abs(Date.now() - rewardedAtMs) > 24 * 60 * 60 * 1000 ||
        !expectedAdUnit || adUnit !== expectedAdUnit) {
      return jsonResponse(400, { ok: false, error: 'invalid_reward_payload' });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!supabaseUrl || !serviceRoleKey) throw new Error('Missing server environment');

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await supabase.rpc('record_admob_reward_receipt_ssv', {
      p_session_id: sessionId,
      p_player_id: playerId,
      p_transaction_id: transactionId,
      p_ad_unit: adUnit,
      p_reward_item: params.get('reward_item') ?? '',
      p_reward_amount: Math.floor(rewardAmount),
      p_rewarded_at: new Date(rewardedAtMs).toISOString(),
    });
    if (error) throw error;
    if (data?.ok !== true) return jsonResponse(400, { ok: false, error: 'invalid_or_expired_session' });

    return jsonResponse(200, { ok: true });
  } catch (error) {
    console.error('AdMob SSV handler failed:', error);
    // A non-200 response allows AdMob to retry a transient delivery failure.
    return jsonResponse(500, { ok: false, error: 'temporary_failure' });
  }
});
