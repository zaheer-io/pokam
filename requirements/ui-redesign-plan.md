# Pokam — UI Redesign Step-by-Step Phased Implementation Plan

**Source brief:** [Pokam-UI-Redesign.md](../Pokam-UI-Redesign.md)  
**Target:** Flutter Android & iOS (preserving brand arrow, lowercase `pokam` wordmark, `#F7F7EF` cream, `#174B39` forest green, `#DDF09D` lime, EN/ML localization, and Supabase backend security).  
**Rule:** Implement one reviewable phase at a time. Start with the **navigation/Back defect & performance baseline** before visual polish. Never break existing auth, RLS, venue redaction, or `POKAM_DEMO` isolation.

---

## Current Codebase Audit (Gaps Found vs. `Pokam-UI-Redesign.md`)

| Priority | Gap in Current Codebase | Affected Files |
| :--- | :--- | :--- |
| **P0** | No shared secondary header guaranteeing an explicit Back arrow / safe Discover fallback when launched from a cold notification or empty stack. | `lib/core/ui.dart`, `lib/features/plans.dart`, `lib/features/notifications.dart`, `lib/features/safety.dart`, `lib/features/connections.dart` |
| **P0** | Discover `AppBar` still shows a hardcoded `"Kakkanad, Kochi"` label AND a duplicate bell icon even though **Activity** is already in the bottom bar. | `lib/main.dart`, `lib/features/discover.dart` |
| **P0** | `CreatePlan` is one long continuous form with an embedded `AreaMap` and no step-by-step wizard or dirty-exit draft protection. | `lib/features/plans.dart` |
| **P1** | Discover's first viewport spends heavy vertical space on `HeroBanner` + controls before the first plan card. | `lib/features/discover.dart` |
| **P1** | `PlanDetail` embeds the tappable `PlanCard` inside its own detail view and renders a flat stack of 6+ similar outlined buttons. | `lib/features/plans.dart` |
| **P1** | Profile lists trusted contacts **twice** (legacy single `contact` tile + new `trusted_contacts` list). | `lib/main.dart`, `lib/features/safety.dart` |
| **P1** | `RefreshIndicator` / list inset spacing can show a partial white circle below headers at rest. | `lib/features/discover.dart`, `lib/main.dart`, `lib/features/plans.dart` |
| **P1** | Empty chat lacks first-message prompts; `PlanCard` says `"Closed Plan"` instead of `"Approval required"` when requests are open. | `lib/features/discover.dart`, `lib/features/plans.dart` |
| **P2** | Typography hierarchy, 48×48 touch targets, skeleton loaders, and grouped Profile sections need standardization. | `lib/core/ui.dart`, `lib/main.dart`, `lib/features/*` |

---

## Phase 1 (P0) — Design Tokens, Shared Secondary Header, Back Navigation & Bottom Bar

**Goal:** Fix every P0 navigation/Back defect, remove duplicate header/tab chrome, establish shared tokens, and lock in a performance baseline.

### Steps
1. **Baseline & Regression Tests:**
   - Capture current timing baseline on device (`flutter run --profile`) and record initial screenshots for Discover, Create, PlanDetail, Chat, Activity, and Profile.
   - Add widget tests in `test/` for: direct `PlanDetail` with no parent stack (Back arrow returns to Discover), secondary tab Android Back returning to Discover, and duplicate-tap guards.
2. **Design Tokens (`lib/core/ui.dart`):**
   - Align color tokens (`#F7F7EF` canvas, `#FFFFFF` card, `#E2E6DD` divider, `#172E26` ink, `#52635B` secondary, `#174B39` forest, `#DDF09D` lime, `#A72C2C` error).
   - Add shared type scale (Screen title `24/30`, Section `19/25`, Card `17/23`, Body `16/23`, Metadata `14/20` with Malayalam line-height headroom).
   - Enforce minimum **48×48** touch targets, card radius `18`, input radius `14`, pill chips.
3. **Shared `SecondaryAppBar` (`lib/core/ui.dart`):**
   - Explicit Back arrow (or Close for modals) with accessible tooltip/label.
   - Deterministic `onBack` handler: dismiss keyboard/overlay → dirty check → pop if possible → safe root replacement to Discover if stack is empty (prevents missing arrows on cold notification launches!).
   - Wrap Android system Back (`PopScope`) to follow the exact same decision order.
4. **Bottom Navigation & Root Headers (`lib/main.dart`):**
   - Fixed white bottom bar (`68px + safe inset`, thin top divider): **Discover · My plans · (+) Create · Activity · Profile** with lime selected pill, contained forest-green circular `+`, and unread badge on Activity.
   - Keep `IndexedStack` scroll offsets, search, and filters intact; repeated tap on active root scrolls to top.
   - **Remove duplicate bell icon** from `AppBar` (Activity tab is the single inbox).
   - Only Discover displays the `pokam` wordmark + dynamic area switcher; other tabs get one compact title.
   - Hide bottom bar on details, chat, editors, place search, and onboarding.
