# Pokam — P0 Release & Operations Checklist

**Target:** Closed Beta → Local Launch (Kakkanad / Infopark, Kochi)  
**Baseline:** `0.3.0+3` + Phases 1–4 migrations (`000100`–`000500`)

---

## 1. Database Migrations & Scheduled Jobs
- [ ] Apply in exact order on **staging**, then **production** (after backup):
  1. `20261219000100_eligibility_and_lifecycle.sql`
  2. `20261219000200_plan_lifecycle_edit_remove.sql`
  3. `20261219000300_notifications_and_outbox.sql`
  4. `20261219000400_trust_moderation_safety.sql`
  5. `20261219000500_ops_and_cron_schedule.sql`
- [ ] Run SQL regression suites on isolated **staging**:
  ```sh
  psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/eligibility_and_lifecycle.sql
  psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/notifications_and_outbox.sql
  psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/trust_moderation_safety.sql
  ```
- [ ] Approve retention policy, then enable `pg_cron` in SQL Editor:
  ```sql
  select cron.schedule(
    'pokam-maintenance',
    '*/10 * * * *',
    'select pokam_private.run_scheduled_maintenance()'
  );
  ```

## 2. Authentication, SMTP & Deep Links
- [ ] Configure **custom SMTP** provider in Supabase Auth.
- [ ] Confirm redirect URL `com.pokam.pokam://auth` is allowlisted in Supabase Auth.
- [ ] Test on **Android and iOS**:
  - New email signup + confirmation link
  - Password reset link (valid, expired, invalid token)
  - Existing session restore & sign-out
- [ ] Decide existing-account transition **before** turning off email auto-confirmation.
- [ ] Review signup/login/reset rate limits and anti-bot / CAPTCHA settings.

## 3. Native Push Notifications (FCM / APNs)
- [ ] Create Firebase project; add `google-services.json` (Android) and `GoogleService-Info.plist` (iOS).
- [ ] Add `firebase_messaging` and wire `register_device_token` / `revoke_device_token`.
- [ ] Set Edge Function secrets (never commit to Git):
  - `NOTIFY_DISPATCH_SECRET`
  - `FCM_SERVICE_ACCOUNT_JSON`
  - Apple APNs key (for iOS)
- [ ] Deploy `supabase functions deploy notify` and schedule dispatcher.
- [ ] Verify two-device delivery, quiet hours, and lock-screen privacy (no exact venue, chat text, or phone numbers).

## 4. Privacy, Observability & Safety
- [ ] Pass support/grievance contact at build time: `--dart-define=POKAM_SUPPORT_EMAIL=support@yourdomain.com`
- [ ] Integrate Crashlytics or Sentry (configure scrubbing so **auth tokens, phone numbers, chat text, and exact coordinates** are never logged).
- [ ] Confirm **backup/restore drill** on staging database.
- [ ] Verify avatar EXIF metadata stripping, 4 MiB limit, and deletion cleanup.
- [ ] Confirm moderation ownership and realistic response-time target (do not claim 24/7 unless staffed).

## 5. Android / iOS Release Builds & Store Compliance
- [ ] Install **JDK 21**, run `flutter config --jdk-dir <path-to-jdk-21>`, and remove the `lintVital*` workaround in `android/build.gradle.kts`.
- [ ] Configure Android release signing (`key.properties` kept out of Git) and Play App Signing.
- [ ] Configure iOS distribution certificate & provisioning profile.
- [ ] Complete Google Play **User-Generated Content (UGC)** & Apple App Review Guideline 1.2 disclosures (reporting, blocking, moderation, community rules, account deletion).
- [ ] Run final checks:
  ```sh
  flutter analyze
  flutter test
  flutter build appbundle --release
  ```

## 6. Rollback Plan
1. **Client issue:** Roll back the store release / staged rollout percentage; keep additive database migrations intact.
2. **Backend RPC issue:** Re-point `public.pokam` wrapper or revert Edge Function deployment (`account`, `notify`) to the prior version.
3. **Database issue:** Restore from pre-migration backup only after staging rehearsal and reconciliation of new plans/reports/memberships.
