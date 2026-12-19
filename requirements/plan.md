# Pokam — MVP Plan

> **Small, spontaneous plans with people nearby**  
> MVP plan, uniqueness ideas, challenges, and launch strategy for Kerala and India.

- **Prepared for:** Muhammed Afzar (Sanju)
- **Date:** 10 December 2026
- **Working name:** Pokam (Malayalam for "let's go"; can be changed anytime)

---

## 1. The Idea in One Line

**Anyone can post a small plan happening soon, and people nearby can join it.**

Examples:
- *"Chai at Marine Drive, 6pm, 3 spots"*
- *"Football at Kaloor turf tonight, need 2"*
- *"Fort Kochi walk Sunday morning"*
- *"DSA study session at a Kakkanad cafe"*
- *"Munnar ride this weekend, 4 bikes"*

### The Problem
- After college, or after moving to a new city for a job, it becomes hard to meet new people.
- WhatsApp groups are noisy, and Instagram event pages are mostly big paid events.
- People want to do something *today* but have no one free to go with.
- Existing apps focus on big events, curated paid dinners, or dating. Almost none are built for small, free, last-minute plans.

### Why Start in Kerala
- Large student and young IT population (Infopark Kakkanad, Technopark Trivandrum, Cyberpark Kozhikode).
- Strong hangout culture: chai spots, turf football, bike rides, beach evenings, monsoon trips.
- Many young people move between districts for jobs and studies and know few people in the new city.
- Most competitors are based in Delhi NCR, Bengaluru, and Mumbai, so Kerala is less crowded.
- Kerala Startup Mission (KSUM) offers early-stage grants and incubation (see Section 13).

---

## 2. Competitors in India

| App | What it does | Gap Pokam fills |
| :--- | :--- | :--- |
| **StepOut (Gurgaon)** | Curated dinners with strangers at a different restaurant each time | Only dining, paid, planned ahead |
| **Timeleft** | Dinners with strangers (also runs in Delhi) | Fixed weekly format, paid |
| **Meetup** | Big interest groups and events | Feels formal, large groups, weak in Kerala |
| **SyncTrip** | Create or join trips and activities in India | Trip focused, not everyday hangouts |
| **AroundU / Hoppinn** | Host events, clubs, discover events by vibe | Event and club focused, metro cities |
| **WhatsApp / Instagram** | Where plans happen today | Only reaches people you already know |

**Positioning:** Pokam is not a dinner club and not an event-ticket app. It is a **live feed of small, free plans happening near you in the next 48 hours**, starting with Kerala.

**Known industry problem:** Once strangers become friends, they move to their own WhatsApp group and stop using the app. Pokam's design has to keep giving value after the first meetup (see ideas 8, 9, and 12 in Section 3).

---

## 3. What Makes It Unique (16 Ideas)

### Core Experience
| # | Idea | Why it matters |
| :--- | :--- | :--- |
| 1 | **48-hour plans only.** Plans expire after they happen. | The feed always feels alive. No dead events. |
| 2 | **Small groups (2 to 8).** Hard cap on group size. | Less awkward, safer, easier to show up. |
| 3 | **"Happening now" map.** Live pins near you, sorted by start time. | Open the app, see what you can join in 30 minutes. |
| 4 | **One-tap "I'm free" mode.** Set yourself free for 2 hours; hosts nearby can invite you. | Works even when nobody has posted yet. |
| 5 | **Malayalam + English UI.** Manglish search works ("chaya", "kalikkan"). | Feels local. No big competitor does this. |
| 6 | **Kerala-first categories.** Turf football, chai runs, bike rides, beach evenings, temple/church/mosque festival visits, monsoon trips, study groups. | Matches real local behaviour. |

### Trust and Safety (The Real Moat)
| # | Idea | Why it matters |
| :--- | :--- | :--- |
| 7 | **Show-up score.** After each plan, members confirm who came. Flakers rank lower. | Solves the biggest pain: people who join and never come. |
| 8 | **Women-only and verified-only plans.** Host can restrict who joins. | Women's safety is the number one blocker for stranger meetups in India. |
| 9 | **Exact place hidden until approved.** Others see only the area ("near Edappally"). | Protects hosts from unwanted visitors. |
| 10 | **Live "I'm at the plan" share.** Send plan details + live status to one trusted contact. | Families trust it more, so more users can join. |