5. **Fix stuck `RefreshIndicator` white circle:**
   - Audit `RefreshIndicator` placement inside `Content` / `Scaffold` bodies so no indicator peeks below headers at rest.

**Exit Criteria:** Every entry route in `Pokam-UI-Redesign.md` §2 table passes Back/arrow tests; zero duplicate bells; `flutter analyze` & `flutter test` pass.

---

## Phase 2 (P0/P1) — Discover First-Viewport, Filters Sheet & Origin-Aware Location

**Goal:** Show a useful plan immediately on a `360×800` phone, unify area origin across list/map/distance, and make location picking Uber/Airbnb-smooth.

### Steps
1. **Compact Discover Header (`lib/features/discover.dart`):**
   - Move large `HeroBanner` artwork to first-use onboarding & empty feed.
   - Target top-to-bottom layout: `pokam + Area switcher ▾` → `Search plans or areas` → compact `Free for 2 hours? [Set]` row → category chips → `Nearby plans · Filters (N) · Map` → active filter summary (`Today · 5 km from Kakkanad · Clear`) → **first plan card visible without scrolling**.
2. **Filter Bottom Sheet (`lib/features/discover.dart`):**
   - Move date/time, radius, Free-only, and Women-only filters into a modal sheet with **Reset** and **Show results** (apply on confirm only).
   - Show active filter count badge `Filters (N)` and clear summary strip.
3. **Reusable Plan Card Labels (`lib/features/discover.dart`):**
   - Replace `"Closed Plan"` with **`"Approval required"`** when requests are open; reserve `"Closed"` for unavailable plans.
   - Format attendance clearly (`2 of 4 joined` or `2 joined · Unlimited`), cost basis, approximate distance (hidden when origin is unknown — never silently fake Kakkanad distance!).
4. **Origin-Aware Location & Map (`lib/core/location_service.dart`, `lib/features/location_picker.dart`, `lib/core/area_map.dart`):**
   - Keep separate state for account area, temporary discovery origin, public plan area, and private meeting point.
   - Dedicated full-screen map picker with fixed center pin, recenter button, debounced search (`350ms`, cancel stale responses), address preview, and **Confirm place**.
   - Map & list share one result set; panning only refreshes on **"Search this area"**; keep `© OpenStreetMap contributors` attribution and non-map accessibility fallback.

**Exit Criteria:** First plan card visible on `360×800` at default text size; changing origin updates cards, filters, distance, and map together; offline/empty/error states clearly separated.

---

## Phase 3 (P0) — 4-Step Create Plan Wizard & Draft Persistence

**Goal:** Replace the long continuous `CreatePlan` form with a fast, 4-step wizard with draft preservation and duplicate-submit protection.

### Steps
1. **Refactor `CreatePlan` (`lib/features/plans.dart`) into 4 Steps:**
   - **Step 1 — What:** Category chips, title (`80` chars), optional description (`400` chars), editable templates.
   - **Step 2 — When & Where:** Date, start time, duration (shown once + computed end time), public area, and button opening the dedicated `LocationPickerScreen` (no cramped embedded map inside the scrolling form!).
   - **Step 3 — Who Can Join:** **Join instantly** vs. **Request approval** cards (unlocked/locked icons), independent Visibility (`Public`/`Unlisted`) & Eligibility (`Everyone`/`Women only`/`Adults`/`Youth`), large-target Min/Max counters (Unlimited hides Max), cost/activity level/instructions collapsed under Advanced with summary.
   - **Step 4 — Review & Publish:** Exact public card preview + separate member-only venue preview, each with an `Edit` link returning to review.
2. **Draft Safety & Idempotency:**
   - Preserve input across picker cancellations, rotation, and failed submits.
   - Dirty exit prompts **Save draft / Discard / Keep editing**.
   - Guard Publish against double-taps and timeouts (reconcile before retry).
   - On success, replace wizard with hosted `PlanDetail` returning cleanly to `My plans → Hosted`.
3. **Edit Published Plan:**
   - Preload existing values, show attendee-impact note for material changes, prevent lowering capacity below confirmed members.

**Exit Criteria:** All 4 steps navigable with Back/Next; no embedded map clutter; draft survives place-picker round-trip; double-tap cannot create duplicate plans.

---

## Phase 4 (P1) — My Plans, Plan Detail Redesign & Chat Polish

