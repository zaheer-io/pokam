# Pokam — Implementation Log & Owner Action Tracker

This file tracks **what has been implemented** in each phase and **what is needed from your side** (database migrations, secrets, external accounts, policy decisions, and manual testing).

**Repository:** `https://github.com/zaheer-io/pokam` (`main`)  
**Source brief:** [pokam-imp.md](pokam-imp.md)  
**Roadmap:** [requirements/implementation-phases.md](requirements/implementation-phases.md)

---

## Phase 0 — Baseline (`0.3.0+3`)

### What was done
- Verified existing Flutter + Supabase/PostGIS baseline (`flutter analyze` clean, 6/6 tests passing).
- Exact 18th-birthday boundary check in `Asia/Kolkata` (`lib/features/account.dart`, `supabase/migrations/20261219000100_eligibility_and_lifecycle.sql`).
- Member `withdraw`, host `cancel`, advisory-lock guard (`pg_advisory_xact_lock(842316)`), and 7-day cancellation notices in `home`.
- Bilingual report categories on plan/host reports.
- Fixed Android release APK build on JDK 17 (`lintVital*` workaround in `android/build.gradle.kts`).
- Initialized Git repo and pushed baseline commit `e071821`.

### Needed from your side
- [x] Apply `supabase/migrations/20261219000100_eligibility_and_lifecycle.sql` to Supabase.
- [ ] Note: Users turning 18 this calendar year need `0.3.0+` after that migration is applied.
- [ ] Optional before Play Store release: install **JDK 21**, run `flutter config --jdk-dir <path-to-jdk-21>`, and remove the `lintVital*` workaround in `android/build.gradle.kts`.

---

## Phase 1 — P0: Complete Plan Lifecycle (`b8819cc`)

### What was done
- **Migration:** `supabase/migrations/20261219000200_plan_lifecycle_edit_remove.sql`
  - Added `duration_minutes` (15–720), `min_participants` (2–8, `<= max_spots`), `material_change_at`, `updated_at` to `pokam_private.plans`.
  - Added `'removed'` status, `removed_reason`, and `reconfirmed_at` to `pokam_private.members`.
  - Added `edit_plan` (material change detection clears `reconfirmed_at` and flags `material_change_at`), `remove_member` (frees seat, revokes venue/chat), `reconfirm`, and `overlap_warning` on `create`/`edit_plan`/`join`.
  - Added `lifecycle_v2: true` and order-preserving `home` enrichment (`with ordinality`).
- **Flutter & Demo:** Updated `lib/data/repository.dart`, `lib/features/plans.dart` (`CreatePlan` edit mode + duration + min participants, `PlanDetail` edit/remove/reconfirm/rules), and `lib/main.dart`.
- **Tests:** Extended `test/widget_test.dart` (9/9 passing) and `supabase/tests/eligibility_and_lifecycle.sql`.

### Needed from your side
- [x] Apply `supabase/migrations/20261219000200_plan_lifecycle_edit_remove.sql` to Supabase.
- [ ] Run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/eligibility_and_lifecycle.sql`.
- [ ] Manually test host editing a plan, guest reconfirming, and host removing a member on two devices.

---

## Phase 2 — P0: Durable Notifications Inbox, Outbox & Push Dispatch Scaffold + Error UX Fix

### What was done
- **Migration:** `supabase/migrations/20261219000300_notifications_and_outbox.sql`
  - Added RLS-protected `notifications`, `device_tokens`, `notification_prefs`, and `outbox_events` tables in `pokam_private`.
  - Lock-screen-safe `enqueue_notification(...)` (never leaks exact venue, chat text, or phone numbers).
  - Deduplicated 30-min reminders (`enqueue_reminders()`), hooked into `expire_ephemeral_data()`.
  - Added RPC actions: `notifications`, `read_notification`, `save_notification_prefs`, `register_device_token`, `revoke_device_token`.
  - Service-role-only dispatcher RPCs: `pokam_claim_outbox`, `pokam_complete_outbox`, `pokam_revoke_invalid_token`.
- **Edge Function:** `supabase/functions/notify/index.ts` (protected by `NOTIFY_DISPATCH_SECRET`, respects IST quiet hours, never fakes delivery when FCM credentials are absent).
- **Flutter UI:** Added `lib/features/notifications.dart` (`NotificationsInbox`, `NotificationPrefsScreen`), bell badge in `lib/main.dart`, and demo actions in `lib/data/repository.dart`.
- **UX Fixes:**
  - Updated `guard()` in `lib/core/ui.dart` to unwrap `PostgrestException.message` and `AuthException.message` instead of showing raw exception details.
  - Added `_defaultStart()` in `lib/features/plans.dart` so creating a plan after 10 PM defaults to 9:00 AM instead of silently hitting the late-night rule for accounts under 7 days old.
- **Tests:** Added `supabase/tests/notifications_and_outbox.sql` and 2 Flutter tests (11/11 passing).

### Needed from your side
- [x] Apply `supabase/migrations/20261219000300_notifications_and_outbox.sql` to Supabase.
- [ ] Run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/notifications_and_outbox.sql`.
- [ ] Create a **Firebase project** and provide `google-services.json` (Android) / `GoogleService-Info.plist` (iOS) when ready for live push.
- [ ] Set Supabase Edge Function secrets (never commit these to Git):
  - `NOTIFY_DISPATCH_SECRET`
  - `FCM_SERVICE_ACCOUNT_JSON` (and Apple APNs key for iOS push)
