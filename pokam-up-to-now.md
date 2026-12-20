# Pokam — Complete Knowledge Transfer (`pokam-up-to-now.md`)

> **Last updated:** 2026-12-20
> **App version:** `0.6.0+6` (Android package `com.pokam.pokam`)
> **Repo:** `https://github.com/zaheer-io/pokam` (`main`) · HEAD `24788dd` + uncommitted `0.5.0`/`0.6.0` working-tree updates
> **Checks:** `flutter analyze` → **0 issues** · `flutter test` → **31/31 passed** · Release APK (`60.2MB`) built & installed on `TECNO LJ8k` (`1426931599032802`, Android 16 / API 36)

---

## 1. Product Overview

**Pokam** ("let's go" in Malayalam) is a **location-first, spontaneous social meetup app** focused on Kochi / Kerala urban life (chai runs, turf football, study sprints, rides, beach hangouts, indoor games, festivals, monsoon walks).

- **Bilingual:** Every user-facing string uses `tr(context, en, ml)` for **English / Malayalam**. 
- **Privacy-first:**
  - Discovery coordinates are rounded to 2 decimal places (`coarseCoordinate()`, ~1.1 km).
  - Exact meeting spot and private instructions unlock **only after joining**.
  - Public share previews never expose exact venue or participant lists.
- **Frictionless participation (current direction):**
  - Plans are **open by default** (join instantly until group size is reached — **no host approval barrier**).
  - **No blanket 18+ gate** on onboarding; app is open with safety/reporting/blocking/moderation tools built in.
- **Dual Repository Architecture:**
  - `SupabaseRepository`: live backend (PostgreSQL + PostGIS + Auth + Realtime + Storage + Edge Functions).
  - `DemoRepository`: fully interactive local in-memory mode (used by tests & offline previews).

---

## 2. Tech Stack & Dependencies

