// Supabase Edge Function: notify
// Dispatches pending rows from pokam_private.outbox_events via Firebase Cloud Messaging HTTP v1.
// Secrets required (Supabase Edge Function secrets — NEVER commit to Git or Flutter):
//   - SUPABASE_URL (automatic)
//   - SUPABASE_SERVICE_ROLE_KEY (automatic)
//   - NOTIFY_DISPATCH_SECRET (shared secret for scheduled/authorized invocation)
//   - FCM_SERVICE_ACCOUNT_JSON (Firebase Admin SDK service account JSON)

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

interface OutboxRow {
  id: string;
  user_id: string;
  event_type: string;
  plan_id: string | null;
  title: string;
  body: string;
  tokens: Array<{ token: string; platform: string }>;
  quiet_start_hour: number;
  quiet_end_hour: number;
}

// Short-lived in-memory OAuth2 access token cache per isolate.
let cachedAccessToken: string | null = null;
let cachedTokenExpiryMs = 0;

function istHour(): number {
  const now = new Date();
  const ist = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
  return ist.getUTCHours();
}

function inQuietHours(hour: number, start: number, end: number): boolean {
  if (start === end) return false;
  return start < end ? hour >= start && hour < end : hour >= start || hour < end;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

function base64UrlEncode(data: Uint8Array | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToPkcs8Bytes(pem: string): Uint8Array {
  const normalized = pem
    .replace(/\\n/g, '\n')
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(normalized);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

async function getAccessToken(sa: ServiceAccount): Promise<string> {
  const nowMs = Date.now();
  if (cachedAccessToken && nowMs < cachedTokenExpiryMs - 60_000) {
    return cachedAccessToken;
  }

  const nowSec = Math.floor(nowMs / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const payload = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: sa.token_uri ?? 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const signingInput = `${header}.${payload}`;
  const keyBytes = pemToPkcs8Bytes(sa.private_key);
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    keyBytes,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );
  const assertion = `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenResp = await fetch(sa.token_uri ?? 'https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  if (!tokenResp.ok) {
    throw new Error(`OAuth token exchange failed (${tokenResp.status})`);
  }
  const tokenData = (await tokenResp.json()) as { access_token: string; expires_in?: number };
  cachedAccessToken = tokenData.access_token;
  cachedTokenExpiryMs = nowMs + (tokenData.expires_in ?? 3600) * 1000;
  return cachedAccessToken;
}

function isUnregisteredError(status: number, bodyText: string): boolean {
  if (status === 404) return true;
  const upper = bodyText.toUpperCase();
  return (
    upper.includes('UNREGISTERED') ||
    upper.includes('SENDER_ID_MISMATCH') ||
    (status === 400 && upper.includes('REGISTRATION'))
  );
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  const dispatchSecret = Deno.env.get('NOTIFY_DISPATCH_SECRET');
  if (!dispatchSecret || req.headers.get('x-dispatch-secret') !== dispatchSecret) {
    return json({ error: 'Unauthorized' }, 401);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceKey) {
    return json({ error: 'Missing Supabase service configuration' }, 500);
  }

  const fcmRaw = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (!fcmRaw) {
    return json({
      delivery_mode: 'unconfigured',
      error: 'FCM_SERVICE_ACCOUNT_JSON secret is not set; pending outbox rows retained.',
    }, 503);
  }

  let serviceAccount: ServiceAccount;
  try {
    serviceAccount = JSON.parse(fcmRaw) as ServiceAccount;
    if (!serviceAccount.project_id || !serviceAccount.client_email || !serviceAccount.private_key) {
      throw new Error('Incomplete service account JSON');
    }
  } catch {
    return json({ error: 'Invalid FCM_SERVICE_ACCOUNT_JSON format' }, 500);
  }

  let accessToken: string;
  try {
    accessToken = await getAccessToken(serviceAccount);
  } catch (err) {
    return json({
      error: err instanceof Error ? err.message : 'OAuth exchange failed',
    }, 502);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  const { data: claimed, error: claimErr } = await admin.rpc('pokam_claim_outbox', {
    batch_size: 50,
  });
  if (claimErr) {
    return json({ error: 'Failed to claim outbox' }, 500);
  }

  const rows = (claimed ?? []) as OutboxRow[];
  const hour = istHour();
  const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`;

  let sent = 0;
  let deferred = 0;
  let skipped = 0;
  let retried = 0;
  let revokedTokens = 0;

  for (const row of rows) {
    const urgent = row.event_type === 'plan_cancelled' || row.event_type === 'reminder_30m';
    // Quiet hours: defer non-urgent alerts back to pending instead of discarding them.
    if (!urgent && inQuietHours(hour, row.quiet_start_hour, row.quiet_end_hour)) {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'pending',
        err_text: 'Deferred: quiet hours',
      });
      deferred++;
      continue;
    }

    if (!row.tokens || row.tokens.length === 0) {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'skipped',
        err_text: 'No active device tokens',
      });
      skipped++;
      continue;
    }

    let deliveredCount = 0;
    let transientFailure = false;
    let lastError: string | null = null;

    for (const device of row.tokens) {
      try {
        // Lock-screen safe payload: generic title/body + safe routing IDs only.
        const resp = await fetch(fcmEndpoint, {
          method: 'POST',
          headers: {
            authorization: `Bearer ${accessToken}`,
            'content-type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token: device.token,
              notification: {
                title: row.title,
                body: row.body,
              },
              data: {
                event_type: row.event_type,
                plan_id: row.plan_id ?? '',
              },
              android: {
                priority: urgent ? 'high' : 'normal',
                notification: {
                  channel_id: 'pokam_updates',
                },
              },
            },
          }),
        });

        if (resp.ok) {
          deliveredCount++;
          continue;
        }

        const errBody = await resp.text();
        if (isUnregisteredError(resp.status, errBody)) {
          await admin.rpc('pokam_revoke_invalid_token', { bad_token: device.token });
          revokedTokens++;
          lastError = `Token revoked (${resp.status})`;
        } else if (resp.status === 429 || resp.status >= 500) {
          transientFailure = true;
          lastError = `Transient FCM error (${resp.status})`;
        } else {
          lastError = `FCM error (${resp.status})`;
        }
      } catch {
        transientFailure = true;
        lastError = 'Network error calling FCM';
      }
    }

    if (deliveredCount > 0) {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'sent',
        err_text: null,
      });
      sent++;
    } else if (transientFailure) {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'pending',
        err_text: lastError,
      });
      retried++;
    } else {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'skipped',
        err_text: lastError ?? 'No valid recipients',
      });
      skipped++;
    }
  }

  return json({
    delivery_mode: 'fcm_http_v1',
    claimed: rows.length,
    sent,
    deferred,
    retried,
    skipped,
    revoked_tokens: revokedTokens,
  });
});