- [ ] Deploy `supabase functions deploy notify` and schedule `pg_cron` (or external scheduler) for `expire_ephemeral_data()` + `notify`.
- [ ] Configure **custom SMTP** in Supabase Auth for real email confirmation & password reset links (and approve transition off auto-confirm).

---

## Phase 3 — P0: Trust, Moderation & Meetup Safety Hardening

### What was done
- **Migration:** `supabase/migrations/20261219000400_trust_moderation_safety.sql`
  - Extended `pokam_private.reports` with `target_message_id`, `category`, `severity` (`high`/`medium`/`low`), `appeal_note`, `resolution_note`, `resolved_by`, `resolved_at`, expanded status check (`pending`, `reviewing`, `reviewed`, `actioned`, `dismissed`, `appealed`), and deduplication index across plan/user/message targets.
  - Added RLS-protected `pokam_private.moderation_actions` audit log.
  - Added RLS-protected `pokam_private.trusted_contacts` (up to 5 contacts per user, strict phone validation).
  - Layered `public.pokam` over `pokam_private.pokam_v3` adding: `report_safety`, `my_reports`, `appeal_report`, `trusted_contacts`, `add_trusted_contact`, `delete_trusted_contact`, plus `safety_v2: true` and `trusted_contacts` in `home`.
  - Added `public.pokam_moderate_v2` (severity-first triage, appeal priority, resolution note, and audit logging; existing `pokam_moderate` preserved for compatibility).
- **Flutter UI:**
  - Added `lib/features/safety.dart` (`MyReportsScreen`, `TrustedContactsScreen`, `showNeedHelpSheet` with `112` dialer shortcut and honest `"Open SMS draft"` labeling).
  - Updated `lib/features/moderation.dart` to show severity, appeal notes, optional moderation reason dialog, and call `moderateV2`.
  - Updated `lib/features/plans.dart` with public-venue safety prompt on Create Plan, `"Need help?"` button + `"Open SMS draft"` label on Plan Detail, and message-level report button in `PlanChat`.
  - Wired **Trusted contacts** and **My reports** into Profile (`lib/main.dart`) and added matching mock actions in `lib/data/repository.dart`.
- **Tests:** Added `supabase/tests/trust_moderation_safety.sql` and 2 Flutter tests (13/13 passing).

