# Pokam — Full App Audit, Bug Fixes & Phased Roadmap

> **Audit date:** 2026-12-20
> **Codebase snapshot:** ~15,011 lines across 15 Dart files and 17 SQL migrations
> **Checks:** `flutter analyze` → **0 issues** · `flutter test` → **28/28 passed** · Release APK (`60.1MB`) installed on `TECNO LJ8k`

---

## 1. Session-by-Session Audit

| Session / Module | File(s) | Status | Key Findings |
|---|---|---|---|
| **App Shell, Nav & Loading** | [main.dart](file:///home/zaheer/Antigravity/Pokam/lib/main.dart) (`1,744` lines) | Good · Needs split | Uses `SkeletonHome` on startup. **My plans** has Next Up hero card, count chips, contextual empty states. **Profile** has hero card, icon vibes, grouped Preferences & Safety cards. File is large and mixes shell, My plans, Profile, Settings, and contact dialog. Still has one `LinearProgressIndicator` at line 110. |
| **Onboarding & Phone Auth** | [account.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/account.dart) (`721` lines) | Good · Copy cleanup | 3-step onboarding (`About you` → `Your area` → `Pick your vibes`), 18+ restriction removed, saved location pre-populates on edit. **Bug/stale copy:** line 297 still says `"Join instant open plans or request approval"`. `LinearProgressIndicator` at line 681 is fine as a step progress bar. |
| **Discover & Filters** | [discover.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/discover.dart) (`700` lines) | Good · Minor cleanup | Compact viewport, Filters sheet, category chips, map/list toggle, **Further away** fallback when nothing is within selected radius. Still displays legacy `"Host approval"` tag (lines 554–555, 634, 651–652) for older closed plans. |
| **Location Picker & Map** | [area_map.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/area_map.dart) (`314` lines), [location_picker.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/location_picker.dart) (`281` lines), [location_service.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/location_service.dart) (`287` lines) | Good | Smooth 2-finger pinch-to-zoom (`3–18`), Standard / Light / Dark map switcher, curated Kochi/Kerala fallback search (incl. Palarivattom), readable `resolvePin()`. Inline `CircularProgressIndicator` in search bar (`location_picker.dart:171`) and `LinearProgressIndicator` during GPS locate (`location_picker.dart:221`). |
| **Create Plan / Edit Plan** | [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart) (`3,516` lines) | **Needs bug fix** | Redesigned `Set time and place` (quick presets, duration chips, unified Where card) and `Set the group size` (preset chips + collapsible `More options`). **CRITICAL BUG:** Duplicate legacy **`How people join` / `Host approval` card** still renders at lines **785–835**, contradicting the open-plan decision! Line 1398 also still branches copy on `approval`. |
| **Plan Details & Options** | [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart) | Good · Legacy cleanup | Decluttered with AppBar gear menu (`Plan options` bottom sheet) and grouped `Participants` card. Still checks legacy `plan['join_mode'] == 'approval'` (lines 2020, 2414) for pre-existing plans. |
| **Live Chat & Pin Sharing** | [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart) | Good | Upgraded bubbles, sender avatars, inline timestamps, live status dot, always-accessible quick-reply chips, skeleton loading bubbles, coarse meetup pin sharing. Shares file with Create/Edit/Detail — should be split out. |
| **Manage Availability** | [availability.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/availability.dart) (`453` lines) | Good | Active status hero card, icon activity chips, rounded radius/budget chips, `SkeletonList` for matches. |
| **Activity / Notifications** | [notifications.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/notifications.dart) (`642` lines) | Minor polish | Inbox uses `SkeletonList`, unread count pill, relative timestamps, day headers, chevrons. **Remaining spinner:** `NotificationPrefsScreen` line 509 still uses `CircularProgressIndicator`. Line 522 label still mentions `"Join requests & approvals"`. |
| **Safety, Reports & Trusted Contacts** | [safety.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/safety.dart) (`500` lines) | Minor polish | Complete trust/report/appeal/trusted-contacts flows. **Remaining spinners:** lines 88 and 301 still use `CircularProgressIndicator` instead of `SkeletonList`. |
| **Connections** | [connections.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/connections.dart) (`268` lines) | Minor polish | **Remaining spinner:** line 55 still uses `CircularProgressIndicator` instead of `SkeletonList`. |
| **Moderation** | [moderation.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/moderation.dart) (`221` lines) | Good | Clean admin moderation tools, no spinners found. |
| **Push Notifications (FCM)** | [push_service.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/push_service.dart) (`180` lines), `supabase/functions/notify/index.ts` | External verification | Uses `getToken()` / `onTokenRefresh` with retry and masked logs. Needs real-device end-to-end verification once live DB & Cron are confirmed. |
| **Repository & Data Layer** | [repository.dart](file:///home/zaheer/Antigravity/Pokam/lib/data/repository.dart) (`1,118` lines) | Needs cleanup | Still simulates legacy `approval: true` seed plans (lines 163, 180, 225, 473, 481, 496, 693). Needs clean split between `SupabaseRepository`, `DemoRepository`, and validators. |
| **Supabase Migrations** | `supabase/migrations/` (17 files) | **Needs bug fix** | **CRITICAL:** Two files share timestamp **`20261220001400`**: `20261220001400_open_plans_and_coordinates.sql` and `20261220001400_plan_chat_sharing.sql`. Must rename one to `20261220001500` so `supabase db push` does not collide. |

---

## 2. Current Bugs & Technical Debt

### P0 — Fix First (Active Bugs / Collisions)
1. **Duplicate SQL migration timestamp `20261220001400`**
   - `supabase/migrations/20261220001400_open_plans_and_coordinates.sql`
   - `supabase/migrations/20261220001400_plan_chat_sharing.sql`
   - **Fix:** Rename `open_plans_and_coordinates.sql` to `20261220001500_open_plans_and_coordinates.sql` and update any docs referencing it.
2. **Stale `How people join` / `Host approval` card in Create Plan**
   - [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart#L785-L835) still renders the `Join directly` vs `Host approval` selector inside `CreatePlan`.
   - **Fix:** Remove that card completely and update line 1398 copy so all new plans are consistently described as **Open**.
3. **External Auth Blocker — Twilio SMS `Error 20003`**
   - `POST /auth/v1/otp` returned `sms_send_failed` / `invalid username` on Supabase project `zxclsedmflrurjqenngi`.
   - **Fix (owner action):** Update Twilio Account SID / Auth Token in **Supabase → Authentication → Providers → Phone** (or add test phone OTP numbers during dev).

### P1 — Consistency & UX Debt
4. **Remaining `CircularProgressIndicator` spinners** (replace with `SkeletonList`):
   - [notifications.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/notifications.dart#L509) (`NotificationPrefsScreen`)
   - [safety.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/safety.dart#L88) (`TrustedContactsScreen`)
   - [safety.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/safety.dart#L301) (`MyReportsScreen`)
   - [connections.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/connections.dart#L55) (`ConnectionsScreen`)
5. **Stale "approval" copy in UI & demo seed data**
   - [account.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/account.dart#L297): `"Join instant open plans or request approval"` → update to open-plan wording.
   - [discover.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/discover.dart#L652): `"Host approval"` tag for legacy closed plans → optional cleanup once all plans are open.
   - [notifications.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/notifications.dart#L522): `"Join requests & approvals"` → `"Plan join updates"`.
   - [repository.dart](file:///home/zaheer/Antigravity/Pokam/lib/data/repository.dart#L225): Remove `approval: true` from demo seed plans if approval is fully retired.
6. **Build-time placeholders**
   - `POKAM_SUPPORT_EMAIL` and `POKAM_SHARE_BASE_URL` still fall back to defaults unless passed via `--dart-define`.
7. **Android lint / JDK 17 workaround**
   - `android/build.gradle.kts` disables `lintVital*` due to AGP 9.3.1 crashing on JDK 17 (`NoSuchMethodError: List.removeLast()`). Upgrading build JDK to **JDK 21** removes the workaround.

### P2 — Structural / Maintainability
8. **Split giant monolith files**
   - [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart) (`3,516` lines) → split into `create_plan.dart`, `plan_detail.dart`, `plan_chat.dart`, `plan_dialogs.dart`.
   - [main.dart](file:///home/zaheer/Antigravity/Pokam/lib/main.dart) (`1,744` lines) → extract `my_plans_tab.dart`, `profile_tab.dart`, `settings_screen.dart`.
   - [repository.dart](file:///home/zaheer/Antigravity/Pokam/lib/data/repository.dart) (`1,118` lines) → split `demo_repository.dart`, `supabase_repository.dart`, `validators.dart`.

---

## 3. Future Features Roadmap

- **Deep links / share URLs:** Universal Links / App Links for `https://pokam.app/plan/<id>` opening directly into `PlanDetail` (or preview card for signed-out users).
- **Rich Plan Chat:** Typing indicator, unread message divider, image/sticker reactions, and message pinning for host announcements (e.g. "Gate 2 changed to Gate 4").
- **Smart Map Enhancements:** Plan marker clustering when zoomed out, "Search this area" button when panning the map, and offline tile caching.
- **Host Templates & Recurring Plans:** One-tap "Host every Friday" recurring meetups (e.g. weekly turf, weekend rides, study sprints).
- **Discover Personalization:** Rank nearby plans by shared vibes/interests, mutual connections attending, and time urgency ("Starting soon").
- **Real-time Profile Stats:** Show hosted count, joined count, and earned reliability badges directly on Profile.
- **Safety & Trust Polish:** Automated rate-limit feedback, better dispute resolution timeline inside `My reports`.

---

## 4. Phased Implementation Plan

### Phase A — Critical Fixes (✅ DONE · 2026-12-20)
- [x] Rename `20261220001400_open_plans_and_coordinates.sql` → `20261220001500_open_plans_and_coordinates.sql`.
- [x] Remove the duplicate `How people join` / `Host approval` card in [plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart) and clean up private-notes copy.
- [x] Clean stale `"approval"` wording in `account.dart` and `notifications.dart`.
- **Exit criteria:** `flutter analyze` 0 issues, `flutter test` 28/28 green, no duplicate migration timestamps, no approval UI anywhere in Create Plan.

### Phase B — Full Skeleton Loading & UI Consistency (✅ DONE · 2026-12-20)
- [x] Replace remaining `CircularProgressIndicator` in `notifications.dart`, `safety.dart`, and `connections.dart` with `SkeletonList`.
- [ ] Only inline search indicator (`location_picker.dart:171`) remains as a compact input spinner (intentional).
- **Exit criteria:** Zero full-screen spinners left anywhere in the app.

### Phase C — Codebase Modularization (Medium · 1–2 sessions)
- Split `lib/features/plans.dart` into `create_plan.dart`, `plan_detail.dart`, `plan_chat.dart`, and `plan_dialogs.dart`.
- Split `lib/main.dart` into `my_plans_tab.dart`, `profile_tab.dart`, and `settings_screen.dart`.
- Split `lib/data/repository.dart` into interface + `supabase_repository.dart` + `demo_repository.dart`.
- **Exit criteria:** No single Dart file over ~700 lines; all existing 28+ tests pass unchanged.

### Phase D — Production Hardening & Release Readiness (Medium · 1 session)
- Fix Twilio SMS credentials (`Error 20003`) and verify real phone OTP sign-in end-to-end.
- Run pending SQL migrations (`001400_plan_chat_sharing.sql`, `001500_open_plans_and_coordinates.sql`) on hosted Supabase.
- Verify real FCM push delivery (`pokam_private.device_tokens` > 0 + notification tap navigation).
- Upgrade local build toolchain to **JDK 21** and re-enable Android `lintVital*`.
- Pass real `--dart-define=POKAM_SUPPORT_EMAIL=...` and `--dart-define=POKAM_SHARE_BASE_URL=...` on release builds.
- Commit and push the uncommitted `0.5.0` working tree cleanly after review.

### Phase E — Future Social Features (Long-term)
- Deep links & public plan preview pages.
- Map marker clustering + "Search this area".
- Recurring plans / host templates.
- Rich chat (reactions, pinned host updates, unread divider).
- Profile activity stats & vibe-ranked Discover feed.
