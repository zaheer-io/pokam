# Pokam — Software Requirements Specification (MVP)

**Document Version:** 1.0  
**Date:** 12 December 2026  
**Source:** [plan.md](file:///home/zaheer/Antigravity/Pokam/requirements/plan.md) (derived from `Pokam MVP Plan.pdf`)

---

## 1. Purpose & MVP Hypothesis

Pokam enables anyone to post a small, free, spontaneous plan happening within the next 48 hours so people nearby can join and meet in person.

**Core MVP Validation Goal:**  
> *Will strangers in one city (Kakkanad, Kochi) post plans, join them, and actually show up?*

---

## 2. Target Users & Roles

| Role | Description |
| :--- | :--- |
| **Guest / Unauthenticated User** | Can complete phone OTP signup and DPDP consent (18+ only). |
| **Member (Joiner)** | Discovers nearby plans, requests/joins plans, chats with approved members, shares live status with a trusted contact, and rates/confirms attendance. |
| **Host** | Creates plans (2–8 spots, within 48h), configures join mode (`open` or `approval`) and `women_only` restriction, approves/rejects join requests, and marks attendance after the plan. |
| **Trusted Contact** | External recipient (name + phone) who receives plan details and live "I'm at the plan" status. |
| **Admin / Moderator** | Uses the Admin Panel to review reports, ban users, remove plans, and monitor basic platform stats. |

---

## 3. Functional Requirements (MVP)

### FR-1: User Onboarding & Profile
- **FR-1.1:** Users sign up and log in via **Phone OTP** (`/auth/otp/send`, `/auth/otp/verify`) using an Indian SMS provider with DLT template support (MSG91 or Firebase Auth).
- **FR-1.2:** Age verification at signup: users must be **18+ years old** (checked via `birth_year`); under-18 accounts are blocked.
- **FR-1.3:** Profile fields (`GET / PUT /me`): `name`, `photo_url` (uploaded to AWS S3 Mumbai via signed URL), `birth_year`, `gender`, `city`, and `3 interests`.
- **FR-1.4:** Users must view and accept a clear **DPDP consent screen** and privacy notice (English and Malayalam) during onboarding.
- **FR-1.5:** Users must be able to **delete their account and personal data**.

### FR-2: Plan Creation
- **FR-2.1:** Authenticated users can create a plan (`POST /plans`) with:
  - `title`
  - `category` (Kerala-first categories: turf football, chai runs, bike rides, beach evenings, temple/church/mosque festival visits, monsoon trips, study groups, indoor board games/cafes/movies/gaming)
  - `area_name` (publicly visible area, e.g., "near Edappally") and `exact_place` (hidden until approved)
  - `location` (PostGIS geographic point)
  - `starts_at` (must be within the next **48 hours**)
  - `max_spots` (hard cap: **2 to 8** people)
  - `join_mode` (`open` or `approval`)
  - `women_only` boolean toggle
- **FR-2.2:** Empty-feed creation assist: provide 3 one-tap templates (*"Chai now"*, *"Walk at the beach"*, *"Study session"*) when no plans are nearby.
- **FR-2.3:** One-tap **"I'm free for 2 hours"** mode so nearby hosts can invite available users when the feed is quiet.

### FR-3: Plan Discovery & Search
- **FR-3.1:** Nearby feed and map view (`GET /plans/nearby?lat&lng&radius&category`), powered by PostGIS `ST_DWithin` (default 5 km radius, up to 50 open plans within 48 hours, ordered by `starts_at`).
- **FR-3.2:** Filters: `category`, `time` (`now` / `today` / `tomorrow`), and `distance`.
- **FR-3.3:** Support **Malayalam + English UI** and **Manglish search** (e.g., `"chaya"`, `"kalikkan"`).
- **FR-3.4:** Feed never exposes other users' exact live locations—only approximate area/distance for plans.

### FR-4: Joining & Host Approval
- **FR-4.1:** Plan detail view (`GET /plans/{id}`) displays host profile, host `showup_score`, and `area_name`.
- **FR-4.2:** Users can join (`open`) or request to join (`approval`) via `POST /plans/{id}/join`.
- **FR-4.3:** Hosts can approve or reject join requests (`POST /plans/{id}/members/{uid}/approve`).
- **FR-4.4:** `exact_place` is returned by the API **only to approved members** (and the host).
- **FR-4.5:** When `max_spots` is reached, plan status transitions to `full`.

### FR-5: Plan Group Chat
- **FR-5.1:** Each plan has a group chat (`WS /plans/{id}/chat`, implemented via Go WebSockets or Firebase initially).
- **FR-5.2:** Chat opens to a user upon approval/join and **auto-closes 24 hours after `starts_at`**.
- **FR-5.3:** No direct messages (DMs) outside plan chats in the MVP.

### FR-6: Show-Up Check & Score
- **FR-6.1:** After a plan's start time, members/host receive a **"Who came?"** tick list (`POST /plans/{id}/attendance`) marking each member's `attended` status (`yes` / `no` / `unknown`).
- **FR-6.2:** Attendance results update each user's `showup_score`.
- **FR-6.3:** Users with low `showup_score` rank lower and require host approval.

### FR-7: Trust, Safety & Moderation
- **FR-7.1:** Users can report a user or plan (`POST /reports`) with a reason.
- **FR-7.2:** Users can block another user (`POST /blocks`).
- **FR-7.3:** Users can configure a **trusted contact** (`trusted_contacts`: name, phone) and trigger a **Live "I'm at the plan" share** sending plan details and live status.

### FR-8: Push Notifications (FCM)
Send push notifications for:
1. New join request received (to host).
2. Join request approved (to joiner).
3. Plan starting in 1 hour (reminder to host and approved members).
4. New plan near you matching your 3 interests.

### FR-9: Admin Panel
- View submitted `reports` and moderation queue.
- Ban/unban users (`is_banned`).
- Remove/hide plans (`status = hidden`).
- View basic operational stats (signups, plans per day, reports).

### FR-10: Background Cron Jobs
- A scheduled job runs every **10 minutes** to close expired plans (`starts_at` passed / completed) and close plan chats 24 hours after plan time.

---

## 4. Server-Enforced Safety & Business Rules

All rules below **must** be enforced in the Go backend API (not only in the Flutter client):

1. **18+ Only:** Under-18 signups are rejected/blocked at the API level.
2. **Daily & Active Limits:** Max **3 plans created per user per day**; max **5 active joins** per user at a time.
3. **New Account Restrictions:** Accounts under **7 days old** or with a **low `showup_score`** cannot host `women_only` plans or plans scheduled at night.
4. **Women-Only Enforcement:** API rejects join requests for `women_only` plans from users whose `gender` is not marked female.
5. **Exact Place Protection:** `exact_place` is omitted from `/plans/nearby` and `/plans/{id}` responses unless the requester is the host or an `approved` member.
6. **Auto-Moderation Thresholds:**
   - Auto-hide a plan after **3 reports**.
   - Auto-suspend a user after **5 reports**, pending admin review.
7. **Block Isolation:** Blocked users never see each other's plans or chat messages.
8. **Chat Content Filter:** Server-side filter blocks phone-number spam, abusive words, and URLs/links from new accounts.
9. **Rate Limiting:** Redis-backed rate limits on OTP requests, plan joins, and chat messages.

---

## 5. Non-Functional Requirements (NFRs)

### NFR-1: Performance & Scalability
- Geospatial nearby queries (`ST_DWithin` on PostGIS `geography`) must execute efficiently using spatial indexing.
- Initial deployment sized for Kakkanad beta (500 users, ~2,000 OTP logins/month, 20+ plans/week) on 1 small EC2/ECS + RDS small + S3, with Docker + Terraform ready to scale.

### NFR-2: Security & Privacy
- All client-server traffic over HTTPS / WSS.
- Profile photos stored in **AWS S3 (`ap-south-1` Mumbai)** via time-limited signed upload URLs.
- Personal data access logging and a documented breach response plan.

### NFR-3: Legal & Regulatory Compliance (India)
- **DPDP Act 2023 & DPDP Rules 2025:** Consent-first data collection, minimal data collection, bilingual privacy notice (English + Malayalam), right to erasure, India data residency (`ap-south-1`), breach reporting readiness.
- **IT Rules:** Published Terms of Use, appointed Grievance Officer, timely complaint response workflow.
- **TRAI DLT:** Registered sender ID and SMS OTP templates on DLT.

### NFR-4: Observability & CI/CD
- **Monitoring:** Prometheus + Grafana for latency, signups, plans per day; Sentry for error tracking.
- **CI/CD:** GitHub Actions pipeline for automated testing, building, container image push, and deployment.

---

## 6. Out of Scope for MVP (Future Phases)

- Crews (recurring groups for users who met twice)
- Plan memories (shared photo albums, "plans done" badges)
- UPI trip cost pooling (Munnar/Wayanad/Varkala)
- Local business slots (paid/featured cafe & turf slots)
- Campus mode (college email verification)
- AI-based recommendations (MVP uses rule-based distance + interests + time)
- Web app, advanced iOS polish, and paid subscriptions (Pokam Plus / Paid plans)

---

## 7. Beta Acceptance & Success Metrics

| Metric | Beta Target |
| :--- | :--- |
| Plans posted per week | **20+** |
| Join rate (plans with ≥ 1 joiner) | **60%+** |
| Show-up rate | **60%+** |
| Users joining a 2nd plan within 30 days | **30%+** |
| Reports per 100 plans | **< 2** |
| Women share of active users | **35%+** (safety signal) |