### Needed from your side
- [x] Apply `supabase/migrations/20261219000400_trust_moderation_safety.sql` to Supabase.
- [ ] Run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/trust_moderation_safety.sql`.
- [ ] Policy decisions to confirm before public beta:
  - Minimum 3 participants for first-time stranger meetups (or keep 2).
  - Support email address / moderation response target (do not claim 24/7 unless staffed).
  - Retention period for safety reports & moderation audit records (independent of 24h chat expiry).

---

## Phase 4 — P0: Auth Verification, Ops Readiness & Release Prep

### What was done
- **Migration:** `supabase/migrations/20261219000500_ops_and_cron_schedule.sql`
  - Added RLS-protected `pokam_private.job_runs` log table and `pokam_private.run_scheduled_maintenance()` wrapper (never activates destructive deletes automatically).
  - Added moderator-only `public.pokam_ops_health()` RPC (outbox pending/failed, high-severity reports, active device tokens, last maintenance run — zero PII).
- **Runbook:** Added `RELEASE_CHECKLIST.md` covering migrations, `pg_cron` activation, SMTP/deep links, FCM/APNs, Crashlytics/Sentry scrubbing, JDK 21, store UGC disclosures, and rollback plan.
- **Flutter UI:**
  - Added `opsHealth()` to `SupabaseRepository` and an **Ops health** summary card in `lib/features/moderation.dart` (gracefully hidden if RPC not yet applied).
  - Added **Support & grievance** row in Profile (`lib/main.dart`) configurable via `--dart-define=POKAM_SUPPORT_EMAIL=...`.

### Needed from your side
- [x] Apply `supabase/migrations/20261219000500_ops_and_cron_schedule.sql` to Supabase.
- [ ] Approve retention policy and enable `pg_cron` using the commented SQL at the bottom of `000500`.
- [ ] Provide real `--dart-define=POKAM_SUPPORT_EMAIL=...` for release builds.
- [ ] Configure **custom SMTP** in Supabase Auth, test confirmation & reset deep links on Android and iOS, and decide existing-account transition before disabling auto-confirm.
- [ ] Complete Firebase/APNs setup, Edge Function secrets, Crashlytics/Sentry, JDK 21, and Android/iOS production signing per `RELEASE_CHECKLIST.md`.

---

## Phase 5 — P1: Dynamic Location Discovery & Richer Plan Details

### What was done
- **Migration:** `supabase/migrations/20261219000600_rich_plan_details.sql`
  - Added additive columns on `pokam_private.plans`: `description`, `estimated_cost` (`free`/`under_100`/`100_300`/`300_plus`), `payment_arrangement` (`own`/`split`), `languages` (`en`/`ml`), and `activity_level` (`beginner`/`casual`/`active`).
  - Updated `public.pokam` wrapper (over `pokam_private.pokam_v4`) for `create`, `edit_plan`, and order-preserving `home` enrichment (`discovery_v2: true`).
- **Flutter UI:**
  - Upgraded `lib/features/discover.dart` with dynamic neighborhood selector (`areaPresets`: Kakkanad, Edappally, Thrikkakara, Vazhakkala, Kaloor, Marine Drive, Fort Kochi, Aluva), **Free** & **Women only** filter chips, approximate distance (`~X.X km`) & cost labels on `PlanCard`, and visible `© OpenStreetMap contributors` attribution.
  - Upgraded `lib/features/plans.dart` (`CreatePlan` & `PlanDetail`) with `description`, `estimated_cost`, `activity_level`, and `languages`.
- **Tests:** Added widget test verifying dynamic area picker & Free filter chip (14/14 passing).

### Needed from your side
- [ ] Apply `supabase/migrations/20261219000500_ops_and_cron_schedule.sql` and `20261219000600_rich_plan_details.sql` to Supabase in order.
- [ ] Test switching neighborhoods in Discover and posting a plan with description, cost, and activity level.


---

## Phase 6 — P1: Separate Waitlist, Min-Participant Logic & My Plans Upgrades

### What was done
- **Migration:** `supabase/migrations/20261219000700_waitlist_and_my_plans.sql`
  - Added RLS-protected `pokam_private.waitlist` table (`waiting`, `offered`, `promoted`, `expired`, `left`) with 15-minute time-limited offers.
  - Added `pokam_private.promote_waitlist(pid)` triggered automatically on `withdraw`, `remove_member`, and offer expiry inside `expire_ephemeral_data()`.
  - Layered `public.pokam` over `pokam_private.pokam_v5` adding `join_waitlist`, `leave_waitlist`, `accept_waitlist_offer` (never bypasses approval or venue redaction), `running_late`, and `home` fields (`waitlist_enabled`, `waitlist_status`, `waitlist_position`, `waitlist_count`, `below_min`).
- **Flutter UI & Demo:**
  - `lib/features/plans.dart` — Added Join/Leave/Accept waitlist buttons, host below-minimum participants notice, and `"I'm running late"` action.
  - `lib/main.dart` — Upgraded **My Plans** with filter chips (`All`, `Upcoming`, `Hosted`, `Pending`, `Past`) and waitlisted plan visibility.
  - `lib/data/repository.dart` — Added matching demo actions.
- **Tests:** Added `supabase/tests/waitlist_and_my_plans.sql` and Flutter waitlist/`running_late` test (15/15 passing).

### Needed from your side
- [x] Applied `20261219000500_ops_and_cron_schedule.sql` and `20261219000600_rich_plan_details.sql` to Supabase.
- [ ] Apply `supabase/migrations/20261219000700_waitlist_and_my_plans.sql` to Supabase.
- [ ] Run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/waitlist_and_my_plans.sql` on staging if desired.