### Retention (So Users Don't Leave After Making Friends)
| # | Idea | Why it matters |
| :--- | :--- | :--- |
| 11 | **Crews.** A group that met twice can become a Crew with its own recurring plans. | Keeps the WhatsApp-group move inside the app. |
| 12 | **Self-destructing plan chat.** Chat opens on join and closes 24h after the plan. | No clutter. Crews keep a permanent chat. |
| 13 | **Campus mode.** College email verification unlocks a campus-only feed. | Fast growth inside one college at a time. |
| 14 | **Kerala trip pooling.** Split fuel/taxi costs for Munnar, Wayanad, Varkala trips (UPI split links). | Solves a real money hassle on group trips. |
| 15 | **Plan memories.** After the plan, a shared photo album and a small "plans done" badge. | Gives a reason to open the app again. |
| 16 | **Local business slots.** Cafes and turfs post free "open table" or "need 2 more players" slots. | Supply of plans on day one, plus a revenue path. |

---

## 4. MVP Scope

> **Rule:** The MVP must prove one thing: **Will strangers in one city post plans, join them, and actually show up?** Everything else waits.

### In the MVP (Must Have)
| Feature | Details |
| :--- | :--- |
| **Sign up** | Phone OTP. Name, photo, age (18+ only), gender, city, 3 interests. |
| **Create plan** | Title, category, area + exact place, date/time (within 48h), spots (2 to 8), open join or approval, women-only toggle. |
| **Discover** | List feed + map, filters: category, time (now / today / tomorrow), distance. |
| **Join** | Join or request. Host approves or rejects. Max active joins per user. |
| **Plan chat** | Simple group chat per plan. Auto-closes 24h after plan time. |
| **Show-up check** | After the plan: "Who came?" tick list. Updates show-up score. |
| **Safety** | Report, block, hide plan after N reports, share plan with a trusted contact. |
| **Notifications** | Join request, approved, plan starting in 1h, new plan near you in your interests. |
| **Admin panel** | View reports, ban users, remove plans, basic stats. |

### Not in the MVP (Later)
- Crews, photo albums, badges, UPI cost split, business slots, campus mode.
- AI recommendations (start with simple rules: distance + interests + time).
- iOS polish beyond basic, web app, paid features.

---

## 5. Main User Flows

### Host a Plan
`Open app` → `tap +` → `choose category` → `title, place, time, spots` → `choose open / approval / women-only` → `post` → `get join requests` → `approve` → `chat` → `meet` → `mark who came`

### Join a Plan
`Open app` → `see "Happening near you"` → `tap a plan` → `see host profile, show-up score, area (not exact place)` → `Join` → `approved` → `exact place unlocked + chat` → `meet` → `rate the plan`

### Nothing Near Me
`Feed is empty` → `app suggests "Be the first: post a plan" with 3 one-tap templates ("Chai now", "Walk at the beach", "Study session")` → `or switch on "I'm free for 2 hours"`

---

## 6. Tech Stack and Architecture

| Layer | Choice | Why |
| :--- | :--- | :--- |
| **Mobile app** | Flutter | One codebase for Android + iOS. Android first (most users in Kerala). |
| **Backend API** | Go (Gin or Fiber) | Fast, cheap to run, familiar stack. |
| **Database** | PostgreSQL + PostGIS | "Plans within 5 km" queries in one SQL line. |
| **Cache / limits** | Redis | Rate limits, OTP codes, online status. |
| **Realtime chat** | WebSockets in Go (or Firebase at first) | Firebase is faster to ship; move to own WebSocket later. |
| **Push** | Firebase Cloud Messaging | Free, works on Android and iOS. |
| **OTP** | MSG91 or Firebase Auth | Indian SMS provider with DLT template support. |
| **Maps** | Google Maps SDK or OpenStreetMap (MapLibre) | OSM is cheaper at scale. |
| **Storage** | AWS S3 (Mumbai region) | Profile photos. Data stays in India. |
| **Infra** | Docker, Terraform, AWS `ap-south-1` | Start on one EC2 or ECS; move to EKS only when needed. |
| **CI/CD** | GitHub Actions | Test, build, push image, deploy. |
| **Monitoring** | Prometheus + Grafana, Sentry | Errors, latency, signups, plans per day. |

### Simple Architecture
`Flutter app` → `HTTPS` → `Load balancer` → `Go API (containers)` → `PostgreSQL/PostGIS + Redis`

- Chat goes over WebSocket to the same Go service.
- Photos go to S3 through signed upload URLs.
- FCM sends push notifications.
- A small cron job closes expired plans and chats every 10 minutes.

---

## 7. Database Schema (MVP)

