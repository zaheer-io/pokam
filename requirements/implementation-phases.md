# Pokam — Step-by-Step Phased Implementation Plan

**Source brief:** [pokam-imp.md](../pokam-imp.md)  
**Baseline verified:** `0.3.0+3` (Flutter + Supabase/PostGIS/Edge Functions, 19 December 2026)  
**Current status:** Baseline + P0 Increment 1 complete locally (`flutter analyze` clean, 6/6 Flutter tests passing, Android debug/release APK builds, local SQL regression fixture passing).

> **Rule:** Complete and verify one phase at a time. Never skip P0 safety/production blockers before a public launch. Keep migrations additive and backward-compatible, and do not deploy to hosted Supabase or configure external secrets without explicit owner approval.

---

## Overview Roadmap

| Phase | Priority | Focus | Depends On |
| :--- | :--- | :--- | :--- |
| **Phase 0** | Baseline | Verify & stabilize `0.3.0+3` (already done locally) | — |
| **Phase 1** | P0 | Full plan lifecycle (edit, reschedule, remove member, min-attendance, reconfirmation, conflicts) | Phase 0 |
| **Phase 2** | P0 | Durable notifications inbox, event outbox & native push (FCM / APNs) | Phase 1 |
| **Phase 3** | P0 | Trust, moderation & safety hardening (member/message reports, severity triage, audit/appeals, trusted contacts) | Phase 1 |
| **Phase 4** | P0 | Auth verification, ops readiness & release prep (SMTP, deep links, cron cleanup, observability, JDK 21, signing) | Phases 1–3 |
| **Phase 5** | P1 | Dynamic location discovery & richer plan details | Phase 4 |
| **Phase 6** | P1 | Separate waitlist, minimum-participant deadline & My Plans upgrades | Phase 5 |
| **Phase 7** | P1 | Smart availability matching ("I'm Free Now") | Phase 5 |
| **Phase 8** | P1 | Verified attendance check-in (QR/code), disputes & shareable plan deep links | Phases 4, 6 |
| **Phase 9** | P2 | Post-meetup feedback, mutual connections, personalized ranking & templates | Phase 8 |
| **Phase 10** | P3 | Optional future features (albums, partnerships, paid plans, live location) | Beta validation |

---

## Phase 0 — Baseline Verification & Staging Rollout (Completed Locally)

**Already in repo (`0.3.0+3`):**
- Email/password auth, recovery, demo isolation (`--dart-define=POKAM_DEMO=true`), bilingual UI, consent, profile photo upload (`pokam-avatars` private bucket).
- Exact 18th-birthday boundary check in `Asia/Kolkata` (`lib/features/account.dart`, `supabase/migrations/20261219000100_eligibility_and_lifecycle.sql`).
- Member `withdraw`, host `cancel`, advisory-lock concurrency guard, 7-day cancellation notices in `home`.
- Bilingual report categories on plan/host reports.

**Owner / Staging Action Needed Before Phase 1 Goes Live:**
- [ ] Initialize first Git commit so every phase is cleanly tracked and reversible.
- [ ] Rehearse and apply `20261219000100_eligibility_and_lifecycle.sql` in **staging** Supabase (note: users turning 18 this calendar year need `0.3.0+`).

---

## Phase 1 — P0: Complete Plan Lifecycle (`pokam-imp.md` §6.2)

**Goal:** Every plan and membership transition is atomic, server-enforced, idempotent, and clear to users.

### Steps
1. **Database migration (additive):**
   - Add lifecycle state columns/checks to `pokam_private.plans` (e.g., `ends_at`/`duration_minutes`, `min_participants`, `updated_at`, explicit status: `published`, `in_progress`, `completed`, `cancelled`, `expired`, `hidden`).
   - Add `removed` (and reason) + `reconfirmed_at` support on `pokam_private.members`.
   - Create RPC actions inside `public.pokam` wrapper (under `pg_advisory_xact_lock`):
     - `edit_plan` (title, description, public area, private venue, start time, duration, capacity ≥ current confirmed).
     - `remove_member` (host removes approved/requested member with optional reason; frees seat; revokes venue & chat access).
     - `reconfirm` (member reconfirms after material time/venue change, or withdraws cleanly).
   - Detect overlapping confirmed plans and return a warning flag.