---

## Phase 7 — Open/Closed Plans, Flexible Capacity, Location Picker & 5-Tab Nav

### What was done
- **Migration:** `supabase/migrations/20261219000800_open_closed_flexible_plans.sql`
  - Added `plan_type` (`open`/`closed`), `visibility` (`public`/`unlisted`), `capacity_unlimited`, `max_spots` (nullable when unlimited, 2–500 when fixed), `eligibility` (`everyone`/`women_only`/`adults_only`/`youth_only`), `additional_instructions`, and `completed_at` on `pokam_private.plans`.
  - Added `is_minor`, `parental_consent_at`, `location_lat`, `location_lng`, `locality`, `state`, `country` on `pokam_private.profiles`.
  - **Removed 7-day late-night / women-only hosting block and 48h cap** in `create` & `edit_plan` (retaining past-time rejection and atomic capacity checks under `pg_advisory_xact_lock`).
  - **Removed blanket 18+ gate** in `save_profile`, replacing it with minimum age 13 + server-computed `is_minor` flag + `parental_consent` check + `adults_only` / `youth_only` isolation.
  - Added `complete_plan` and `save_location` RPC actions; backfilled existing plans to `open`/`closed` & `eligibility`.
- **Location Services & Map Picker:**
  - Added `lib/core/location_service.dart` (debounced autocomplete, in-memory cache, rate-limit backoff, configurable `--dart-define=GEOCODING_API_URL=...` Photon/OSM endpoint, curated Kerala/Kochi fallback).
  - Added `lib/features/location_picker.dart` (search autocomplete, interactive OSM map with tap-to-place pin, recenter, skip option, structured locality/city/state/country card, and OSM attribution).
- **UI & Navigation:**
  - Redesigned `CreatePlan` (`lib/features/plans.dart`) with **Open Plan / Closed Plan** selection, **Visibility**, **Unlimited / Fixed capacity (2–500)**, **Eligibility**, **Additional instructions**, **LocationPickerScreen** button, and preview sheet.
  - Updated `PlanCard` (`lib/features/discover.dart`) and `PlanDetail` (`lib/features/plans.dart`) with Open/Closed badges, Unlimited capacity display, `complete_plan` button, and contextual statuses (`Plan Cancelled`, `Plan Completed`).
  - Upgraded bottom navigation in `lib/main.dart` to **5 tabs: Discover, My plans, Create, Activity (Notifications Inbox), Profile** + **Update location** tile.
- **Tests:** Added tests for open/unlimited plans beyond 48h, `complete_plan`, and `save_location` (17/17 passing).

### Needed from your side
- [ ] Apply `supabase/migrations/20261219000800_open_closed_flexible_plans.sql` to Supabase (after `000700`).
- [ ] **Legal review before allowing under-18 users in India:** DPDP Act 2023 requires *verifiable* parental consent for minors (a checkbox alone is not sufficient in production).
- [ ] Optional: configure `--dart-define=GEOCODING_API_URL=https://...` (Photon / MapTiler / Geoapify) for production-scale autocomplete.
- [ ] Optional: add native `geolocator` plugin + Android/iOS location permissions when ready for live GPS auto-detection.

---

## Phase 8 — Smart Availability Matching ("I'm Free Now")

### What was done
- **Migration:** `supabase/migrations/20261220000900_smart_availability_matching.sql`
  - Added RLS-protected `pokam_private.availability_prefs` (`1`/`2`/`4` hour window, activities, languages, travel radius `1–50 km`, max budget, explicit `invite_opt_in`, expiry).
  - Added `set_availability` (syncs legacy `profiles.free_until` when opted in) and deterministic `availability_matches` RPC (zero fake matches, zero private venue leakage).
  - Layered `public.pokam` over `pokam_private.pokam_v7` adding `smart_availability_enabled: true` and `availability` to `home`.
