# Pokam — Design Concept (Product, UX & System Architecture)

**Document Version:** 1.0  
**Date:** 12 December 2026  
**Source:** [plan.md](file:///home/zaheer/Antigravity/Pokam/requirements/plan.md) & [requirements.md](file:///home/zaheer/Antigravity/Pokam/requirements/requirements.md)

---

## 1. Product Design Philosophy

- **Brand Framing:** Position Pokam around *"small, spontaneous plans"* in **public places**, not *"meeting strangers"* or dating—reducing social stigma in Kerala for both users and their families.
- **Ephemeral by Design:** Every plan lives within a **48-hour window** and auto-expires, ensuring the feed always feels alive with zero dead events.
- **Intimate Group Size:** Hard cap of **2 to 8 people** makes showing up less intimidating than large meetups.
- **Local-First Identity:** Bilingual **Malayalam + English UI** with **Manglish search** (`"chaya"`, `"kalikkan"`) and Kerala-specific categories (turf football, chai runs, bike rides, beach evenings, monsoon indoor hangouts).

---

## 2. Information Architecture & User Flows

### Primary Navigation
1. **Discover (Home):** Toggle between **List Feed** and **"Happening Now" Map** (live pins sorted by start time).
2. **Create (`+`):** Quick plan creation sheet with category, area + exact place, time (within 48h), spots (2–8), join mode, and women-only toggle.
3. **My Plans & Chats:** Active joined/hosted plans, pending approval requests, and self-destructing plan chats.
4. **Profile & Safety:** Interests (3), `showup_score`, verification badge, trusted contact setup, and account/privacy controls.

### Core UX Flows

```mermaid
flowchart LR
    A["Open App"] --> B{"Plans Nearby?"}
    B -- Yes --> C["Browse List / Map (5 km)"]
    C --> D["Tap Plan: Host, Score, Area"]
    D --> E["Join / Request"]
    E --> F{"Approved?"}
    F -- Yes --> G["Unlock Exact Place + Plan Chat"]
    G --> H["Meet + Live Share to Trusted Contact"]
    H --> I["Post-Plan: Who Came?"]
    B -- No --> J["Empty State: 3 One-Tap Templates"]
    J --> K["Post Plan OR Toggle 'I'm Free (2h)'"]
```

---

## 3. Screen-by-Screen Concept

### 3.1 Onboarding & DPDP Consent
- **Phone OTP Login:** Minimal friction, DLT-compliant SMS OTP.
- **Consent & Age Gate:** Bilingual (English/Malayalam) privacy summary explaining minimal data collection and India data residency, plus `birth_year` check enforcing **18+ only**.
- **Profile Setup:** Name, photo, gender, city, and **3 interests** used to power nearby interest notifications.

### 3.2 Discover Feed & "Happening Now" Map
- **Filter Bar:** Category chips (Chai, Turf, Study, Ride, Beach, Indoor), Time (`Now`, `Today`, `Tomorrow`), and Distance.
- **Plan Card:** Shows title, category icon, start time, spots left (e.g., `2/4 joined`), approximate `area_name` (e.g., *"Near Edappally"*), host's `showup_score`, and `Women-Only` badge if applicable.
- **Empty-Feed Rescue:** Displays 3 one-tap templates (*"Chai now"*, *"Walk at the beach"*, *"Study session"*) and a toggle for **"I'm free for 2 hours"** so supply never stalls.

### 3.3 Plan Detail (Two-State Privacy Design)
- **Pre-Approval State:** Displays `area_name` only. `exact_place` is masked/omitted by the API. Shows host profile, `showup_score`, and current member count.
- **Post-Approval State:** Unlocks `exact_place`, opens **Plan Chat**, and surfaces the **"I'm at the plan" Live Share** button to notify the user's trusted contact.

### 3.4 Plan Chat & Auto-Expiry
- Lightweight group chat scoped strictly to the plan.
- Server-side filter prevents phone-number spam, abusive language, and links from new accounts.
- Visual countdown/notice indicating chat **auto-closes 24 hours after plan start time** to keep the inbox clutter-free.

### 3.5 Post-Plan "Who Came?" Check
- Triggered after plan completion: simple tick list of approved members (`Yes` / `No`).
- Feeds directly into each member's `showup_score` to reward reliable attendees and flag/restrict flakers.

---

## 4. System Architecture Concept

### High-Level Architecture

```mermaid
flowchart TB
    App["Flutter Mobile App (Android First + iOS)"] -->|HTTPS / WSS| LB["Load Balancer"]
    LB --> API["Go API Service (Gin / Fiber in Docker)"]
    API --> PG["PostgreSQL + PostGIS (ap-south-1)"]
    API --> Redis["Redis (OTP, Rate Limits, Online Status)"]
    API -->|Signed Upload URLs| S3["AWS S3 (Mumbai ap-south-1)"]
    API --> FCM["Firebase Cloud Messaging (Push)"]
    API --> SMS["MSG91 / Firebase Auth (DLT OTP)"]
    Cron["10-Min Cron Job"] -->|Close Expired Plans & Chats| PG
    API --> Obs["Prometheus + Grafana + Sentry"]
```

### Key Architectural Decisions
1. **Single Go Service for API + WebSockets:** Keeps MVP infrastructure simple and inexpensive (1 small EC2/ECS + RDS small), with an option to use Firebase for chat initially if faster to ship.
2. **PostGIS Geospatial Engine:** Uses `ST_DWithin(location, ST_MakePoint(:lng, :lat)::geography, 5000)` to query open plans within 5 km in a single indexed SQL query.
3. **Server-Side Safety Boundary:** All limits (3 plans/day, 5 active joins, women-only gender check, 7-day new-account night/women-only restriction, auto-hide at 3 reports, auto-suspend at 5 reports, `exact_place` redaction) are enforced in the Go API layer.
4. **India Data Residency:** All database records and S3 profile photos reside in **AWS `ap-south-1` (Mumbai)** to align with DPDP Act 2023 / Rules 2025.
5. **Map Cost Control:** OpenStreetMap (**MapLibre**) preferred over Google Maps SDK at scale to keep beta costs near zero.

---

## 5. Data Model & API Surface Summary

- **Core Tables:** `users`, `plans`, `plan_members`, `messages`, `reports`, `blocks`, `trusted_contacts`.
- **Core Endpoints:**
  - Auth & Profile: `/auth/otp/send`, `/auth/otp/verify`, `/me`
  - Plans: `/plans`, `/plans/nearby`, `/plans/{id}`, `/plans/{id}/join`, `/plans/{id}/members/{uid}/approve`, `/plans/{id}/attendance`
  - Realtime & Safety: `WS /plans/{id}/chat`, `/reports`, `/blocks`

---

## 6. Phased Rollout Alignment

- **Phase 0 (2 weeks):** Manual validation in Kochi (30 interviews + 5 manual Instagram/WhatsApp plans).
- **Phase 1 (Months 1–3):** Kakkanad beta (5 km radius around Infopark + nearby colleges, 10 ambassadors, 5 cafes, 2 turfs).
- **Phase 2–4:** Expand to Kochi city → Trivandrum & Kozhikode → Bengaluru & Chennai.
