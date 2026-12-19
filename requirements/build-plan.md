# Pokam — Step-by-Step Phased Build Plan

**Document Version:** 1.0  
**Date:** 15 December 2026  
**Source:** [plan.md](file:///home/zaheer/Antigravity/Pokam/requirements/plan.md) | [requirements.md](file:///home/zaheer/Antigravity/Pokam/requirements/requirements.md) | [design-concept.md](file:///home/zaheer/Antigravity/Pokam/requirements/design-concept.md)

> **Build Strategy:** Start with the **Flutter mobile application first** (using a clean repository interface + local mock data) so all user flows, bilingual UI, and safety states can be validated immediately, then build the **Go + PostgreSQL/PostGIS + Redis** backend, wire them together, and deploy to **AWS `ap-south-1` (Mumbai)** for the Kakkanad beta.

---

## Phase 1: Flutter Mobile Application (Frontend First)

**Goal:** Build the complete, clickable Flutter app (Android-first + iOS) against mock/in-memory repositories so UX and flows are testable before backend integration.

### Step 1.1 — Project Bootstrap & Architecture
- Initialize the Flutter project (`pokam_app`) at the workspace root or `mobile/` directory.
- Set up clean feature-first folder structure:
  - `lib/core/` (theme, localization, router, constants, widgets)
  - `lib/data/` (repository interfaces + mock implementations for Phase 1)
  - `lib/features/` (`auth`, `discover`, `plan_create`, `plan_detail`, `chat`, `attendance`, `safety`, `profile`)
- Configure **English + Malayalam** localization (`l10n`) and base theme/typography.
- **Exit Criteria:** App boots cleanly on Android emulator/device with navigation shell (`Discover`, `Create +`, `My Plans`, `Profile`).

### Step 1.2 — Onboarding, DPDP Consent & 18+ Age Gate
- **Phone OTP UI:** Phone number input + 6-digit OTP verification screen.
- **DPDP Consent Screen:** Clear bilingual (English/Malayalam) consent & privacy notice explaining minimal data collection and India data residency.
- **Age Gate (18+):** `birth_year` selector with client-side validation blocking under-18 signups.
- **Profile Setup:** Name, profile photo picker, gender, city (default Kochi/Kakkanad), and **3 interest chips**.
- **Exit Criteria:** New user can complete mock OTP → consent → 18+ check → profile setup and land on Discover.

### Step 1.3 — Discover Feed, "Happening Now" Map & Empty-Feed Rescue
- **List Feed:** Plan cards displaying title, Kerala-first category icon, start time (within 48h), spots (`2/4 joined`), `area_name` only, host `showup_score`, and `Women-Only` badge.
- **"Happening Now" Map:** OpenStreetMap (**MapLibre**) view showing live approximate pins sorted by start time.
- **Filters & Manglish Search:** Filter by `category`, `time` (`now` / `today` / `tomorrow`), `distance`, and search supporting Manglish keywords (`"chaya"`, `"kalikkan"`).
- **Empty-Feed Rescue:** When no plans match nearby, display 3 one-tap templates (*"Chai now"*, *"Walk at the beach"*, *"Study session"*) and a toggle for **"I'm free for 2 hours"**.
- **Exit Criteria:** Users can toggle List/Map, filter/search plans, and trigger empty-state templates.

### Step 1.4 — Plan Creation Flow
- Build the `+` Create Plan form with:
  - `title`
  - Kerala-first `category` selector (turf football, chai runs, bike rides, beach evenings, festival visits, monsoon trips, study groups, indoor board games/cafes/movies/gaming)
  - `area_name` (public) + `exact_place` (private until approved) + map pin (`location`)
  - `starts_at` picker constrained to the **next 48 hours**
  - `max_spots` slider/stepper constrained to **2 to 8**
  - `join_mode` (`open` / `approval`) and `women_only` toggle
- **Exit Criteria:** Host can create a mock plan and see it immediately in the Discover feed.

### Step 1.5 — Plan Detail, Two-State Privacy & Join/Approval Flow
- **Pre-Approval View:** Shows host profile, `showup_score`, member count, and `area_name` (**never** `exact_place`).
- **Join / Request Action:** Join immediately (`open`) or submit request (`approval`).
- **Host Approval View:** Host sees pending requests and can Approve/Reject.
- **Post-Approval View:** Unlocks `exact_place`, enables **Plan Chat**, and surfaces **"I'm at the plan" Live Share**.
- **Exit Criteria:** `exact_place` remains hidden until the mock member state is `approved`.

### Step 1.6 — Plan Chat & Post-Plan "Who Came?" Check
- **Plan Chat UI:** Real-time message list + composer with a visible banner showing **chat auto-closes 24h after plan time**.
- **Post-Plan Attendance Check:** `"Who came?"` tick list (`Yes` / `No`) for approved members + plan rating prompt.
- **Exit Criteria:** Approved members can send messages in mock chat and submit attendance ticks.

### Step 1.7 — Safety, Trusted Contact & Account Controls
- **Report & Block:** Report modal (plan/user + reason) and Block user confirmation.
- **Trusted Contact Setup:** Add 1 trusted contact (`name`, `phone`) and trigger **"I'm at the plan"** share.
- **Profile & Privacy:** View `showup_score`, edit profile/interests, and **Delete Account & Data** flow.
- **Exit Criteria:** All MVP screens and user flows work end-to-end with mock data.

---

## Phase 2: Backend Foundation, Database & Core APIs (Go + PostGIS + Redis)

**Goal:** Stand up the Go API service, PostgreSQL/PostGIS schema, Redis cache, and core Auth + Plan endpoints.

### Step 2.1 — Go Service & Local Dev Stack
- Initialize Go module (`backend/`) using **Gin** or **Fiber**.
- Set up `Dockerfile` and `docker-compose.yml` for local **PostgreSQL + PostGIS** and **Redis**.
- Add structured logging, config management, `/health` endpoint, and CORS/HTTPS-ready middleware.

### Step 2.2 — Database Schema & Spatial Indexes
- Create SQL migrations for all 7 MVP tables:
  - `users`, `plans`, `plan_members`, `messages`, `reports`, `blocks`, `trusted_contacts`
- Add PostGIS `geography(Point, 4326)` column and GIST spatial index on `plans.location`.

### Step 2.3 — Auth, OTP & Profile Endpoints
- Implement `POST /auth/otp/send` and `POST /auth/otp/verify` (MSG91 / Firebase Auth + Redis OTP storage & rate limits).
- Implement `GET /me`, `PUT /me`, and `DELETE /me` (DPDP right to erasure).
- Enforce **18+ age check** (`birth_year`) at signup; block under-18 accounts.
- Implement AWS S3 (`ap-south-1`) signed upload URL endpoint for profile photos.

### Step 2.4 — Plan Creation & PostGIS Nearby Endpoints
- Implement `POST /plans` (validating 48h window and 2–8 `max_spots`).
- Implement `GET /plans/nearby?lat&lng&radius&category` using `ST_DWithin` (default 5 km, limit 50, ordered by `starts_at`).
- Implement `GET /plans/{id}` with **server-side redaction** of `exact_place` unless requester is host or `approved` member.

---

## Phase 3: Core Interactions, Realtime Chat & Notifications

**Goal:** Enable joining, host approvals, live WebSocket chat, attendance scoring, push notifications, and auto-expiry.

### Step 3.1 — Join, Approval & Attendance APIs
- Implement `POST /plans/{id}/join` and `POST /plans/{id}/members/{uid}/approve` (transitioning plan `status` to `full` when `max_spots` is reached).
- Implement `POST /plans/{id}/attendance` to record `attended` (`yes`/`no`) and recalculate `users.showup_score`.

### Step 3.2 — Realtime Plan Chat
- Implement `WS /plans/{id}/chat` in Go WebSockets (or Firebase initially), persisting messages to `messages`.
- Reject chat connections/messages from unapproved users or after `starts_at + 24 hours`.

### Step 3.3 — Push Notifications (FCM) & 10-Minute Cron Job
- Integrate **Firebase Cloud Messaging** for:
  1. Join request received
  2. Join request approved
  3. Plan starting in 1 hour
  4. New nearby plan matching user's 3 interests
- Implement **10-minute cron job** to close expired plans and auto-close chats 24h after `starts_at`.

---

## Phase 4: Server-Enforced Safety Rules & Moderation

**Goal:** Enforce every safety rule in the Go API so no client can bypass them.

### Step 4.1 — Limits & Eligibility Checks
- Max **3 plans created per user per day**; max **5 active joins** at a time.
- Accounts **< 7 days old** or with **low `showup_score`** cannot host `women_only` or night plans.
- Reject join requests for `women_only` plans if user `gender` is not female.

### Step 4.2 — Reports, Blocks & Auto-Moderation
- Implement `POST /reports` and `POST /blocks`.
- Filter out all plans and chat messages between blocked users.
- **Auto-hide** plan after **3 reports** (`status = hidden`); **auto-suspend** user after **5 reports** pending admin review.

### Step 4.3 — Chat Filter & Redis Rate Limits
- Add server-side chat text filter blocking phone-number spam, abusive words, and links from new accounts.
- Enforce Redis rate limits on OTP requests, joins, and chat messages.

---

## Phase 5: Flutter ↔ Go API Integration

**Goal:** Swap out Phase 1 mock repositories for live API and WebSocket clients.

### Step 5.1 — API & WebSocket Client Wiring
- Implement HTTP client (with JWT/token refresh) and WebSocket client in Flutter `lib/data/`.
- Connect S3 signed URL photo upload and FCM device token registration.

### Step 5.2 — End-to-End Integration Testing
- Verify all 3 core user flows (Host, Join, Empty-feed) against the live Go + PostGIS + Redis stack.
- Verify server-enforced safety errors (under-18, >3 plans/day, >5 joins, women-only rejection, hidden `exact_place`) render cleanly in the UI.

---

## Phase 6: Admin Panel, Observability & AWS Deployment (`ap-south-1`)

**Goal:** Prepare production infrastructure, moderation tooling, monitoring, and legal compliance.

### Step 6.1 — Admin Panel & Observability
- Build minimal Admin Panel to view reports, ban users, remove plans, and inspect basic stats.
- Set up **Prometheus + Grafana** (latency, signups, plans/day) and **Sentry** (error tracking).

### Step 6.2 — Terraform, CI/CD & AWS Mumbai (`ap-south-1`)
- Write **Terraform** configs for 1 small EC2/ECS + RDS PostgreSQL/PostGIS small + S3 (`ap-south-1`) + HTTPS Load Balancer.
- Configure **GitHub Actions** pipeline (test, build, push image, deploy).
- Publish **DPDP-compliant Privacy Policy (English & Malayalam)**, **Terms of Use**, and **Grievance Officer** details.

---

## Phase 7: Closed Beta & Kakkanad Launch

**Goal:** Validate the core MVP hypothesis in Kakkanad, Kochi.

### Step 7.1 — Closed Beta (50 Users)
- Run closed beta in Kakkanad (Infopark + nearby colleges, 5 km radius).
- Fix bugs, tune PostGIS/notifications, and validate safety workflows.

### Step 7.2 — Play Store Release & Ambassador Launch
- Release on Google Play Store.
- Onboard 10 campus/office ambassadors, 5 cafes, and 2 turfs.
- Track beta targets: **20+ plans/week**, **60%+ join rate**, **60%+ show-up rate**, **< 2 reports/100 plans**, **35%+ women active share**.
- Apply for **KSUM Idea Grant**.