- **Flutter UI & Demo:**
  - Added `lib/features/availability.dart` (`SmartAvailabilityScreen`) with window selector, activity/language/radius/budget filters, host-invite opt-in toggle, and live matching plans list.
  - Wired into Discover's **"I'm free for 2 hours"** card (`lib/features/discover.dart`, `lib/main.dart`) and added matching mock handlers in `lib/data/repository.dart`.
- **Tests:** Added `supabase/tests/smart_availability_matching.sql` and Flutter deterministic matching test (18/18 passing).

### Needed from your side
- [x] Applied `20261219000700_waitlist_and_my_plans.sql` and `20261219000800_open_closed_flexible_plans.sql` to Supabase.
- [ ] Apply `supabase/migrations/20261220000900_smart_availability_matching.sql` to Supabase.
- [ ] Test **"Customize & find matches"** from the Discover availability card against your live plans.

---

## Phase 9 — Verified Attendance Check-In & Shareable Plan Links

### What was done
- **Migration:** `supabase/migrations/20261220001000_checkin_and_sharing.sql`
  - Added RLS-protected `pokam_private.checkin_codes`, `pokam_private.checkins` (replay-safe `(plan_id, user_id)` PK), and `pokam_private.attendance_disputes`.
  - Added RPC actions: `generate_checkin_code` (host-only, 6-digit, 30-min expiry, valid `[start-30m, end+2h]`), `verify_checkin_code` (confirmed member only, replay-rejected), `dispute_attendance`, and `public_plan_preview` (never exposes `exact_place`, phones, or member list).
  - Layered `public.pokam` over `pokam_private.pokam_v8` adding `checkin_enabled: true`, `checked_in`, and `verified_checkins` to `home`.
- **Flutter UI & Demo:**
  - `lib/features/plans.dart` — Added **Share plan** public preview sheet (configurable via `--dart-define=POKAM_SHARE_BASE_URL=...`), host **Show check-in code**, member **Check in with code**, and **Attendance verified** badge.
  - `lib/data/repository.dart` — Added matching demo actions.
- **Tests:** Added `supabase/tests/checkin_and_sharing.sql` and Flutter test for `public_plan_preview` redaction & dispute validation (19/19 passing).

### Needed from your side
- [x] Applied `20261220000900_smart_availability_matching.sql` to Supabase.
- [ ] Apply `20261220001000_checkin_and_sharing.sql` to Supabase.
- [ ] Optional: configure owner domain for Android App Links / iOS Universal Links and pass `--dart-define=POKAM_SHARE_BASE_URL=https://yourdomain.com/plan`.

---

## Phase 10 (P2) — Post-Meetup Feedback, Mutual Connections & Recurring Templates

### What was done
- **Migration:** `supabase/migrations/20261220001100_feedback_and_connections.sql`
  - Added RLS-protected `pokam_private.plan_feedback`, `pokam_private.meet_again_choices` (unilateral picks never exposed), and `pokam_private.connections` (created **only** on mutual agreement).
  - Added RPC actions: `submit_feedback`, `connections`, `remove_connection`, plus `connections_enabled: true` and `connection_count` in `home`.
- **Flutter UI & Demo:**
  - Added `lib/features/connections.dart` (`ConnectionsScreen`, `showFeedbackSheet`).
  - Wired **Mutual connections** in Profile (`lib/main.dart`), **Feedback & meet again** and **Repeat similar plan** in `PlanDetail` (`lib/features/plans.dart`), and demo handlers in `lib/data/repository.dart`.
- **Tests:** Added `supabase/tests/feedback_and_connections.sql` and Flutter test (20/20 passing).

### Needed from your side
- [x] Applied `20261220001000_checkin_and_sharing.sql` to Supabase.
- [ ] Apply `supabase/migrations/20261220001100_feedback_and_connections.sql` to Supabase.
- [ ] Review all Malayalam copy across new screens with a fluent speaker before public launch.

---

## Phase 11 — Complete Firebase Cloud Messaging (FCM HTTP v1) Integration