2. **Flutter UI (`lib/features/plans.dart`, `lib/main.dart`, `lib/data/repository.dart`):**
   - Host actions: **Edit / Reschedule plan**, **Remove member** (with reason dialog).
   - Member UI: Material-change banner prompting **Reconfirm** or **Leave**.
   - Show clear cancellation/attendance rules before joining.
   - Surface overlapping-plan warning before confirming join/create.
   - Enforce UTC storage / `Asia/Kolkata` display consistently.
3. **Tests:**
   - Extend `supabase/tests/eligibility_and_lifecycle.sql` for edit, reschedule, capacity floor, unauthorized edit/remove, member removal revoking venue/chat, and overlap warning.
   - Add Flutter widget/unit tests in `test/` for edit/reschedule, remove member, and reconfirmation.
   - Document parallel-session last-seat concurrency test script.

**Acceptance:** Host cannot lower capacity below confirmed members; removed/withdrawn members lose exact venue & chat immediately; material changes trigger reconfirmation; cancelled/expired plans cannot be joined.

---

## Phase 2 — P0: Durable Notifications Inbox, Outbox & Native Push (`pokam-imp.md` §6.3)

**Goal:** Users reliably see and receive authorized notifications without leaking private venues or message contents.

### Steps
1. **Database migration:**
   - `pokam_private.notifications` (per-user inbox: `id`, `user_id`, `event_type`, `plan_id`, `title`, `body`, `dedupe_key`, `read_at`, `created_at`) with strict RLS.
   - `pokam_private.device_tokens` (multi-device FCM/APNs tokens, `platform`, `updated_at`, `revoked_at`) with strict RLS.
   - `pokam_private.notification_prefs` (per-category toggles, quiet hours).
   - `pokam_private.outbox_events` (durable, deduplicated queue written inside the same transaction as joins, approvals, invites, edits, cancellations, messages, reminders).
2. **Edge Function / Dispatcher (`supabase/functions/notify/`):**
   - Reads pending `outbox_events`, checks user preferences & quiet hours, writes inbox rows, and dispatches FCM/APNs payloads (lock-screen safe — **no exact venue, chat text, or phone numbers**).
   - Retries transient failures and revokes invalid tokens.
3. **Flutter UI & Client:**
   - Add **Notifications Inbox** screen accessible from Discover header with unread badge, mark-read, and safe deep navigation to plan/My Plans.
   - Add **Notification Preferences** & quiet hours in Profile.
   - Integrate `firebase_messaging` for foreground/background/terminated handling, permission prompt with context, and token registration/revocation on sign-out & account deletion.
4. **Tests:**
   - SQL tests verifying RLS on inbox/tokens/prefs, deduplication keys, and outbox creation on state changes.
   - Flutter tests for inbox read/unread states and safe navigation when push is unavailable.

**External Owner Setup Needed:**
- Firebase project (`google-services.json` / `GoogleService-Info.plist`) & FCM server credentials in Supabase Edge Function secrets.
- Apple APNs key for iOS push.

**Acceptance:** Two real devices receive authorized push alerts and navigate correctly; lock-screen text hides private data; sign-out/delete revokes tokens; inbox stays accurate even if push fails.

---

## Phase 3 — P0: Trust, Moderation & Meetup Safety Hardening (`pokam-imp.md` §6.4–§6.5)

**Goal:** Move from basic plan/host reporting and count-only thresholds to full, auditable safety workflows.

### Steps
1. **Database migration:**
   - Extend `pokam_private.reports` to support reporting **members** and **messages** (not just plans/hosts), with structured category column, severity, status (`pending`/`reviewing`/`actioned`/`dismissed`/`appealed`), and unique deduplication constraint per reporter + target + incident window.
   - Add `pokam_private.moderation_actions` audit log (`moderator_id`, `target_type`, `target_id`, `action`, `reason`, `created_at`, `reversed_at`).
   - Add appeal/status field so reporters/affected users can see safe status updates without exposing reporter identity to the accused.
   - Enforce blocks across **all** paths (discovery, invites, chat, recommendations).
   - Support **multiple trusted contacts** per user (strict RLS) and optional check-in/check-out reminder state.