**Goal:** Eliminate repeated cards/buttons, surface clear membership-specific actions, and make empty chats inviting.

### Steps
1. **My Plans (`lib/main.dart`):**
   - Highlight the next upcoming commitment at top.
   - Scrollable filter chips with counts: **Upcoming · Hosted · Pending · Invites · Past · All**.
   - Distinguish requests *you sent* from requests *needing host approval*.
   - Useful empty states linking to Discover or Create.
2. **Plan Detail (`lib/features/plans.dart`):**
   - Header: `SecondaryAppBar` (Back, Share, More).
   - Replace repeated tappable `PlanCard` with a dedicated summary header (real title, date + duration, public area, attendance, cost, host, description, rules).
   - Single **membership-specific bottom action bar** matching §7 table (`Join` / `Request to join` / `Pending · Withdraw` / `Open chat · Check in` / `Review requests (N) · Manage` / `Cancelled` / `Completed`).
   - Keep **Help** and **Report** immediately accessible.
3. **Plan Chat (`lib/features/plans.dart`):**
   - Header with Back, title, member count, safety menu.
   - Explicit closure date/time (`starts_at + 24 hours`).
   - Empty state with first-message suggestions & selectable quick greetings (e.g., *"On my way!"*, *"At the entrance"*).
   - Pending / sent / failed / retry indicators on messages, composer cleanly above keyboard & gesture bar, paginated history, deduplicated optimistic + Realtime messages.

**Exit Criteria:** No repeated navigable card inside `PlanDetail`; single primary action per state; empty chat has selectable starters; keyboard never hides composer.

---

## Phase 5 (P1/P2) — Activity, Profile Consolidation, Onboarding Polish & Localization

**Goal:** Remove duplicated Profile entries, group settings cleanly, polish Activity inbox, and audit Malayalam at large text sizes.

### Steps
1. **Activity Tab (`lib/features/notifications.dart`):**
   - Group notifications by day (**Today / Yesterday / Earlier**).
   - Timestamp, accessible unread indicator, plan title, and next action.
   - Roll back optimistic read state if server update fails; disable **Mark all read** when unread count is `0`.
2. **Profile Consolidation (`lib/main.dart`, `lib/features/safety.dart`):**
   - Top section: Avatar, display name, locality, **Edit**, interests, honest show-up score context (never show `0%` for new members with insufficient history!).
   - **Remove duplicate trusted-contact row** — keep one unified **Trusted contacts** list with a full-width, keyboard-safe add/edit sheet (persistent `Name`, `Country code`, `Phone number` labels — fix truncated phone hint!).
   - Group rows into 3 clear sections: **Community & safety** (Connections, Trusted contacts, My reports, Rules) · **Preferences** (Location, Language, Notifications) · **Account** (Phone/Email, Recovery, Sign out, Delete account).
3. **Onboarding & Localization (`lib/features/account.dart`):**
   - Ensure native splash → Flutter wordmark has no white flash.
   - Add two-page skippable intro with EN/ML switch (`"Find company for the next two hours"`, `"Choose who joins"`).
   - Full-width persistent labels and Malayalam line-height/truncation QA at `100%–200%` text scaling.
   - *(Note: Phone OTP migration remains behind a flag and preserves existing email/password login & recovery until SMS DLT/provider is configured.)*

**Exit Criteria:** Zero duplicate rows in Profile; no truncated phone hints; Malayalam legible at `200%` text scale on `320/360/390/430px` widths.

---

## Phase 6 (P1/P2) — Performance Profiling, Accessibility & Release Sign-Off

**Goal:** Measure and fix any real frame drops/lag on device and verify every acceptance item from `Pokam-UI-Redesign.md` §9–§10.

### Steps
1. Run `flutter run --profile -d DEVICE_ID` on physical Android (and lower-end device if available).
2. Measure: cold launch (10 runs), tab switching (20 cycles), scrolling 100 cards, Create/type/map transitions, chat burst/reconnect.
3. Optimize only where DevTools evidence points (lazy builders, stable keys, sized avatar decoding, single chat subscription per active room, coalesced refreshes).
4. Target `<1%` over-budget frames (`<16.7ms` at 60Hz, `<8.3ms` at 120Hz) and `<100ms` visible tap feedback.
5. Run final checklist: `flutter analyze`, `flutter test`, `flutter build apk --release`, TalkBack/VoiceOver, reduced motion, slow/offline states, and unauthorized vs. authorized privacy verification.

---

## Recommended Next Step

Start **UI Redesign Phase 1** (`lib/core/ui.dart`, `lib/main.dart`, Back navigation regression tests, removing the duplicate bell icon, and fixing `RefreshIndicator` rest artifacts). Let me know when you'd like me to begin!