### What was done
- **Credential security:** Added `*firebase-adminsdk*.json`, `*service-account*.json`, `google-services.json`, `/android/app/google-services.json`, and `GoogleService-Info.plist` to `.gitignore` and copied `google-services.json` to `android/app/google-services.json` (never committed to Git).
- **Edge Function (`supabase/functions/notify/index.ts`):**
  - Replaced placeholder with full Google OAuth 2.0 JWT bearer exchange (`RS256` via Web Crypto `crypto.subtle`) using `FCM_SERVICE_ACCOUNT_JSON`.
  - Added short-lived in-memory OAuth access token cache (60s refresh margin).
  - Integrated FCM HTTP v1 API (`messages:send`) with lock-screen-safe payloads (`title`, `body`, `event_type`, `plan_id` only).
  - Quiet hours now **defer** non-urgent alerts back to `pending` instead of discarding them.
  - Revokes invalid/expired tokens (`pokam_revoke_invalid_token`), retries transient `429`/`5xx`/network errors (`pending`), and tracks `sent` / `deferred` / `retried` / `skipped` / `revoked_tokens`.
- **Gateway auth (`supabase/config.toml`):** Added `[functions.notify]` with `verify_jwt = false` (protected by `x-dispatch-secret`).
- **Flutter & Android:**
  - Added `firebase_core` (`5.3.0`) and `firebase_messaging` (`17.2.0`).
  - Created `lib/core/push_service.dart` (initialization, permission request, `register()` + `onRegistered` token sync, token revocation on sign-out, foreground SnackBar with **Open**, background & terminated tap navigation to `plan_id` / Activity tab).
  - Wired `PushService` into `lib/main.dart`.
  - Conditionally applied `com.google.gms.google-services` in `android/app/build.gradle.kts` (`4.4.4` in `android/settings.gradle.kts`).
  - Added `POST_NOTIFICATIONS` permission and `pokam_updates` default notification channel in `android/app/src/main/AndroidManifest.xml`.
- **Secrets verified (names only):** `FCM_SERVICE_ACCOUNT_JSON` and `NOTIFY_DISPATCH_SECRET` are already set in Supabase Edge Function secrets.

### Verified
- `flutter analyze` → **No issues found! (1.0s)**
- `flutter test` → **20/20 tests passed**
- `git status` verified zero credential JSON files staged or committed.

### Needed from your side
- [x] Applied `20261220001100_feedback_and_connections.sql` to Supabase.
- [ ] Deploy `notify` with server-side bundling (CLI requested explicit consent for production deploy):
  ```sh
  npx -y supabase functions deploy notify --use-api --no-verify-jwt
  ```
- [ ] Rebuild & install Android app (`flutter build apk --release` or `flutter run`) and test a real notification workflow (join request → inbox → `notify` POST with `x-dispatch-secret`) on a physical Android device **before** enabling the production `pg_cron` schedule.
- [ ] Delete the root copy of `pokam-8bb0b-firebase-adminsdk-fbsvc-d020c67dfd.json` once you no longer need it locally (it is already stored in Supabase secrets).

---

## Phase 12 — Fix FCM Device Registration (`device_tokens` = 0)

### Root Cause
In `firebase_messaging 17.2.0`, `register()` / `onRegistered` is **disabled by default on Android** unless `firebase_messaging_installation_id_enabled=true` is set in `AndroidManifest.xml`, so it threw and failed silently inside `catch (_) {}`. Even when enabled, it emits a **Firebase Installation ID (FID)** rather than the **FCM registration token** expected by `supabase/functions/notify/index.ts` (`messages:send` with `message.token`).

### Fixes Applied
- Updated `lib/core/push_service.dart`:
  - Switched to `messaging.getToken()` and `messaging.onTokenRefresh` (with targeted `// ignore: deprecated_member_use` comment documenting why).
  - Tracked `_registeredUserId` alongside `_registeredToken` so **account switching** on the same device re-registers cleanly.
  - Added 1 delayed retry (3s) on transient RPC failure.
  - Added masked `[PokamPush]` debug logs (init, permission, token suffix+length only — never full tokens or secrets, RPC results).
  - Confirmed `pokam_private.device_tokens` / `register_device_token` RPC signature (`token`, `platform`) and `supabase/functions/notify/index.ts` FCM HTTP v1 dispatch (zero placeholder logic).