2. **Flutter UI (`lib/features/moderation.dart`, `lib/features/plans.dart`, `lib/features/account.dart`):**
   - Report button on **member profiles** and **individual chat messages**.
   - Upgrade **Moderator Queue** to sort by severity/status/age, display audit history, and record required reason on every action.
   - Add **My Reports / Appeal** view for users.
   - Add **"Need help?"** sheet during active plans (trusted contact SMS draft clearly labeled `"Open SMS draft"`, plus device emergency dialer shortcut — never presented as a monitored SOS).
   - Prompt against private homes/isolated venues during plan creation.
3. **Tests:**
   - SQL tests verifying duplicate reports do not inflate counts, non-moderators cannot access queue/audit, blocked users cannot invite or chat, and reporter identity is never exposed.
   - Flutter widget tests for message/member reporting and `"Open SMS draft"` labeling.

**Owner Policy Decisions Needed:**
- Confirm minimum-3 policy for first-time stranger meetups.
- Define support email/contact, moderation response target, and safety-evidence retention period.

---

## Phase 4 — P0: Auth Verification, Ops Readiness & Release Prep (`pokam-imp.md` §6.1, §6.6)

**Goal:** Production-ready auth, monitoring, scheduled cleanup, and store builds.

### Steps
1. **Auth & Email Verification:**
   - Configure custom SMTP in Supabase Auth; test confirmation & password-reset deep links on Android and iOS (including expired/invalid tokens and existing sessions).
   - Plan existing-account transition before turning off auto-confirmation.
   - Add signup/login/reset rate limiting and non-enumerating error messages.
   - Evaluate optional phone verification (documenting clearly that phone ≠ age/gender/identity proof).
2. **Background Jobs & Cleanup:**
   - Schedule `pg_cron` (or scheduled Edge Function) for: plan expiry, 30-min reminders, invitation expiry, outbox dispatch/retries, and chat/expired-data cleanup.
   - Keep expired chat unreadable at request time even before physical purge.
3. **Observability & Security:**
   - Integrate privacy-aware crash/error reporting (Sentry or Crashlytics — no tokens, phones, or exact coordinates in logs).
   - Confirm staging vs. production separation, backup/restore drill, and EXIF metadata stripping on avatar uploads.
   - Review `pokam-imp.md` §12 security checklist against all RPCs, RLS policies, and Realtime channels.
4. **Release Build Hygiene:**
   - Install **JDK 21**, switch `flutter config --jdk-dir`, and remove the `lintVital*` workaround in `android/build.gradle.kts`.
   - Configure Android/iOS production signing, deep links, store privacy disclosures, and UGC moderation policy.
   - Document rollback plan and release checklist in `README.md`.

**Acceptance:** Full P0 checklist in `pokam-imp.md` §12 passes on staging and two real devices; production release checklist signed off by owner.

---

## Phase 5 — P1: Dynamic Location Discovery & Richer Plan Details (`pokam-imp.md` §7.1–§7.2, §7.4)

**Goal:** Move beyond fixed Kakkanad center and add richer, activity-first plan info.

### Steps
1. Replace fixed Kakkanad search center with **selected neighborhood picker** + optional foreground device location (with graceful permission denial).
2. Use public-area centroids / coarse pins so unauthorized clients cannot infer private venues; keep OSM attribution visible.
3. Add **pagination**, loading skeletons, retry, offline/stale indicators, and free/low-cost + women-only filter chips.
4. Extend Plan Creation & Detail models/UI with:
   - `description`, `duration`/`end_time`, `min_participants`
   - `estimated_cost` (Free / ₹ range) & `payment_arrangement`
   - `languages` (Malayalam, English) & `activity_level` (beginner-friendly, casual)
   - Clear public vs. private preview before publishing.

**Acceptance:** Changing area updates feed/distances; app works fully without location permission; no unauthorized exact coordinates appear in queries, map pins, or Realtime payloads.

---

## Phase 6 — P1: Separate Waitlist, Minimum-Participant Logic & My Plans (`pokam-imp.md` §7.5–§7.6)

