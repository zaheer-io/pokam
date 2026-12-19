# POKAM — Implementation and Product Improvement Prompt

**Project:** Pokam (പോകാം)  
**Target market:** Kakkanad / Infopark, Kochi, Kerala, India  
**Platform:** Flutter for Android and iOS  
**Backend:** Supabase Auth, PostgreSQL/PostGIS, RPCs, Realtime and Edge Functions  
**Baseline:** `POKAM.md`, dated 19 December 2026  
**Purpose:** A master implementation brief for Codex, Antigravity or another coding agent.

---

## 1. Role and objective

Act as a senior Flutter engineer, Supabase/PostgreSQL engineer, product designer, QA engineer and privacy-conscious architect. Improve the existing Pokam application incrementally rather than rebuilding it.

Pokam enables adults to find people nearby who are available to do something together today or tomorrow. It is an activity-first, real-world meetup application, not a dating app, entertainment feed or generic messaging service.

Core product positioning:

> Free now? Pokam.

The application should make it easy to discover an activity, join a small group, meet safely in a public place and optionally reconnect after the meetup.

Optimize for completed, positive real-world meetups, not screen time, scrolling or raw download counts.

### Non-negotiable product principles

- Preserve the existing Pokam brand, green-and-lime visual identity, and English/Malayalam localization.
- Preserve the lightweight, local, short-notice experience. Keep the existing 48-hour plan window as the default.
- Prioritize activity discovery over browsing people. Do not add swipe-based dating or public appearance ratings.
- Keep the core create/join flows free. Never paywall reporting, blocking, basic account safety or essential notifications.
- Protect exact venues, contact information and member locations.
- Use a minimal Flutter interface with accessible typography, clear states, and responsive layouts.
- Prefer existing dependencies and infrastructure where sufficient. Do not migrate providers or add expensive services unnecessarily.
- Do not use competitor assets, branding, text or proprietary interface designs. Use competitor behaviors only as inspiration for original solutions.

## 2. Instructions for the implementation agent

### First inspect, then implement

1. Read `POKAM.md`, `README.md`, any repository-specific `AGENTS.md` or other project instructions, Flutter source, configuration, localization files, database migrations, RPC definitions, RLS policies, Edge Functions and existing tests.
2. Inspect the working tree and preserve existing changes. Do not overwrite unrelated work.
3. Build a gap report listing each requirement as implemented, partial, missing, blocked or deferred. The baseline describes documented behavior, not verified source code; do not duplicate features already implemented.
4. Identify relevant files and database tables, and propose a phased implementation plan with prerequisites, dependencies and risks.
5. Implement one logical phase at a time. Start with P0 production blockers and the required security foundations before expanding the product.
6. Use additive, versioned database migrations. Make schema and API changes backward-compatible where feasible. Do not reset hosted databases or remove existing user records.
7. Write or extend automated tests and document both the normal and failure paths. Run available checks for every phase.
8. Update `POKAM.md` and `README.md` to reflect actual behavior and setup, not aspirational features.
9. Report modifications, remaining issues, test results, and deployment steps. Never describe an untested or mocked feature as production-ready.

### Boundaries

- Do not deploy migrations to production, rotate/reveal secrets, create paid resources, delete data, publish the mobile apps, or modify live authentication settings without explicit authorization. Prepare changes and provide instructions when credentials or owner actions are required.
- Do not request or expose service-role keys, SMTP credentials, FCM service account keys, Tigris keys or other secrets in Flutter or the repository.
- Never work around RLS using an exposed privileged credential.
- Use synthetic fixtures in development and keep demo data explicitly separated from live data.
- If a requirement depends on an external account or service configuration, implement the supported integration and document the missing setup. Do not fake successful delivery.
- Make reasonable reversible product defaults configurable; surface policy questions that require the owner's approval, especially safety, data retention and eligibility policies.

## 3. Existing implementation to preserve

The supplied feature guide documents the following capabilities. Verify them against the repository before changing anything.

| Area | Documented current behavior |
| --- | --- |
| Startup | Native green-and-lime arrow splash, Flutter wordmark, preferences and Supabase initialization. |
| Authentication | Email/password signup/login, recovery request, saved session, explicit demo mode via `--dart-define=POKAM_DEMO=true`. |
| Onboarding | Adult confirmation, birth year, name, gender, city, three interests, optional profile image, bilingual consent. Server validates age/profile. |
| Discover | Time-ordered cards, approximate map pins, search including aliases such as chaya, category/time/distance filters, fixed Kakkanad center. |
| Empty feed | Chai/beach-walk/study templates, availability for two hours, host invitations. |
| Create | Title, category, public area, private meeting point, approximate map pin, start within 48 hours, 2–8 participants including host, open/approval joining, women-only option, final review. |
| Membership | Open join or approval request, host accepts/declines up to capacity, exact venue and chat unlocked for approved members. |
| My Plans | Hosted plans, membership, invitations and request status. |
| Communication | Plan-specific group messaging; Realtime signals and authorized refresh; closes 24 hours after start. |
| Attendance | Members record attendance after plan start, rate plans, contribute to show-up score. |
| Safety | Trusted contact SMS draft, plan/host reports, blocking a host, moderator review/hide/suspend/restore. |
| Account | Profile/interest edits, language, trusted contact, sign-out, account deletion. |
| Storage | Private `pokam-avatars` bucket, authenticated account Edge Function, JPEG/PNG/WebP up to 4 MiB, 15-minute signed URLs, user-specific paths. |
| Tigris | Implemented optional provider; previous credentials failed with `SignatureDoesNotMatch`. Existing provider tracked per avatar. |
| Database | PostgreSQL/PostGIS, RLS, authenticated RPCs, venue redaction and server-side capacity/eligibility constraints. |
| Limits | Three hosted plans per day; five active joined plans; restrictions for new/low-score hosts; server chat filtering and throttling. |
| Moderation | Three pending reports may hide a plan, five may suspend a host; moderator role validated server-side. |
| Deployment | Supabase in Ireland, publishable key in app, email auto-confirmation, custom SMTP pending; cleanup job needs scheduling; signing, stores, device push and continuous live location pending. |