### Verified
- `flutter analyze` → **No issues found! (1.5s)**
- `flutter test` → **20/20 tests passed**
- `flutter build apk --release` → **Succeeded (`59.6MB`)**

### Needed from your side
- [ ] Install the newly built `build/app/outputs/flutter-apk/app-release.apk` (or run `flutter run`), sign in, grant notification permission, and re-run:
  ```sql
  SELECT count(*) AS registered_devices FROM pokam_private.device_tokens;
  ```
- [ ] Trigger a test notification (e.g., join request) and call `notify` with `x-dispatch-secret` to verify end-to-end delivery on your Android device before enabling `pg_cron`.

---

## UI Redesign Phase 1 (P0) — Design Tokens, Shared Secondary Header & Bottom Bar

### What was done
- **Design tokens & typography (`lib/core/ui.dart`):** Aligned palette (`#F7F7EF`, `#174B39`, `#DDF09D`, `#172E26`, `#52635B`, `#E2E6DD`, `#A72C2C`), shared type scale (`24/30`, `19/25`, `17/23`, `16/23`, `14/20`), minimum `48×48` touch targets, and 16px edge padding.
- **Shared `SecondaryAppBar` (`lib/core/ui.dart`):** Explicit Back (or Close for modals) arrow always rendered — even on cold notification launches with no parent route — with deterministic `onFallback`. Adopted across `CreatePlan`, `PlanDetail`, `PlanChat`, `NotificationsInbox`, `NotificationPrefsScreen`, `MyReportsScreen`, `TrustedContactsScreen`, `ConnectionsScreen`, `SmartAvailabilityScreen`, `LocationPickerScreen`, and `Moderation`.
- **Root header & bottom bar (`lib/main.dart`):**
  - Removed the duplicate bell icon from the header (Activity tab is the single inbox).
  - Added `PopScope` so Android system Back on any secondary tab returns to Discover.
  - Only Discover shows the `pokam` wordmark + area label; My plans & Profile show compact titles; Activity hides the redundant root `AppBar`.
  - Added thin top divider on the 68px white `NavigationBar` and a contained forest-green circular `+` Create button.
- **Tests (`test/widget_test.dart`):** Added regression tests verifying no duplicate bell icon and `SecondaryAppBar` Back arrow + fallback with no parent (21/21 passing).

### Verified
- `flutter analyze` → **No issues found! (1.8s)**
- `flutter test` → **21/21 tests passed**

---

## UI Redesign Phase 2 (P0/P1) — Compact Discover Viewport & Filter Sheet

### What was done
- **Discover first viewport (`lib/features/discover.dart`):**
  - Moved the large `HeroBanner` artwork to the empty feed so the first plan card is immediately visible above the fold.
  - Ordered controls cleanly: Search bar → single compact **`Free for 2 hours? [Set]`** row → category chips → `Nearby plans · Filters (N) · Map` → active filter summary (`Clear`) → plan cards.
- **Filters bottom sheet (`lib/features/discover.dart`):** Area, Time, Distance, Free-only, and Women-only filters now live in a modal sheet with **Reset** and **Show results** (applied only on confirm).
- **Clearer `PlanCard` labels (`lib/features/discover.dart`):** Replaced `"Closed Plan"` with **`"Approval required"`**, updated attendance copy (`2 of 4 joined`), and updated distance wording (`About 2.1 km`).
- **Refresh indicator:** Set `displacement: 28` to prevent resting peek artifacts.
- **Tests (`test/widget_test.dart`):** Updated Discover test to verify compact availability row, Filters bottom sheet, Reset / Show results, and `"Approval required"` label (21/21 passing).

### Verified
- `flutter analyze` → **No issues found!**
- `flutter test` → **21/21 tests passed**

---

## UI Redesign Phase 3 (P0) — 4-Step `CreatePlan` Wizard & Draft Safety