**Goal:** Handle full plans cleanly without confusing capacity waitlists with host-approval requests.

### Steps
1. Add dedicated `waitlist` table/status with queue position, `offered_at`, and `offer_expires_at` (separate from `requested` / `approved`).
2. Atomic promotion/offer transaction when a spot opens (never bypassing approval on approval-required plans; never exposing `exact_place` before confirmation).
3. Scheduled job expires unclaimed offers and promotes the next eligible user idempotently.
4. Add configurable **minimum-participant deadline**: notify host to cancel, reschedule, or proceed.
5. Reorganize **My Plans** into clear tabs (`Upcoming`, `Hosted`, `Requests / Invites / Waitlist`, `Past`), add unread chat indicators, `"I'm running late"` status, and safe calendar export.

---

## Phase 7 — P1: Smart Availability Matching (`pokam-imp.md` §7.3)

**Goal:** Make **"I'm Free Now"** Pokam's signature zero-friction discovery flow.

### Steps
1. Expand availability table/RPC to support: configurable window (`1h`, `2h`, `4h`), multiple activities, optional language, travel radius, estimated budget, and explicit invitation opt-in/opt-out.
2. Build deterministic matching RPC (overlapping time, activity, language, radius, budget, capacity, eligibility, blocks, host reliability — no fake matches or auto-enrollment).
3. Surface compatible existing plans first; suggest forming a group plan only with explicit consent.
4. Enforce server-side availability expiry, invitation deadlines, deduplication, and throttling.

---

## Phase 8 — P1: Verified Attendance Check-In & Shareable Plan Links (`pokam-imp.md` §7.7–§7.8)

**Goal:** Stronger attendance trust and viral, privacy-safe sharing.

### Steps
1. **Verified Attendance:** Short-lived, plan-scoped check-in code/QR valid only during the meetup window; server validates membership, time, state, and replay protection; retain manual fallback + dispute flow; distinguish verified vs. self-reported vs. excused cancellation in explainable reliability labels (no "safe person" guarantee, show "new member" when history is low).
2. **Shareable Plans & Deep Links:** Generate owner-domain URLs (Android App Links / iOS Universal Links) and original shareable invitation cards (title, public area, category, time, cost, spots — **never** exact venue, phones, or tokens); handle logged-out public preview plus expired/cancelled/private states.

---

## Phase 9 — P2: Retention, Community & Recommendations (`pokam-imp.md` §8)

*(Implement after P0–P1 beta evidence shows healthy completed meetups.)*

1. **Structured post-meetup feedback:** Attended? Matched description? Felt comfortable? Meet again (private mutual-only selection)? Safety issue?
2. **Mutual connections:** Unlock only on mutual consent; support disconnect/block/rate limits; allow inviting connections to future plans.
3. **Explainable recommendations:** Simple transparent signals (interests, languages, attended categories, areas) with concise reason labels and opt-out/reset.
4. **Recurring templates & curated venues:** Duplicate previous plan within the 48h window; optional permission-sourced venue catalog.
5. **Fluent Malayalam QA:** Full review of all new strings, dates, notifications, errors, and search aliases.

---

## Phase 10 — P3: Optional Future Scope (`pokam-imp.md` §9)

*(Deferred until meetup completion and retention validate demand.)*
- Consent-based plan cover images / event photo albums with moderation & private retention.
- Venue partnerships, organizer tools, and clearly labeled sponsored/paid experiences.
- Advanced group matching.
- Opt-in, time-limited, revocable trusted-contact live location sharing.

---

## Suggested Immediate Next Step

Start **Phase 1 (Complete Plan Lifecycle)**:
1. Create an initial Git commit for the current `0.3.0+3` baseline.
2. Add a versioned migration (`supabase/migrations/20261219000200_plan_lifecycle_edit_remove.sql`) for `edit_plan`, `remove_member`, `reconfirm`, `duration_minutes`/`min_participants`, and overlap warning.
3. Update `lib/data/repository.dart`, `lib/features/plans.dart`, `lib/main.dart`, and `test/widget_test.dart` + `supabase/tests/`.
4. Run `flutter analyze`, `flutter test`, and SQL regression tests, then report back before moving to Phase 2.