Do not silently remove these capabilities or weaken their protections. Improvements may revise defaults and policy rules when explicitly documented and tested.

## 4. Competitor benchmark and differentiation

The following publicly described product behaviors were considered during the review (December 2026). They are references, not instructions to copy designs; market availability and features may change.

| Competitor | Useful behavior to study | Pokam's response |
| --- | --- | --- |
| [Vybe](https://www.vybeapp.in/) | Short-notice plans, map, phone verification, host approval, private venues, trust scores, safety tools, curated event discovery. | Strengthen verification and safety, availability matching and Kerala-specific experiences. |
| [PlusOne](https://www.plusone.today/) | Kochi-focused same-night groups and curated locations, as marketed on its site. Active community size is unverified. | Focus on day-to-day accessible activities, Malayalam and reliable community hosts. |
| [SyncTrip](https://synctrip.in/) | User plans, sports, movies, maps, group chats, scan-based attendance confirmation, rewards and clubs. | Add attendance evidence, shareability and repeat participation without creating a complex reward economy initially. |
| [Meet5](https://www.meet5.com/) | Small social groups and interest-based activity discovery. | Make quick, nearby activity creation and joining effortless. |
| [Timeleft](https://timeleft.com/) | Interest/personality/language matching, curated venues, late-arrival handling, feedback and post-event connections. | Implement simple availability matching, public venues, late notifications and mutual connections before any sophisticated matching. |
| [Meetup](https://www.meetup.com/) | Event capacity, waitlists, reminders, groups and photo albums; presence in Kochi. | Implement full meetup lifecycle, waitlist and notifications; defer large communities and photo albums. |
| [Playo](https://playo.co/) | Sports partners, activity organization and venue discovery. | Offer casual sports and beginner-friendly plans without building venue booking initially. |

### Competitive advantage

1. Fast, activity-first plans for the next 48 hours.
2. An improved **I'm Free Now** experience that finds compatible opportunities rather than forcing users to create plans manually.
3. Strong local vocabulary, bilingual UX and familiar affordable activities.
4. Attendance reliability, public meetup venues and privacy-conscious design.
5. Local community density before geographic expansion.
6. Consensual repeat connections rather than unrestricted stranger messaging.

## 5. Priority roadmap

| Priority | Scope |
| --- | --- |
| P0 — Production and safety | Account verification, SMTP/recovery, push notifications, meetup lifecycle, abuse prevention, moderation, privacy/RLS testing, monitoring, cleanup scheduling, release readiness. |
| P1 — Core competitive features | Dynamic search area, improved availability matching, plan details, separate waitlist, reminders/reconfirmation, attendance verification, plan sharing/deep links, trusted-contact improvements. |
| P2 — Retention and community | Mutual connections, personalized discovery, curated venues, recurring templates, improved host reliability, community launch tools. |
| P3 — Optional future features | Meetup albums, richer venue and event partnerships, optional paid experiences, advanced matching or consent-based time-limited live location. |

Complete and validate P0 before a public launch. P1 features can be delivered in incremental releases. Do not treat P2 or P3 as launch blockers.

---

## 6. P0 — Production, authentication and safety

### 6.1 Authentication and onboarding

- Configure verified email signup and password reset using Supabase Auth and a custom SMTP provider.
- Test confirmation/recovery deep links on Android and iOS, including expired tokens, invalid links and existing sessions.
- Replace auto-confirmation in production only after delivery is tested and an existing-account transition is approved. Do not silently lock out existing members.
- Implement appropriate signup/login/reset rate limiting, CAPTCHA or anti-bot protection if warranted, and non-enumerating error messages.
- Support optional phone verification initially; evaluate requiring it before hosting, with accessible alternatives and clear explanations. A verified phone is not proof of age, gender or real-world identity.
- Make the minimum-age check server-authoritative. Address birth-year ambiguity around a user's 18th birthday using a privacy-minimizing eligibility method. Do not publicly reveal full birth dates or legal documents.
- Keep women-only eligibility rules server-side and transparently documented. Explain self-declared eligibility honestly; never mark an identity as verified without evidence. Review privacy and inclusion before selecting an identity-verification provider.
- Retain minimal onboarding fields, clear consent, profile previews, editable interests and the ability to delete an account.
- Offer optional display name, language preferences, and a short bio where useful. Avoid unnecessary sensitive data.
- Add a privacy notice, terms/community guidelines, support and account-deletion entry points.

**Acceptance:** A live new user can register, verify email, sign in, reset a forgotten password, complete adult onboarding and delete their account. Unverified or otherwise ineligible users cannot bypass server-enforced restrictions through direct API calls. Demo behavior remains opt-in.

### 6.2 Full plan lifecycle

Review the current models before selecting names. Introduce or complete the state machine for plans and memberships. A suggested conceptual model:

- Plan: draft (optional local) → published → in progress → completed.
- Other terminal/exception states: cancelled, expired/unfilled, hidden/moderated.
- Membership: invited, requested, waitlisted, confirmed, declined, withdrawn/cancelled, removed, attended, no-show (attendance outcome may be separate).
- Maintain consistent behavior for both open-join and approval-required plans.
- Add leave/withdraw, host cancellation, edit/reschedule, host removal with reason, and minimum participant handling.
- Show clear cancellation and attendance rules before joining.
- For material time or venue changes after people have joined, notify attendees and allow withdrawal/reconfirmation. Do not silently move a plan.
- Use authoritative UTC/server timestamps, display local time clearly (India default: Asia/Kolkata) and handle expired plans.
- Avoid overlapping confirmed plans, or clearly warn when the product policy permits them.
- Preserve the current hosting/joining limits unless intentionally changed; make limits configurable on the server.
- Use atomic capacity checks/transactions to prevent oversubscription, including host approval, invitation acceptance, and waitlist promotion.
- Ensure repeated requests, retries, taps and job executions are idempotent.

**Acceptance:** The last remaining spot cannot be assigned to two users. Confirmed members receive relevant changes. Leaving frees capacity according to policy. Cancelled or closed plans cannot be joined. No unauthorized user can modify plan state.

### 6.3 Native push notifications and in-app inbox

Use Firebase Cloud Messaging (FCM) for Android and appropriate FCM/APNs configuration for iOS.

- Register, refresh and retire device tokens; support multiple devices and revoke or detach tokens at sign-out/account deletion.
- Store tokens privately; send notifications using a trusted backend only.
- Offer permission prompts with context, per-category preferences, quiet hours and an opt-out.
- Create an in-app notifications inbox with read/unread state and safe navigation.
- Support app foreground, background, and terminated-state delivery and deep linking.
- Use deduplication keys, retries, invalid-token cleanup and reliable event/outbox processing where suitable.
- Do not include exact meeting points, private message text, contact data or precise locations on lock-screen pushes by default.
- Cap notification frequency; avoid unnecessary alerts and invitation spam.
- Treat provider acceptance as distinct from actual device delivery or user acknowledgment.

Required events:

| Event | Example |
| --- | --- |
| Nearby relevant plan (opt-in) | A chai meetup is starting nearby. |
| Join request | Someone wants to join your plan. |
| Approval/decline | Your request was updated. |
| Invitation | Someone invited you to a meetup. |
| Reminders | Your plan starts in 30 minutes. |
| Message | A new message in your plan chat. |
| Plan change/cancellation | Your meetup details have changed. |
| Waitlist opening | A spot is now available. |
| Availability match | A matching activity is available. |
| After-meetup feedback | How did your meetup go? |

Tune reminder timing to short-notice events: for example 30 minutes before start, plus a configurable earlier reminder for plans far enough away. Skip stale reminders instead of sending after the event.

**Acceptance:** Two actual devices can receive authorized notification events and navigate to the correct accessible screen. If delivery is unavailable, in-app state remains accurate. No secrets are embedded in mobile builds.

### 6.4 Trust, moderation and reporting

- Extend reporting and blocking to any participant, host, profile, plan, message or later uploaded media.
- Provide structured report categories: harassment, threats/safety, spam/scam, impersonation, inappropriate content, no-show (not normally a safety report), other. Accept optional context without demanding evidence.
- Ensure immediate user-level protection when blocking; prevent blocked people from reappearing through invitations, recommendations, chat, or other discovery paths as appropriate.
- Prevent repeated duplicate reports for the same incident; rate-limit abuse and record an audit trail.
- Replace simplistic count-only punitive actions with risk/severity-based triage and human review. Support reversible temporary hiding/restriction for urgent or credible risks. Do not permanently penalize a user solely because multiple accounts reported them.
- Show the moderator queue prioritized by severity, status and age; include minimum necessary context and aggregated counts without leaking the reporting user's identity to the accused.
- Log moderator actions, reason, timestamp and acting moderator. Limit moderator privileges.
- Add user-facing report status where appropriate, safe feedback, appeal and restoration workflows.
- Publish community rules prohibiting harassment, unwanted romantic/sexual solicitation, scams, discrimination, dangerous activities, private-address misuse and illegal content.
- Keep support contact information visible. Assign real moderation ownership and define achievable response targets; do not claim 24/7 monitoring unless staffed.
- Define retention of safety reports and relevant restricted evidence independently of ordinary chat expiration; prevent access by unrelated members.
- Do not make trust ratings or payment status bypass critical safeguards.

**Acceptance:** A member can report or block an abusive attendee from plan/chat/profile screens. Duplicate reports do not inflate moderation thresholds. Non-moderators cannot call moderation actions; actions are traceable and can be reversed through authorized flows.

### 6.5 Meetup safety and trusted contacts

- Encourage familiar, populated, public meeting places; prompt against private homes and isolated venues for stranger meetups.
- Consider a minimum of three people for first-time stranger meetups, plus stricter restrictions for new/low-reliability hosts. Keep policy configurable after owner review.
- Retain women-only plans and provide clear eligibility/status and reporting options without falsely promising safety.
- Add optional trusted contacts (support more than one if useful). Protect their phone numbers with strict RLS and avoid unnecessary address-book permissions or uploads.
- Add meetup check-in and check-out reminders and a simple "Share my plan" action. Preview messages and let the user choose whether to share timing/venue.
- Preserve the existing SMS-draft behavior as a fallback. Clearly label "Open SMS draft"; do not display "Message sent" simply because a composer opened.
- Provide optional "Need help?" actions with clear routes to contact trusted people or use device emergency calling. Do not present a simulated SOS as a monitored emergency service.
- Defer live location by default. If implemented later, require explicit consent, recipient choice, short expiration, revocable access, clear active-state indication and a non-tracking fallback. Never make live user locations publicly discoverable.

**Acceptance:** Non-members cannot access exact meetup locations. Check-in/out is voluntary, clearly explained, and does not falsely imply automatic rescue or SMS delivery.

### 6.6 Operational and release readiness

- Schedule background jobs for plan expiry, reminders, invitation expiry, notification retries and chat cleanup.
- Keep expired chat inaccessible at request time even if physical deletion is delayed; define retention and safety-report handling.
- Add structured logs, error monitoring (e.g. Crashlytics or Sentry), basic alerts and privacy-aware crash reporting. Never log auth tokens, contact numbers or exact private locations.
- Establish staging/dev and production environments, migrations and backup/restore procedures.
- Review provider regions and measure Kochi network latency before considering a geographic migration. Do not move hosted data without authorization and a tested migration plan.
- Configure production signing, Android/iOS permissions, deep links, release build profiles, store privacy disclosures and UGC moderation policies. Review current Apple App Review and Google Play UGC requirements at release time.
- Provide a release checklist and rollback plan. Do not publish without approval.

---

## 7. P1 — Improve core discovery and matching

### 7.1 Discover UX

Keep navigation recognizable: Discover, My Plans, Create and Profile (adapt to the existing architecture rather than rebuilding navigation without reason). Make notifications accessible.

Suggested Discover layout:

1. Pokam wordmark, selected area and notification access.
2. Prominent **I'm Free Now** action.
3. Activity category chips, time and distance filters, search, map/list toggle.
4. Happening soon, Today and Tomorrow.
5. Recommended activities (when enough data is available), women-only and free/low-cost filters.
6. Empty state offering templates, an availability signal or an invitation link.

Plan cards should show title, category, public area, actual start time, approximate distance when known, capacity, estimated spend, duration and host reliability where available. Label sponsored or curated plans explicitly; do not invent live counts or participants.

Support loading, pagination, retry, no results, stale/offline states and accessibility. No internet connection must not imply a join succeeded.

### 7.2 Dynamic location filtering and map privacy

- Replace fixed Kakkanad-centered filtering with the user's selected neighborhood or an optionally granted device location.
- Request foreground location only when needed, with a manual city/area alternative.
- Calculate approximate plan distances with PostGIS and efficient spatial indexes (e.g. appropriate geography types, bounded radius queries). Label distances as approximate.
- Use public-area centroids, coarse locations or server-redacted pins. Never reveal exact private coordinates to unauthorized clients through raw table queries, Realtime payloads, deep links, logs, map metadata or exports.
- Consider whether a coarse pin would still identify a sensitive venue in a sparse area.
- Maintain search aliases and Malayalam transliteration, category filters, radius controls and graceful location-permission denial.
- Rank results by start proximity, distance, eligibility, available capacity and explicit user interests; apply visibility/moderation rules before ranking.
- Use visible OpenStreetMap attribution, correct app identification and compliant caching if using public tiles. Avoid bulk downloading. Keep map provider configuration replaceable; choose a suitable alternative for higher production traffic.
- Store only location information necessary for the requested function, not continuous location histories.

**Acceptance:** Selecting a different area updates feed and distance filters. The app works without location permission. Unauthorized users cannot derive exact private meetup coordinates.

### 7.3 Signature feature: smart availability matching

Build on the documented two-hour availability signal.

Allow a user to:

- Select 1, 2 or 4 hours (configurable) or explicitly set an availability window.
- Select one or multiple activities: chaya, food, walking, movies, sports, study/coworking, games, creative hobbies and other relevant categories.
- Optionally choose language, travel radius and estimated budget; use their selected approximate area.
- Opt in to receive relevant invitations/match notifications, with controls to stop availability and change preferences.
- View existing compatible plans or see a suggested group plan when enough compatible users are available.

Initial matching should use deterministic rules, not AI:

- Overlapping availability and plan timing.
- Activity and language preferences.
- Approximate travel radius and budget (when provided).
- Remaining capacity and eligibility.
- Blocks, moderation restrictions and host reliability.
- Stable tie-breaking and throttled invitations.

Start with recommending existing plans. If several compatible members are available, propose a public meetup plan; create or confirm it only with explicit participant/host consent. Do not publicly list live precise locations or expose contact details. Do not create fake availability or auto-enroll users.

Availability must expire server-side and be cancellable, with no further invitations after expiry. Keep invitation deadlines, deduplication and anti-spam limits.

**Acceptance:** A free user receives relevant opportunities within the selected window, can opt out, and expired or blocked accounts cannot receive or send inappropriate invitations. Empty matching results provide a useful fallback instead of fabricated matches.

### 7.4 Plan creation and useful details

Keep the original 48-hour and 2–8 participants constraints as default policy. Improve the existing creation flow with:

| Field | Example / behavior |
| --- | --- |
| Activity category and title | Chaya after work |
| Description | Casual conversation after office hours |
| Public area | Kakkanad |
| Exact public meeting venue | Visible only to confirmed attendees |
| Approximate map location | Public/coarse pin |
| Start time | Today, 6:30 PM |
| Expected duration/end time | 45 minutes |
| Minimum participants | 3 including host |
| Maximum participants | 6 including host |
| Joining type | Open / host approval |
| Eligibility | General / women-only according to policy |
| Estimated cost | Free or ₹50–₹150 per person |
| Payment arrangement | Each person pays for their own items / split at venue |
| Languages | Malayalam, English |
| Activity level | Beginner-friendly / casual / other relevant tags |
| Cancellation/reconfirmation policy | Clear, context-specific rules |

Use templates to reduce creation time. Validate cost range, time, capacity, eligibility and input length on both client and server; do not allow arbitrary unsafe content. Distinguish public and private information during preview. Show a final review and allow editing before publishing.

No in-app payment, reservation, spending guarantee or venue partnership is required for this release.

### 7.5 Separate waitlist and minimum-participant logic

Create an explicit waitlist separate from approval requests and confirmed memberships.

- Full plans should allow eligible users to join/leave a waitlist.
- Display current waitlist status and approximate queue position when practical, not sensitive member identities.
- When a spot opens, promote or offer it to the next eligible member according to cancellation, eligibility, plan timing and join policy.
- For open plans, choose either atomic automatic confirmation with explicit prior consent or a time-limited acceptance offer.
- For approval-required plans, retain host approval and never bypass eligibility/approval. Clearly distinguish awaiting approval from awaiting capacity.
- Expire offers, move to the next candidate and handle repeated jobs without assigning the same spot twice.
- Notify affected participants about openings and confirmed changes.
- Add configurable minimum participant deadline: if minimum is not met, notify participants and give the host a clear cancel/reschedule/proceed decision under safety rules. Auto-cancel only when the actual policy permits it.
- Ensure the host is counted consistently in minimum/maximum capacity.

**Acceptance:** Waitlisted members never see the exact venue before confirmation. Promotions cannot overbook or bypass approval. Leaving and expiry consistently release spots.

### 7.6 Plan details, My Plans and chat

- Organize My Plans into active/upcoming, hosted, requests/invitations/waitlist and past.
- Show the member's actual status, public/private details appropriate to access, participant count, host reliability, and clear primary actions.
- Add reconfirmation, "I'm running late" and cancellation actions. Consider calendar export that protects private details and requires consent.
- Preserve plan-specific group messaging, server filtering/rate limits and authorized Realtime refresh.
- Support unread indicators, message-level reporting, delivery errors, pagination and member removal/revocation.
- Keep initial chat text-only; defer arbitrary attachments and event albums.
- Review the 24-hour chat close rule against meetup end time and long activities. Retain as default unless a new retention policy is approved; show when chat closes and a path to mutual connections.
- Enforce chat access on the backend after membership changes, suspension, blocking or expiry; ensure Realtime subscriptions and cached content do not leak data.

### 7.7 Attendance verification and responsible reliability score

Improve self-reported attendance with optional meetup check-in code or QR confirmation in person.

- Generate a short-lived, plan-scoped challenge accessible only during an appropriate meetup window.
- Validate server-side against membership, time, plan state and replay/duplicate attempts.
- Do not publish check-in codes in public invitations or use exact location as mandatory proof.
- Support a manual fallback and dispute process for accessibility and device failures.
- Allow optional check-in/check-out and after-event confirmation without collecting ongoing precise tracking.
- Distinguish confirmed attendance, self-reported attendance, cancellations and unverified/no-show outcomes.
- Do not penalize legitimate safety-driven departure, early cancellation or technical failure automatically.
- Show a contextual reliability indicator, not a binary "safe person" guarantee. Label new users as having insufficient history. Consider minimum sample size, recent behavior, verified outcomes and dispute handling.
- Keep moderation flags independent from attendance scoring. Avoid public personal/appearance ratings.

**Acceptance:** Only authorized members can complete the attendance flow, one outcome per member per plan. Code replay and out-of-window attempts are rejected. The score is server-generated, explainable and cannot be directly edited by the client.

### 7.8 Shareable plans and deep linking

- Generate shareable URLs and optionally original branded invitation cards suitable for WhatsApp, Telegram, Instagram or SMS.
- Include title, public area, category, date/time, approximate cost and available spots.
- Never include exact venue, personal phone, private participant details or privileged tokens in public cards/URLs.
- Deep links route installed users to the correct plan; non-installed users may see a minimal landing page with a legitimate install/join path.
- Revalidate status, visibility, moderation, eligibility and capacity after opening a link or signing in.
- Support expired, cancelled, unavailable and private-link states without leaking details.
- Use an owner-controlled domain and platform-supported Android App Links/iOS Universal Links when configured. Avoid unsupported or deprecated deep-link services.

**Acceptance:** A logged-out recipient can open a public preview without private info. Joining still requires authentication and all normal backend permission checks.

---

## 8. P2 — Retention, community and recommendations

### 8.1 Post-meetup feedback and mutual connections

After a plan completes, ask only useful questions:

- Did you attend?
- Did the experience match the description?
- Did you feel comfortable?
- Would you join a similar plan or host again?
- Which participants would you like to meet again? (optional and private)
- Was there a safety issue to report?

Enable connections only when both members explicitly agree after a shared meetup. Keep unilateral choices private, support undo/disconnect and block, and enforce rate limits. Connections can invite one another to future plans; consider private messaging later only with mutual consent, clear privacy controls and moderation.

No unsolicited stranger DMs, public attractiveness scores, popularity rankings, follower counts or dating-style discovery in the MVP.

### 8.2 Personalized recommendations

Use simple, transparent signals:

- Explicitly selected interests and languages.
- Recent attended categories.
- Preferred areas, times and approximate travel radius.
- Eligibility, availability and available capacity.
- Optional plans from existing mutual connections.

Provide reset/opt-out controls. Avoid sensitive inferred attributes and endless scrolling. Show concise useful reasons, such as "Matches your interest in badminton."

### 8.3 Recurring templates and communities

- Allow trusted hosts to duplicate a previous plan with a new date/time and updated capacity.
- Consider recurring meetups as a template/scheduled creation workflow while maintaining the 48-hour public discovery window.
- Introduce limited local groups or curated community hosts only after sufficient demand.
- Add a clearly identified curated/public venue catalog (cafés, sports courts, public walk locations), sourced with permission and useful area/cost fields. Never imply that a venue is vetted or a partner without a real review/agreement.
- Consider curated third-party event links only where authorized by provider terms, with original booking links, source labels and no fake Pokam participants. Do not scrape or misrepresent third-party events.

### 8.4 Kerala-specific categories and language

Maintain English and Malayalam for all user-visible strings, validation, dates, notifications, errors, safety information and empty states. Use existing localization conventions; verify native-language copy with fluent review.

Suggested categories:

- Chaya / ചായ and coffee
- Food and cafés
- Evening walks and public outdoor activities
- Badminton, football and cricket
- Movies
- Board games and gaming
- Study, coding and coworking
- Book clubs, art and photography
- Local culture and casual hangouts

Support common search aliases and transliteration (e.g. chai, tea, chaya, ചായ).

## 9. P3 — Future scope and explicit exclusions

Only implement these after validating meetup completion and retention:

- Optional plan cover images or event photo albums with participant consent, audience controls, moderation, individual photo reporting/deletion, private storage and retention limits. No unauthorized photos of attendees.
- Venue partnerships, organizer tools and legitimate bookings.
- Optional, clearly labeled sponsored activities or curated paid experiences.
- Advanced availability/group matching if rules-based matching proves insufficient.
- Carefully scoped, opt-in time-limited trusted-contact location sharing.

Do not prioritize reels, stories, public social feeds, video uploads, anonymous/random chat, unrestricted DMs, swiping, continuous tracking, national expansion, complex wallet/coins/rewards, or a payment gateway for the MVP.

## 10. Technical architecture and data design

### Flutter

- Preserve the existing state management, routing, dependency injection, component and localization approach unless there is a documented reason to change it.
- Separate view/UI state, domain logic, repositories and API/data access in a manner compatible with the codebase.
- Reuse theme tokens, accessible contrast, touch targets, adaptive layouts and existing iconography.
- Handle double taps, race conditions, loading/disabled states, errors and reconnects.
- Keep mock/demo fixtures isolated from live profiles, plans, messages and analytics.
- Avoid on-device embedded secrets or client-authoritative permissions/scores.

### Supabase and database

Reuse existing tables where possible. The following are conceptual entities, not mandatory duplicate table names:

| Entity | Purpose |
| --- | --- |
| Profiles/settings | Minimal profile, language, verification metadata and preferences |
| Plans / private venue data | Public activity metadata, restricted venue details and lifecycle |
| Memberships | Requests, approval, invitation, capacity and participation state |
| Waitlist/offers | Eligibility, ordering, expiration and promotion |
| Availability | Coarse area, window, interests and invitation opt-in |
| Messages | Authorized plan chat with expiry |
| Notifications/device tokens | Private per-user inbox and endpoint lifecycle |
| Event/outbox/job records | Durable, idempotent server work and retries |
| Attendance and feedback | Check-in evidence, outcomes, private ratings and disputes |
| Connections | Mutual-consent relationships/invites |
| Trusted contacts | User-private contact details and sharing preferences |
| Reports/moderator actions | Severity, state, evidence, access controls and audit history |
| Blocks | Visibility and interaction restrictions |

- Use migrations, constraints, foreign keys, checked status transitions, unique membership/attendance/report rules and indexes.
- Calculate authoritative capacity within a transaction; use appropriate row locks or other concurrency-safe logic.
- Apply RLS to private data, Realtime and storage, including new tables/views. Guard RPC functions with explicit auth/role/eligibility checks, safe search paths and least privileges.
- Use public-safe discovery projections and authorized exact-venue retrieval rather than exposing sensitive fields directly.
- Index area/radius, start time, visible status, membership and unread notification access patterns. Benchmark representative PostGIS queries.
- Use scheduled jobs and server time consistently. Handle soft deletion, retention, cleanup, backup and account deletion according to documented policy.
- Implement abuse-rate limits and record meaningful security/moderation events without exposing secrets.
- Keep trust scores, capacity, eligibility, provider metadata and privileged statuses server-controlled.

### Storage and media

Keep Supabase private Storage as the default while avatar traffic is modest. Tigris is optional and not a launch blocker.

- Preserve the existing authenticated `account` Edge Function, file signatures, allowed formats, 4 MiB limit, per-user paths and 15-minute signed URLs.
- Safely downscale/compress images and remove unnecessary metadata (especially location-bearing EXIF where possible).
- Prevent unauthorized object reads/writes, stale avatar references, orphaned uploads and leakage through public URLs/logs.
- Test replace, remove, delete account, re-upload, interrupted upload and unsupported file handling.
- Validate Tigris endpoint, bucket, region/signing configuration and credentials in server-side secrets if switching. Do not expose secrets or assume the prior error is fixed.
- Preserve provider metadata for existing avatars and delete or migrate only with a safe, approved procedure.

### Observability and data handling

- Use crash/error reporting and privacy-minimizing analytics; avoid sensitive free-text, exact coordinates, tokens, private chat or phone numbers in analytics.
- Track operational queue health, notification dispatch failures, database latency and storage usage.
- Document what is collected, why, access rules, retention, account deletion and how users can contact support. Have an appropriate review of applicable privacy and platform requirements before launch.
- Stop primary chat reads at expiry; physical purge must be scheduled and independently testable. Retain only justified, access-restricted moderation evidence where policy permits.

## 11. UI/UX quality bar

The UI should feel like Pokam: modern, friendly, lightweight, green/lime branded, activity-focused and culturally natural.

- Discover: strong availability CTA, category chips, selected area, time/distance filters, readable capacity/price.
- Create: concise step-by-step or single-screen form guided by templates; public/private preview and final confirmation.
- Details: helpful summary; prominent join/request/waitlist/leave actions; clear attendance and host information; precise venue only after authorization.
- My Plans: organized by status/time, action-required notifications visible.
- Profile: verification labels, interests, language, reliability context, privacy, safety and account controls.
- Notifications: actionable, chronological and accessible; do not duplicate stale alerts.
- Safety: reporting/blocking/check-in controls visible from relevant screens, not buried deep in settings.
- Use responsive layouts, safe areas, scrolling, large text support, loading skeletons where helpful, contrast, screen-reader labels and meaningful errors.
- Avoid filler copy, redundant badges, fake live users, deceptive verification marks and images that suggest real events when they are only examples.

Suggested copy: "Free now? Pokam.", "Happening soon", "Chaya after work", "I'm Free Now", "Meet again". Localize naturally rather than literally.

## 12. QA and acceptance checklist

Add automated tests appropriate to the project (Flutter unit/widget/integration tests; database/RPC/RLS tests and Edge Function tests). Use isolated staging fixtures with host, guest, unapproved user, blocked user and moderator roles.

### Functional

- [ ] Signup, verify, login, reset, session restore, logout, account deletion.
- [ ] Adult/eligibility checks and localized onboarding.
- [ ] Search aliases, area/radius filters, start-time ordering, map/list and permission denial.
- [ ] Create/review/edit/cancel/reschedule a plan; minimum/maximum capacity validation.
- [ ] Join, request, approve, decline, invite, withdraw, leave, waitlist and offer expiry.
- [ ] Last-seat concurrency, double-tap/retry idempotency and overlapping plans policy.
- [ ] Availability create, edit, expire, opt out and compatible matching.
- [ ] Real push delivery on target platforms and correct navigation; notification preferences.
- [ ] Authoritative chat access, expiry, membership revocation, message reporting.
- [ ] Attendance code replay/expiry rejection, self-report fallback, score calculation and disputes.
- [ ] Share public preview without private data; invalid/cancelled/private link states.
- [ ] Post-meetup feedback and mutual consent; disconnect and block.

### Security and privacy

- [ ] Unauthorized clients cannot read exact private venue data from direct API/RPC/Realtime/Storage.
- [ ] Profiles, device tokens, trusted contacts, reports, evidence and connections have least-privilege access.
- [ ] Suspended, blocked, ineligible and removed members cannot bypass restrictions.
- [ ] Host cannot approve over capacity or directly set privileged scores/status.
- [ ] Malicious inputs, spam, report duplication, chat flooding and repeated invites are handled.
- [ ] Moderator queue and actions are inaccessible to ordinary members.
- [ ] Avatar authorization, file types/sizes, deletion and expired signed URLs.
- [ ] Account deletion, invitation/chat cleanup and appropriate evidence retention.
- [ ] No service credentials or sensitive personal data in build config, source control, logs, analytics or push payloads.

### Reliability, UX and release

- [ ] Slow network, offline, timeouts, retries, reconnect, app restart and background behavior.
- [ ] Empty live feed without fake plans; helpful templates and availability state.
- [ ] English and Malayalam text at small/large screen sizes; accessibility and input errors.
- [ ] Expired events and reminders, time zones, duplicate scheduled jobs.
- [ ] Monitor job/notification errors; verify backups and rollback instructions.
- [ ] Signed Android/iOS builds, app links, store disclosures, support and moderation process.
- [ ] Run `flutter analyze`, `flutter test`, relevant integration tests and available migration/function checks.
- [ ] Document commands, actual results and untested platform/environment limitations.

A phase is complete only when implemented behavior is demonstrably verified, acceptance criteria pass or gaps are explicitly documented, and documentation is updated.

---

## 13. Launch and growth plan (product/operations, not automatic code tasks)

An empty local feed is the biggest business risk. Do not launch across all of Kerala at once.

| Time | Suggested rollout |
| --- | --- |
| Days 1–30 | Closed beta in Kakkanad/Infopark. Fix authentication, notifications, lifecycle and safety. Recruit 50–100 initial adult participants and reliable hosts; coordinate real pilot activities. |
| Days 31–60 | Local release. Introduce sharing, waitlists and improved matching. Recruit community organizers; explore actual café/sports venue partnerships with consent. |
| Days 61–90 | Use meetup completion, retention and feedback to improve ranking and connections. Expand to other Kochi neighborhoods only if local participation is consistent. |

These are planning targets, not promises of growth. Do not create fake participants, seed fictitious live plans, import contact lists without consent or spend money automatically.

Use authentic host-led activities to overcome the cold start: chaya after work, casual food hangouts, walking groups, badminton, study/coding sessions and movie buddies.

### Success metrics

**Primary metric:** weekly completed real-world meetups (define completion consistently from attendance evidence).

Supporting metrics:

- Activated users who discover, create or join a real plan.
- Percentage of plans reaching minimum capacity.
- Time from creating a plan to reaching minimum capacity.
- Search/availability-to-join conversion.
- Attendance, cancellation and no-show rates with clear denominators.
- Users attending a second meetup within 30 days.
- Safety report incidence, severity and resolution time; do not optimize by discouraging reports.
- Notification opt-in and useful action rates.
- Feed availability by neighborhood and time window.

Use minimal, aggregate analytics. Do not reward unsafe engagement or expose private attendance information.

### Future monetization

Only evaluate once the community is healthy:

- Venue partnerships and legitimate local offers.
- Transparently labelled featured activities.
- Optional premium personalization, not essential discovery/safety.
- Curated paid experiences or event commissions.
- Private corporate communities.

Core hosting/joining should remain accessible. Avoid wallets, speculative rewards and payment processing until demand, compliance, refunds and real operational support justify them.

## 14. Reference documentation

Check current official documentation when implementing external services:

- [Supabase production checklist](https://supabase.com/docs/guides/deployment/going-into-prod)
- [Supabase production security checklist](https://supabase.com/docs/guides/security/production-checklist)
- [Firebase Cloud Messaging](https://firebase.google.com/docs/cloud-messaging)
- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Google Play user-generated content policy](https://support.google.com/googleplay/android-developer/answer/9876937)
- [OpenStreetMap tile usage policy](https://operations.osmfoundation.org/policies/tiles/)
- [Meetup waitlists](https://help.meetup.com/hc/en-us/articles/360003883411-Enable-a-Waitlist-for-your-Meetup-event)
- [Meetup notification behavior](https://help.meetup.com/hc/en-us/articles/40708711818637-What-notifications-Meetup-can-send)

The competitor references describe public product behavior; they do not establish internal architecture, adoption or safety guarantees.

## 15. Required implementation report from the coding agent

At the start, output a concise audit:

1. Existing functionality confirmed in source.
2. Gaps versus this document (P0–P3).
3. Proposed first implementation phase, affected files, migrations and dependencies.
4. External configuration or product decisions requiring owner input.

After each phase, output:

1. Implemented behavior and changed files.
2. Database/security changes and migration/rollback instructions.
3. Automated checks run, their outcomes, and remaining manual tests.
4. Any new secrets or external accounts needed (names/setup only, never values).
5. Known limitations and deferred items.
6. Next recommended phase.

Update the project documentation and keep the original product identity intact. Do not claim that a feature is complete until the existing implementation, backend rules, user-facing UI and error paths have been checked.

**Final direction:** Make Pokam the application people open when they have free time but nobody to go out with. Build trust, real meetup participation and meaningful repeat connections before adding complexity.