### What was done
- **4-Step Wizard (`lib/features/plans.dart`):**
  - Replaced the long continuous `CreatePlan` form with 4 focused steps + progress bar + single sticky bottom primary CTA:
    1. **What:** Category chips, title, optional description.
    2. **When & where:** Start time + computed end time, single duration picker, dedicated **`Pick area on map`** button (no embedded map clutter), public area & private exact meeting place, public-venue safety prompt.
    3. **Who can join:** **Join instantly** / **Request approval** cards, Visibility, Eligibility, Unlimited toggle or fixed Min/Max counters, Cost, Activity level, and Additional instructions.
    4. **Review:** Separate **Public preview** & **Approved members only** cards with direct `Edit` links back to each step.
- **Safety:** Added `PopScope` dirty-exit confirmation (`Discard` / `Keep editing`) and `if (busy) return;` double-tap publish guard.
- **Tests (`test/widget_test.dart`):** Added widget test verifying `Step 1/4` → `Step 2/4` transition and dedicated map picker button (22/22 passing).

### Verified
- `flutter analyze` → **No issues found!**
- `flutter test` → **22/22 tests passed**

---

## UI Redesign Phase 4 (P1) — `PlanDetail` Summary Header, `PlanChat` Starters & `Invites` Tab

### What was done
- **`PlanDetail` (`lib/features/plans.dart`):** Replaced the repeated tappable `PlanCard` inside its own detail view with a dedicated non-tappable summary header (category badge, real headline title, Open / Approval required label, schedule + duration, attendance, cost).
- **`PlanChat` (`lib/features/plans.dart`):** Replaced generic closure text with the actual computed closure date/time (`starts_at + 24h`) and added selectable first-message starter chips (*"Hey everyone!"*, *"On my way!"*, *"See you at the entrance"*) that fill the composer draft.
- **`My plans` (`lib/main.dart`):** Added the dedicated **`Invites`** filter tab separated from `Pending` requests, with live counts on all tabs (`All`, `Upcoming`, `Hosted`, `Pending`, `Invites`, `Past`).

### Verified
- `flutter analyze` → **No issues found!**
- `flutter test` → **22/22 tests passed**

---

## UI Redesign Phase 5 (P1/P2) — Activity Grouping, Profile Consolidation & Phone Label Fix

### What was done
- **Activity inbox (`lib/features/notifications.dart`):**
  - Grouped notifications by day (**Today / Yesterday / Earlier**).
  - Added optimistic read-state rollback on server error + accessible unread/read `Semantics` labels.
  - Safe root-tab tap handling (`if (!widget.isRootTab) Navigator.pop(context)`).
- **Profile consolidation (`lib/main.dart`):**
  - Removed the duplicate legacy **`Trusted contact`** row when `safety_v2` is active so only one unified **Trusted contacts** entry appears.
  - Added **Community & safety** section header.
- **Trusted contacts editor (`lib/features/safety.dart`):** Replaced truncated phone label with persistent **`Phone number`** label and non-truncated multi-line helper (`Include country code, e.g. +919876543210`).

### Verified
- `flutter analyze` → **No issues found!**
- `flutter test` → **22/22 tests passed**

---

## UI Redesign Phase 6 — Release Build, Device Install & Final Verification

### What was verified
- `flutter analyze` → **No issues found! (1.1s)**
- `flutter test` → **22/22 tests passed**
- `flutter build apk --release` → **Built `build/app/outputs/flutter-apk/app-release.apk` (`59.7MB`, 40.4s)**
- `flutter install --release -d 1426931599032802` → **Installed cleanly on `TECNO LJ8k` (Android 16 / API 36, 2.97s)**

### Manual QA Checklist on `TECNO LJ8k`
- [ ] Sign in, grant notification permission, and verify:
  ```sql
  SELECT count(*) AS registered_devices FROM pokam_private.device_tokens;
  ```
- [ ] Walk every Back arrow + Android hardware Back gesture (Discover → detail → chat, Activity → detail, Create 4-step wizard dirty exit, secondary tab root → Discover).
- [ ] Check Discover first viewport, Filters sheet (`Reset` / `Show results`), and `"Approval required"` label.
- [ ] Check **My plans** tabs (`All`, `Upcoming`, `Hosted`, `Pending`, `Invites`, `Past`) and **Profile** (single **Trusted contacts** list, non-truncated phone helper).
- [ ] Trigger a test notification + `notify` Edge Function call before enabling `pg_cron`.
- [ ] *(Optional)* Install JDK 21 and remove the `lintVital*` workaround in `android/build.gradle.kts` before Play Store upload.