| Table | Main columns |
| :--- | :--- |
| `users` | `id`, `phone`, `name`, `photo_url`, `birth_year`, `gender`, `city`, `interests[]`, `showup_score`, `is_verified`, `is_banned`, `created_at` |
| `plans` | `id`, `host_id`, `title`, `category`, `area_name`, `exact_place`, `location` (PostGIS point), `starts_at`, `max_spots`, `join_mode` (`open`/`approval`), `women_only`, `status` (`open`/`full`/`done`/`cancelled`/`hidden`), `created_at` |
| `plan_members` | `plan_id`, `user_id`, `status` (`requested`/`approved`/`rejected`/`left`), `attended` (`yes`/`no`/`unknown`), `joined_at` |
| `messages` | `id`, `plan_id`, `user_id`, `text`, `created_at` |
| `reports` | `id`, `reporter_id`, `target_user_id`, `target_plan_id`, `reason`, `status`, `created_at` |
| `blocks` | `user_id`, `blocked_user_id`, `created_at` |
| `trusted_contacts` | `user_id`, `name`, `phone` |

### Key Query: Plans Near Me
```sql
SELECT * FROM plans
WHERE status = 'open'
  AND starts_at BETWEEN now() AND now() + interval '48 hours'
  AND ST_DWithin(location, ST_MakePoint(:lng, :lat)::geography, 5000)
ORDER BY starts_at
LIMIT 50;
```

---

## 8. API Endpoints (MVP)

| Method | Endpoint | Purpose |
| :--- | :--- | :--- |
| `POST` | `/auth/otp/send`, `/auth/otp/verify` | Login with phone |
| `GET` / `PUT` | `/me` | View and edit profile |
| `POST` | `/plans` | Create plan |
| `GET` | `/plans/nearby?lat&lng&radius&category` | Feed and map |
| `GET` | `/plans/{id}` | Plan detail (exact place only if approved) |
| `POST` | `/plans/{id}/join` | Join or request |
| `POST` | `/plans/{id}/members/{uid}/approve` | Host approves |
| `POST` | `/plans/{id}/attendance` | Mark who came |
| `WS` | `/plans/{id}/chat` | Live chat |
| `POST` | `/reports`, `/blocks` | Safety |

---

## 9. Safety Rules (Enforced on the Server)

All of these live in the Go API, not only in the app, so they work for every entry path (Android, iOS, web, or direct API calls):
- **18+ only:** Age checked at signup; under-18 accounts blocked.
- **Creation & join limits:** Max 3 plans created per user per day; max 5 active joins at a time.
- **New account restrictions:** New accounts (under 7 days or low show-up score) cannot host women-only plans or plans at night.
- **Women-only plans:** The API rejects join requests from users not marked female.
- **Location privacy:** Exact place returned by the API only to approved members.
- **Auto-moderation:** Auto-hide a plan after 3 reports; auto-suspend a user after 5 reports, pending admin review.
- **Blocking:** Blocked users never see each other's plans or messages.
- **Chat filtering:** Chat text filter for phone-number spam, abusive words, and links from new accounts.
- **Rate limiting:** Rate limits on OTP, joins, and messages (Redis).

---

## 10. Legal and Compliance in India

> *This is general information, not legal advice. Speak to a lawyer before launch.*

- **DPDP Act 2023 and DPDP Rules 2025:** The Rules were notified on 13 November 2025. Most duties for companies (consent, notices, security, breach reporting) apply from 13 May 2027, so build them in from day one. Penalties go up to Rs 250 crore for failing to protect data.
- **What that means for Pokam:**
  - Clear consent screen and privacy notice in English and Malayalam.
  - Collect only needed data.
  - Let users delete their account and data.
  - Keep data in India (AWS Mumbai `ap-south-1`).
  - Log access to personal data and have a breach response plan.
- **Minors:** DPDP needs verifiable parental consent for under-18 users. Simplest route: **18+ only**.
- **IT Rules:** Publish terms of use, appoint a grievance officer, and respond to complaints in time.
- **Location data:** Ask permission, use approximate location for the feed, never show other users' exact live location.
- **SMS OTP:** Register sender ID and templates on DLT (required for SMS in India).
- **Company:** Register as a private limited or LLP, get DPIIT Startup India recognition and a KSUM unique ID.

---

## 11. Challenges and How to Handle Them

| Challenge | Why it is hard | Plan |
| :--- | :--- | :--- |
| **Empty feed (cold start)** | No plans = no users = no plans | Launch in one area only (Kakkanad). Team + ambassadors post 5 to 10 real plans daily. Partner cafes and turfs post slots. |
| **Women's safety** | Main reason people avoid stranger meetups | Women-only plans, verified hosts, hidden exact place, trusted-contact share, fast report handling. |
| **No-shows** | People join and don't come | Show-up score, max active joins, reminder 1h before, low-score users need approval. |
| **Users leave after making friends** | They move to WhatsApp | Crews, recurring plans, new plans in their interests. |
| **Misuse (dating, scams, selling)** | Any stranger app attracts it | Clear rules, report flow, chat filters, ban on repeat offenders, no DMs outside plans in MVP. |
| **Social stigma in Kerala** | Meeting strangers can look suspicious to families | Brand as "plans", not "meet strangers". Public places only. Campus and office groups first. |
| **Moderation cost** | Reports need humans | Auto rules first, small admin panel, volunteer city moderators later. |
| **Money** | Free app, no revenue at start | Keep cloud cost low (one small server), apply for KSUM grant, add business slots later. |
| **Monsoon** | Outdoor plans drop June to September | Push indoor categories: board games, cafes, study, movies, gaming. |
| **Competition from big apps** | Meetup / Instagram could copy | Win on local trust, Malayalam, and Kerala-specific categories. |