From [pubspec.yaml](file:///home/zaheer/Antigravity/Pokam/pubspec.yaml):
- **SDK:** Dart `^3.13.0`, Flutter (`material_ui: ^1.14.0`, `cupertino_ui: ^1.1.8`)
- **Backend:** `supabase_flutter: ^2.18.3` (hosted project ref `zxclsedmflrurjqenngi`, AWS Ireland `eu-west-1`, public config in `config/supabase-dev.json`)
- **Push:** `firebase_core: ^5.3.0`, `firebase_messaging: ^17.2.0` + Google Services Gradle plugin `4.4.4`
- **Location & HTTP:** `geolocator: ^14.2.0`, `http: ^1.6.0` (Photon geocoding API + curated local Kochi/Kerala fallback)
- **Media / Storage / Links:** `image_picker: ^1.2.4`, `shared_preferences: ^2.5.6`, `url_launcher: ^6.3.3`, `intl: ^0.20.3`
- **Assets:** `assets/images/kochi-chai.webp`, `assets/fonts/RedHatDisplay-ExtraBold.otf` (`Red Hat Display`, weight 800)

> **Security:** Never commit or log `google-services.json`, `android/app/google-services.json`, `GoogleService-Info.plist`, or `*firebase-adminsdk*.json` / `*service-account*.json`. All are gitignored.

---

## 3. UI Design System & Tokens

Defined in [lib/core/ui.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/ui.dart):

| Token | Hex | Usage |
|---|---|---|
| `canvas` (background) | `#F7F7EF` | Warm off-white app background |
| `green` | `#174B39` | Primary brand accent, sent chat bubbles, hero banners |
| `lime` | `#DDF09D` | Highlight chips, active pills, Create FAB icon, Profile hero |
| `mint` | `#E8F3E8` (approx) | Subtle tinted cards, unread activity tint, pinned location card |
| `lilac` | Soft neutral tint | Empty states, secondary icon tiles |
| `ink` | `#172E26` | Primary dark text |
| `muted` | `#52635B` | Secondary captions, metadata |
| `line` | `#E2E6DD` | Borders, dividers, skeleton base |
| `danger` | `#A72C2C` | Destructive actions, errors, cancellations |

### Reusable UI Components (`lib/core/ui.dart`)
- `Brand` — Pokam wordmark
- `SecondaryAppBar` — consistent secondary header with back button fallback
- `Content` — responsive centered scrollable page container
- `Panel` — standard rounded white/tinted card container
- `ScreenIntro` — consistent header block with icon tile, title, subtitle
- `IconTile` — rounded square icon badge with configurable `tone`, `size`, and `color`
- `PlanCard` (`lib/features/discover.dart`) — redesigned card with category pill, time urgency badge (`In 45m` / `In 2h` in green/lime if `< 2h`), distance, `formatShortArea()` location, host mini-badge (initial avatar + first name + `score%` / `New`), capacity readout + thin 3px progress bar, cost tag, crisp `1px` `line` border & ripple
- `PokamChip` — shared unified chip component (selected: `lime` fill + `1.5px` `green` border + `ink` text; unselected: `white` fill + `1px` `line` border)
- `formatShortArea(String raw)` — strips trailing `, Kerala, India` / `, India` for clean card display
- `PhotoBanner` — hero banner on Discover using `assets/images/kochi-chai.webp`
- **`SkeletonBox`, `SkeletonList`, `SkeletonHome`** — animated pulse skeleton loaders (used across startup, Activity, Chat, Availability, Notification Prefs, Safety, Connections)

### Navigation Architecture (5-tab Bottom Bar in [lib/main.dart](file:///home/zaheer/Antigravity/Pokam/lib/main.dart))
1. **Discover** (`index 0`) — Home feed, map/list, filters
2. **My plans** (`index 1`) — Next Up hero + All / Upcoming / Hosted / Pending / Invites / Past tabs
3. **Create** (`index 2`) — Modal action button (dark rounded square with lime `+`), opens 4-step `CreatePlan` wizard
4. **Activity** (`index 3`) — Grouped notifications inbox with unread badge count on the nav bar
5. **Profile** (`index 4`) — User hero card, vibes, Preferences, Community & safety, Settings gear icon

`PopScope` returns to Discover (`index 0`) before exiting the app.

---

## 4. Complete Screen & Feature Inventory

### A. Auth & Onboarding ([lib/features/account.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/account.dart))
- **Phone OTP verification (`PhoneVerification`):** Normalizes Indian 10-digit numbers to `+91...` or requires E.164 (`+[1-9][0-9]{7,14}`). Handles resend cooldown (60s), rate limits, expired codes. Demo code: `123456`.
- **Login highlights card:** 3 concise highlights explaining open plans, private exact meeting spot until joining, and community safety.
- **3-step Onboarding (`ProfileEditor` when `profile == null`):**
  1. `About you` — optional profile photo (`<= 4 MiB`), name, optional gender
  2. `Your area` — map picker (`LocationPickerScreen`) + city/area text
  3. `Pick your vibes` — choose exactly **3 interests** from `chai, turf, study, ride, beach, indoor, festival, monsoon`
- **No 18+ restriction:** `birth_year` is optional/removed from onboarding UI and `validateProfile()` accepts any user with name, city, and 3 interests.
- **Edit Profile mode:** Pre-populates existing `location` coordinates & display name from profile.

### B. Discover ([lib/features/discover.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/discover.dart))
- **Hero banner (`PhotoBanner`):** Shows current free-now status + button to open `SmartAvailabilityScreen`.
- **Live Free Now bar:** When availability is active, shows a slim forest-green bar (`You're live for Xh Ym · View matching plans`) right below the banner.
- **Search bar:** Live keyword filtering across title, area, description, and category labels.
- **Category chips:** Horizontal scrollable filter (`All` + 8 categories).
- **Filters bottom sheet:** `When` (`Any`, `Now`, `Today`, `Tomorrow`), `Distance` (`1, 3, 5, 10 km`), `Free only`, `Women only`, with `Reset` and `Show results`.
- **Map / List toggle:** Switches between `PlanCard` list and interactive `AreaMap` with plan pins.
- **Nearby fallback (`widerPlans`):** If nothing matches the active radius, displays up to 6 available plans beyond the radius with exact distances instead of a blank screen.
- **Empty discovery origin prompt:** Prompts user to set their discovery area via `LocationPickerScreen` if `user_location` is missing.
- **Quiet-area suggestions:** One-tap template chips (`chai`, `beach`, `study`) to start a new plan.

### C. Location Picker & Interactive Map ([lib/core/area_map.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/area_map.dart), [lib/features/location_picker.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/location_picker.dart), [lib/core/location_service.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/location_service.dart))
- **Interactive `AreaMap`:**
  - 1-finger pan + **smooth 2-finger pinch-to-zoom** (zoom levels `3–18`) + `− / +` buttons.
  - **Map style switcher pill:**
    - `Standard` — OpenStreetMap (`tile.openstreetmap.org`)
    - `Light` — Carto Voyager (`basemaps.cartocdn.com/rastertiles/voyager`)
    - `Dark` — Carto Dark (`basemaps.cartocdn.com/dark_all`)
  - Dynamic OSM / CARTO attribution link.
- **Search & Geocoding (`LocationService`):**
  - Photon API (`https://photon.komoot.io`) biased to Kochi with `User-Agent` header + in-memory cache.
  - **Curated local Kochi/Kerala fallback list** (28+ landmarks including **Palarivattom**, **Palarivattom Metro**, Kakkanad, Infopark, Edappally, Lulu Mall, Kaloor, Marine Drive, Fort Kochi, Vyttila, Panampilly Nagar, Aluva, Trivandrum Technopark, Kozhikode Beach, Bengaluru MG Road).
  - Search threshold: 2 chars, 300 ms debounce.
  - `resolvePin()` always returns a readable place name (e.g. `Near Palarivattom, Kochi`) instead of raw coordinates.
- **GPS detection:** Uses `geolocator` with explicit error handling for disabled service, denied permission, settings redirect, or unavailable fix.
- **Persistence:** `save_location` saves coarse `lat`/`lng`, `city`, `locality`, `state`, `country` and immediately updates local `home['user_location']` alongside `refresh()`.

### D. Create / Edit Plan — 4-Step Wizard ([lib/features/plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart))
1. **Step 0 (`Choose an activity`):** Balanced **2-column (`4 × 2`) category grid** + **“Make it anything you want”** card wrapping title & optional description so users never feel restricted to the 8 preset vibes.
2. **Step 1 (`Set time and place`):**
   - **When card:** Dynamic `upcomingTimePresets()` (`In 15m`, `In 30m`, `In 1 hr`, `Tonight 7 PM`, `Tonight 9 PM`, `Tomorrow 9 AM`, `Tomorrow 6 PM`, filtering out past slots), **`−15m` / `+15m`** fine-tune buttons, **`Pick exact`** date/time picker, and `PokamChip` duration pills (`15m`, `30m`, `45m`, `1h`, `2h`, `3h`).
   - **Where card:** Prominent map-pin picker row (defaults to user area / Kochi at zoom `12–13`, turns mint when pinned), `Public area` field (everyone sees), `Exact meeting spot` field (joined members only).
   - No 7-day / late-night advance scheduling restriction.
3. **Step 2 (`Set the group size`):**
   - **Primary decision:** `How many can join?` — one-tap `PokamChip` presets (`4`, `6`, `10`, `Unlimited`) + custom `− / +` stepper (`min..500`).
   - **Stale `Host approval` card removed** — all newly created plans default to `'plan_type': 'open'` and `'join_mode': 'open'`.
   - **Simplified `More options (optional)` card:** Only keeps **Minimum to go ahead** (when capped), **Who can join** (`Everyone` / `Women only` via `PokamChip`), and **Private meetup notes (optional)** (when enabled). Unnecessary `Visibility`, `Estimated cost`, and `Activity level` dropdowns removed (auto-defaulted).
4. **Step 3 (`Preview & publish`):** `Step X/4` progress indicator, public preview vs private member-only details card, double-tap protection, sends `lat`/`lng` on both `create` and `edit_plan`.

### E. Plan Details, Host Trust & Invite Card ([lib/features/plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart))
- **AppBar:** `Share` button (opens screenshot-friendly forest-green/lime **Invite Card** with one-tap **`Copy invite text`** formatted for WhatsApp/Instagram DMs) + **Gear icon (`Icons.settings_outlined`)** opening `Plan options` bottom sheet.
- **Host Trust & Social Proof:** Tappable Host row (initial avatar, name, `score% show-up` / `New` badge) opening **Member Quick-Sheet** (`openMemberSheet`), plus overlapping **Participant Avatar Stack** (`+N more going`, first names/initials only).
- **Gear Menu actions (role-based):**
  - Host: `Edit or reschedule`, `Mark plan completed`, `Invite someone who's free`, `Show check-in code`, `Repeat similar plan`, `Open SMS draft`, `Need help?`, `Cancel plan` (destructive).
  - Approved member: `I'm running late`, `Check in with code`, `Open SMS draft`, `Need help?`, `Withdraw from plan`, `Report plan`/`host`, `Block host`.
  - Visitor/pending: `Withdraw from plan` (if pending), `Report plan`/`host`, `Block host`.
- **Clean inline screen:** Single header card + single info card + contextual status banners (cancelled, completed, pending, reconfirm, attendance verified, below minimum) + **1 primary CTA** (`Join plan` / `Join waitlist` / `Open plan chat`, or `Feedback` + `Who came?` when ended) + **1 grouped Participants card** for hosts.

### F. Live Plan Chat ([lib/features/plans.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/plans.dart))
- **Realtime:** Subscribes to `public.pokam_chat_updates` filtered by `plan_id` via Supabase Realtime, plus 8-second authorization poll so removals/blocks revoke access cleanly.
- **UI:**
  - Live header indicator dot (`Live · Group chat` / `Connecting` / `Chat closed`) + auto-close timestamp (`starts_at + 24h`).
  - Skeleton chat bubbles while loading.
  - Asymmetric rounded chat bubbles (`green` sent / white received, 76% max width), sender initial avatars, inline timestamps, per-message report flag.
  - Always-visible quick-reply chips (`Hey everyone!`, `On my way!`, `5 min away`, `I'm here`).
  - Rounded composer with send button (`Enter` submits).
- **Private meetup pin sharing:** `send_chat_pin` / `remove_chat_pin` (coarse approximate pin, opens external OSM link, confirmation dialog warning against home addresses).

### G. My Plans ([lib/main.dart](file:///home/zaheer/Antigravity/Pokam/lib/main.dart))
- **Next Up hero card:** Highlights the user's next upcoming hosted or approved plan (`NEXT UP · HOSTING` / `GOING`) with icon, `planTime()`, area, and tap-to-open.
- **Filter chips with counts:** `All`, `Upcoming`, `Hosted`, `Pending`, `Invites`, `Past`.
- **Cancellation notices:** Styled danger-tinted cards for host-cancelled plans.
- **Contextual empty states:** Tab-specific copy + CTA (`Explore nearby` or `Create a plan`).

### H. Manage Availability ([lib/features/availability.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/availability.dart))
- **Hero status card:** Green active banner with pulsing-style dot + expiry time when live.
- **Chip-based controls:** Duration (`1, 2, 4 hr`), icon-bearing activity chips, distance chips (`1, 3, 5, 10, 25 km`), budget chips (`Free`, `Under ₹100`, `₹100–300`, `Any`), language chips (`English`, `മലയാളം`), `Allow hosts to invite me` switch.
- **Compatible plans list:** Uses `SkeletonList` while loading; shows matching plans with distance and tap-to-open.

### I. Activity / Notifications ([lib/features/notifications.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/notifications.dart))
- **Inbox (`NotificationsInbox`):** Day-grouped (`TODAY`, `YESTERDAY`, `EARLIER`), unread count pill in header, `Mark all read`, relative timestamps (`Just now`, `5m ago`, `2h ago`, `3d ago`), unread dot + mint tint, optimistic read marking with rollback on error, chevrons on plan-linked items, `SkeletonList` loading.
- **Preferences (`NotificationPrefsScreen`):** Toggles for plan join updates, invites, 30-min reminders, chat alerts, changes/cancellations, nearby opt-in, quiet hours (`22:00–07:00`). Uses `SkeletonList` loading.

### J. Profile, Settings & Safety ([lib/main.dart](file:///home/zaheer/Antigravity/Pokam/lib/main.dart), [lib/features/safety.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/safety.dart), [lib/features/connections.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/connections.dart), [lib/features/moderation.dart](file:///home/zaheer/Antigravity/Pokam/lib/features/moderation.dart))
- **Profile hero card:** Lime panel with ringed avatar, name, location pill (`Flexible` to prevent overflow), show-up score badge (`New member` / `X% show-up`), full-width `Edit profile` button.
- **Your vibes:** Icon-bearing interest pill chips.
- **Preferences card:** Discovery area (shows saved name), Language toggle (`English` ↔ `മലയാളം`), Notifications settings.
- **Community & safety card:** Single unified `Trusted contacts` (max 5, E.164 validation), `My reports` (severity + appeals), `Mutual connections`, `Privacy and community rules`, `Moderation` (admin only), `Support & grievance`.
- **Settings screen:** Phone linking/verification, discovery area, language, notifications, Sign out (revokes FCM token first), Delete account and data.
- All list loading states use `SkeletonList`.

### K. Push Notifications (FCM) ([lib/core/push_service.dart](file:///home/zaheer/Antigravity/Pokam/lib/core/push_service.dart), `supabase/functions/notify/index.ts`)
- Uses **`getToken()` and `onTokenRefresh`** (NOT `register()`/`onRegistered`, which are disabled by default on Android in `firebase_messaging 17.2.0` and return FIDs instead of FCM tokens).
- Tracks `_registeredUserId`, retries once on failure, logs masked diagnostics with `[PokamPush]`, revokes token on sign-out.
- Edge Function `notify` uses `FCM_SERVICE_ACCOUNT_JSON` (Google OAuth 2.0 JWT → cached access token) + `NOTIFY_DISPATCH_SECRET` to send FCM HTTP v1 pushes, respecting quiet hours and prefs.

---

## 5. Backend Architecture & Migrations

All mutations and reads route through a single security-definer RPC entrypoint: **`public.pokam(action text, data jsonb)`** (with chained wrapper functions in `pokam_private`).

### Migrations (`supabase/migrations/`) — 17 files in exact order
| # | File | Purpose |
|---|---|---|
| 1 | `20261218000100_pokam.sql` | Core schema (`profiles`, `plans`, `members`, `invites`, `messages`, `contacts`, `blocks`, `reports`), PostGIS, core RPCs |
| 2 | `20261218000200_pokam_avatar_bucket.sql` | Private avatar storage bucket & RLS |
| 3 | `20261219000100_eligibility_and_lifecycle.sql` | Early eligibility & plan lifecycle |
| 4 | `20261219000200_plan_lifecycle_edit_remove.sql` | `edit_plan`, `remove_member`, `reconfirm`, `overlap_warning` |
| 5 | `20261219000300_notifications_and_outbox.sql` | Notification outbox, prefs, quiet hours, `device_tokens` |
| 6 | `20261219000400_trust_moderation_safety.sql` | Severity scoring, `trusted_contacts`, `my_reports`, appeals |
| 7 | `20261219000500_ops_and_cron_schedule.sql` | Ops health & Cron scheduling hooks |
| 8 | `20261219000600_rich_plan_details.sql` | Description, cost, duration, activity level |
| 9 | `20261219000700_waitlist_and_my_plans.sql` | Waitlist, `running_late`, My plans metadata |
| 10 | `20261219000800_open_closed_flexible_plans.sql` | Flexible capacity (`2–500`/unlimited), `complete_plan`, `save_location` |
| 11 | `20261220000900_smart_availability_matching.sql` | `set_availability`, `availability_matches` |
| 12 | `20261220001000_checkin_and_sharing.sql` | Check-in codes, disputes, `public_plan_preview` |
| 13 | `20261220001100_feedback_and_connections.sql` | Post-plan feedback & mutual connections |
| 14 | `20261220001200_location_discovery.sql` | Location-based discovery (fixed stray `.`, added missing columns, **restored `'user_location'` in `pokam_private.home`**) |
| 15 | `20261220001300_everyone_and_save_location_fix.sql` | Self-contained `save_location`, removed 18+ requirement (`birth_year` nullable), **injects `'user_location'` directly into `home` RPC response** |
| 16 | `20261220001400_plan_chat_sharing.sql` | Private coarse meetup pin sharing in chat (`send_chat_pin`, `remove_chat_pin`) |
| 17 | `20261220001500_open_plans_and_coordinates.sql` | **Renamed from `001400` to fix duplicate timestamp.** Forces new plans to `join_mode = 'open'` / `plan_type = 'open'`, persists PostGIS `location` on both `create` and `edit_plan` |

---

## 6. Key Developer Commands

```bash
# Static analysis & widget/unit tests
flutter analyze && flutter test

# Build release APK (note: lintVital* disabled in android/build.gradle.kts for JDK 17)
flutter build apk --release

# Install onto connected Android device (TECNO LJ8k)
flutter install --release -d 1426931599032802

# Optional release defines
flutter build apk --release \
  --dart-define=POKAM_SUPPORT_EMAIL=support@pokam.app \
  --dart-define=POKAM_SHARE_BASE_URL=https://pokam.app/plan
```

---

## 7. Known Issues & Remaining Owner Actions

| Area | Details | Owner / Next Action |
|---|---|---|
| **Pending Hosted SQL** | `20261220001400_plan_chat_sharing.sql` & `20261220001500_open_plans_and_coordinates.sql` | Run in Supabase SQL Editor (in order) |
| **Twilio SMS (`Error 20003`)** | `POST /auth/v1/otp` fails with `sms_send_failed` / invalid username | Update Twilio credentials in **Supabase → Auth → Providers → Phone** (or add test phone OTP numbers) |
| **Supabase MCP Plugin OAuth** | Returns `Unrecognized client_id` (`65e3e5c5-fdae-4e9d-91fd-848e862baa69`) | Plugin-side OAuth issue; use SQL Editor or local `supabase` CLI |
| **Android JDK 17 Workaround** | `android/build.gradle.kts` disables `lintVital*` due to AGP 9.3.1 bug on JDK 17 | Upgrade build JDK to **JDK 21** and re-enable lint |
| **Uncommitted Working Tree** | Contains `0.5.0` phone-OTP/location work + `0.6.0` UI/skeleton/chat/open-plan polish | Review and commit cleanly to `main` |
| **Codebase Size** | `plans.dart` (`~3.4k` lines), `main.dart` (`~1.7k`), `repository.dart` (`~1.1k`) | See **Phase C** in [audit-and-roadmap.md](file:///home/zaheer/Antigravity/Pokam/audit-and-roadmap.md) |

---

## 8. Related Documentation

- [audit-and-roadmap.md](file:///home/zaheer/Antigravity/Pokam/audit-and-roadmap.md) — full audit, bug list, and Phases A–E roadmap (Phases A & B complete)
- [imp-need.md](file:///home/zaheer/Antigravity/Pokam/imp-need.md) — chronological implementation log & owner actions from earlier phases
- [POKAM.md](file:///home/zaheer/Antigravity/Pokam/POKAM.md) & [README.md](file:///home/zaheer/Antigravity/Pokam/README.md) — original project docs
- [RELEASE_CHECKLIST.md](file:///home/zaheer/Antigravity/Pokam/RELEASE_CHECKLIST.md) — release checklist
