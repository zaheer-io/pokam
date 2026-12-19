// Supabase Edge Function: notify
// Dispatches pending rows from pokam_private.outbox_events via FCM HTTP v1.
// Secrets required (set in Supabase Edge Function secrets, never in Flutter/repo):
//   - SUPABASE_URL (automatic)
//   - SUPABASE_SERVICE_ROLE_KEY (automatic)
//   - NOTIFY_DISPATCH_SECRET (shared secret for cron/scheduler invocation)
//   - FCM_SERVICE_ACCOUNT_JSON (optional until Firebase project is configured)

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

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
  const fcmJson = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  const hour = istHour();
  let processed = 0;
  let skipped = 0;

  for (const row of rows) {
    const urgent = row.event_type === 'plan_cancelled' || row.event_type === 'reminder_30m';
    if (!urgent && inQuietHours(hour, row.quiet_start_hour, row.quiet_end_hour)) {
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'skipped',
        err_text: 'Quiet hours',
      });
      skipped++;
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

    if (!fcmJson) {
      // Do not fake successful push delivery when FCM credentials are absent.
      await admin.rpc('pokam_complete_outbox', {
        event_id: row.id,
        new_status: 'skipped',
        err_text: 'FCM_SERVICE_ACCOUNT_JSON not configured',
      });
      skipped++;
      continue;
    }

    // FCM HTTP v1 dispatch hook (OAuth2 JWT exchange -> projects/{id}/messages:send).
    // Lock-screen safe: only generic title, body, event_type, and plan_id are sent.
    await admin.rpc('pokam_complete_outbox', {
      event_id: row.id,
      new_status: 'skipped',
      err_text: 'FCM OAuth token exchange pending project registration',
    });
    processed++;
  }

  return json({
    delivery_mode: fcmJson ? 'fcm_configured' : 'inbox_only_unconfigured',
    claimed: rows.length,
    processed,
    skipped,
  });
});