---

## 12. Launch Plan

- **Phase 0 — Before building (2 weeks):**
  - Talk to 30 people in Kochi (students, IT workers, people new to the city). Ask: *"When did you last want to go out but had no one?"*
  - Run 5 plans manually through an Instagram page + WhatsApp group. If people show up, the idea works.
- **Phase 1 — Kakkanad beta (months 1 to 3):**
  - Area: Infopark Kakkanad + nearby colleges (5 km radius only).
  - Goal: 500 users, 20 plans a week, 60% show-up rate.
  - 10 campus and office ambassadors who host weekly plans.
  - Partner with 5 cafes and 2 turfs for regular slots.
- **Phase 2 — Kochi city (months 4 to 6):**
  - Open to all of Kochi. Launch Crews. Instagram reels of real plans (with consent).
- **Phase 3 — Kerala (months 7 to 12):**
  - Trivandrum (Technopark) and Kozhikode (Cyberpark). Campus mode for colleges. Trip pooling for weekend trips.
- **Phase 4 — India:**
  - Bengaluru and Chennai first (big Malayali populations who are new in the city). *"Malayalis in Bengaluru"* is a strong entry.

---

## 13. Money: Costs, Revenue, and Funding

### Rough Monthly Cost for the Beta
| Item | Approx. per month |
| :--- | :--- |
| **AWS** (1 small EC2/ECS + RDS small + S3) | Rs 3,000 to 6,000 |
| **SMS OTP** (about 2,000 logins) | Rs 500 to 1,000 |
| **Maps** (OSM/MapLibre) | Near zero; Google Maps has a free tier |
| **Domain, email, Play Store** (one-time Rs ~2,100) | Small |
| **Firebase push** | Free |

> *Prices change; check current AWS and SMS rates before you budget.*

### Revenue Ideas (After Product-Market Fit)
- **Business slots:** Cafes, turfs, and gaming zones pay to post featured plans.
- **Pokam Plus:** Host bigger plans, see who viewed your plan, unlimited joins.
- **Paid plans:** Hosts charge for workshops or trips; Pokam takes a small fee (UPI).
- **Brand plans:** Sponsored community runs, college fest tie-ups.

### Funding in Kerala
- **KSUM Idea Grant:** Up to Rs 3 lakh for idea / proof-of-concept / MVP stage, paid in milestone tranches.
- **KSUM Productization Grant:** Up to Rs 7 lakh to launch the product.
- **Later stages:** Market Acceleration and Scale-up grants (requires a startup registered with a KSUM unique ID).
- **Also check:** KSUM incubators in Kochi and Startup India Seed Fund.

---

## 14. Metrics to Track

| Metric | Beta target |
| :--- | :--- |
| **Plans posted per week** | 20+ |
| **Join rate** (plans with at least 1 joiner) | 60%+ |
| **Show-up rate** | 60%+ |
| **Users who join a 2nd plan within 30 days** | 30%+ |
| **Reports per 100 plans** | Under 2 |
| **Women share of active users** | 35%+ (safety signal) |

---

## 15. 12-Week Build Roadmap

| Weeks | Work |
| :--- | :--- |
| **1 to 2** | Figma screens, DB schema, Go project setup, Terraform for AWS, GitHub Actions pipeline. |
| **3 to 4** | Phone OTP login, profile, create plan, nearby feed (PostGIS). |
| **5 to 6** | Join / approve flow, map view, push notifications. |
| **7 to 8** | Plan chat (WebSocket or Firebase), auto-close job, show-up check. |
| **9** | Safety: report, block, limits, women-only checks, trusted-contact share. |
| **10** | Admin panel, Prometheus/Grafana, Sentry, privacy policy + terms. |
| **11** | Closed beta with 50 people in Kakkanad. Fix bugs. |
| **12** | Play Store release, ambassador launch, apply for KSUM Idea Grant. |

---

## 16. Next Steps This Week

- [ ] Pick the final name and check the domain + Play Store name.
- [ ] Talk to 10 people in Kochi about the idea.
- [ ] Run 2 manual plans with friends through Instagram/WhatsApp.
- [ ] Start the Go repo: `users` + `plans` tables + `/plans/nearby` endpoint.
