# Pokam | Flutter redesign and implementation brief

Use this file as the implementation prompt for Codex or Antigravity. Read the entire brief, inspect the Flutter repository and Supabase migrations, then implement in reviewable phases. Start with the navigation defect and performance baseline. Keep the existing arrow, lowercase wordmark, cream background, forest green, lime highlights, Kerala vocabulary and bilingual experience. Preserve existing plans, identities, safety controls and backend authorization.

## 1. Evidence and priorities

The review covers 12 captures including repeat views, plus the project guide dated 19 December 2026. Splash, authentication and onboarding below are proposed designs based on the guide. Screenshots cannot establish frame timing, API latency or the router implementation. Treat the reported lag as a reproduction task. Ignore the system volume bubble and camera cutout.

| Priority | What the captures show | Change and verification |
|---|---|---|
| P0 | The same Plan details appears with and without a leading arrow | Test every entry route including cold notification launches. Provide one consistent exit even with no navigation history. |
| P0 | The app guide describes distance from Kakkanad | Label the active search origin. Recompute cards, filters and map together. Never imply distance from the device without a suitable fix. |
| P0 | Create combines a long form, embedded map, repeated duration and tiny counters | Separate tasks into steps. Open a dedicated picker. Preserve the draft through Back and failures. |
| P1 | Discover spends much of the first screen on a headline, controls and filters | Bring the next useful plan up. Give time availability a single compact entry. |
| P1 | A navigable plan card repeats inside its own detail view, followed by six similar actions | Replace with a summary and a membership-specific action bar. Keep help visible. |
| P1 | Activity and the top bell overlap. Profile lists trusted contacts twice. The phone hint truncates. | Use one inbox, one contact list and a full-width editor with persistent labels. |
| P1 | Some lists show a partial white circle below the header | Inspect refresh state and insets in motion. Ensure no indicator remains at rest. |
| P2 | Empty chat, sparse lists and inconsistent title weights | Add helpful next actions and shared typography. Keep legitimate white space. |

## 2. Foundation and bottom navigation

Use the installed routing and state libraries unless profiling or a failing test establishes a need to replace them. Inventory current routes, redirects, nested navigators, deep links, data subscriptions, RPCs and permissions. Capture baseline recordings before changes. Preserve explicit POKAM_DEMO isolation. Live failures must never load demo data.

Suggested tokens, sampled visually. Prefer exact existing brand assets where available.

| Element | Specification |
|---|---|
| Surfaces | Canvas #F7F7EF, card #FFFFFF, divider #E2E6DD, ink #172E26, secondary #52635B |
| Actions | Forest #174B39 with white text, selected #DDF09D with dark text, error #A72C2C plus icon and wording |
| Type | Brand face for wordmark, screen title 24/30 bold, section 19/25 semibold, card 17/23 semibold, body 16/23, metadata 14/20. Use Malayalam fallback with adequate line height. |
| Geometry | 16 logical pixels at phone edges, 12–16 card padding, 8 between related controls, 24 between sections. Cards radius 18, inputs 14, chips pill shaped. |
| Interaction | Minimum 48 × 48 touch area. Visible focus, selected text and icon changes. Short 150–220 ms transitions. Respect reduced motion. Avoid continuous animation and expensive blur. |

Build a fixed white bottom bar with a thin top divider, approximately 68 logical pixels plus bottom safe inset. Use four persistent destinations and one central action. Keep labels visible. Allow the bar to grow for larger fonts. Reserve the full occupied height in scroll layouts.

~~~text
 Discover     My plans       (+)       Activity     Profile
                           Create
~~~

Use a lime pill behind the selected icon, a dark green 48–52 circular plus contained inside the bar and a small unread count on Activity. Create opens a full-screen route over the current tab. Closing restores that tab and scroll offset. Hide the bar on details, chat, editors, place search and onboarding. Keep a single compact title on each root. Only Discover needs the wordmark and area switcher. Remove the repeated bell.

### Back behavior is a release gate

- One shared secondary header owns the Back arrow, accessible label and optional trailing actions. Use Close for a modal. Never rely exclusively on automatically inferred leading controls.
- Push detail pages above their origin. Avoid replacing the entire router when opening a card. Keep tab scroll positions, search and filters. A repeated tap on the selected root scrolls to top.
- Resolve Back in order. Dismiss keyboard or overlay, handle unsaved work, pop the active route, then apply a defined fallback if the stack is empty. Use the same route decision for visible Back, Android system or predictive Back and supported iOS swipe. Guard against double pops and cancelled gestures.
- On a secondary tab root, Android Back returns to Discover. On Discover root follow platform exit behavior. Top-level destinations need no fake arrow. After authentication remove obsolete OTP screens from history.
- For a cold link build the parent stack once after restoring auth and permissions. Validate destination IDs. Do not reprocess a consumed notification when the app resumes.

| Entry | Expected return |
|---|---|
| Filtered Discover → detail → chat | Chat → detail → same filtered list and offset |
| My plans → hosted detail → requests | Requests → detail → same Hosted filter |
| Activity → approved request | Detail → Activity with preserved read state |
| Cold message notification | Chat → authorized detail → Activity. If access expired show an explanation and Activity. |
| Create → place search → map | Map → search → draft with previously confirmed place intact |
| Profile → contacts → edit | Dirty form prompts for discard or continue, then list → Profile |
| Direct detail with no parent | Visible arrow returns to Discover via a safe root replacement |

## 3. Launch, sign-in and registration

1. Native splash uses the existing arrow centered on cream. Match the first Flutter frame so there is no white flash or double animation. Restore language and session concurrently. Defer location, map, chat and feed startup. Never impose a timer for branding. If restoration stalls, show progress and Retry without silently signing the user out.
2. On first install show two skippable pages with English / മലയാളം switch, Back on page two, Skip and Next. Use the arrow and map-ring artwork. Page one says “Find company for the next two hours” with a sample chai card marked as an example. Page two says “Choose who joins” and explains approval, public venues and reporting. Finish with Continue with phone. Remember completion locally. Offer an existing-account shortcut throughout.
3. Use one phone flow for login and registration. Show +91 by default, editable country selector for supported destinations, persistent Mobile number label, numeric phone keyboard, paste and validation. Explain SMS delivery and show accessible privacy and terms links. Keep “Already use email?” during migration. No new password field on the phone route.
4. Verification shows a masked number, Change number, a single accessible code input with visual slots, paste, platform autofill, Verify and a server-aligned resend timer. Protect against duplicate submits. Distinguish wrong code, expiry, throttling, connectivity and unavailable delivery. Never resend on rebuild or resume.
5. After verification fetch the authenticated profile by stable user ID. Existing complete members resume the intended route. Incomplete members resume their first missing step. A failed profile read offers Retry and must never overwrite an existing profile. Preserve the original email recovery path for legacy users. Follow the companion OTP guide.

### First use form

Use one question group per screen, persistent labels, Back, step progress and a bottom Continue above the keyboard. Save accepted steps privately against the user. Resume after process death. Keep onboarding completion separate from whether an optional permission was granted.

| Step | Fields and behavior | Visibility |
|---|---|---|
| 1. Community | Preserve bilingual consent, terms version, adult confirmation and birth year. Repeat the existing age gate server-side. Handle ambiguous boundary years under the existing eligibility policy. Stop ineligible users before member access. | Private |
| 2. About you | Display name, existing gender choice and optional photo with crop, replace, skip and remove. Describe the actual eligibility rule before asking. Preserve current validation. Never infer gender from name or image. | Preview only fields the current audience may see |
| 3. Your area | Choose a locality manually or use current location. Show city and district before confirmation. Explain what others see. | Public area only under existing policy |
| 4. Interests | Keep the existing three-interest requirement with count and clear correction. Use Chai, Turf, Study, Ride, Beach, Indoor, Festival and Monsoon. Offer optional preferred times and distance with sensible defaults. | Explain which preferences affect ranking |
| 5. Review | Show profile preview, edit links and “Explore nearby plans”. Commit once, verify server completion and clear the draft. Offer trusted contact later. | Never expose phone, birth year, device location or trusted contact |

Request notification permission after a meaningful action such as joining a plan. Offer Later. Do not request contact access during registration. Preserve private avatar storage and expiring URLs. Handle upload failure independently of required profile fields.

## 4. Discover and search

Build the first viewport in the following order. Aim to show a useful plan without scrolling on a 360 × 800 phone at default text size. Preserve readable text when space is tight.

~~~text
pokam                              Kakkanad ▾
[ Search plans or areas                      ]
[ Free for 2 hours?                     Set ]
All    Chai    Turf    Study    Ride     …
Nearby plans                 Filters (2)  Map
Today · 5 km from Kakkanad             Clear
┌───────────────────────────────────────────┐
│ Chai   Evening chaya     Approval required│
│ Today, 5:30 PM · Kaloor                   │
│ 2 of 4 joined · Free · About 2 km         │
└───────────────────────────────────────────┘
~~~

- Move the large “Got a little time?” artwork into first use or the empty feed. Turn the availability row into a sheet with duration, interests and area. Show the actual expiry time, who can invite, Pause or End, and an invitation link to My plans. Expire availability server-side.
- Search plans by title, category aliases and area. Normalize spacing and case. Test chai, chaya, ചായ and existing local aliases. Keep plan search distinct from the venue picker. Provide Clear and a count. Preserve active filters after returning.
- Put date/time, radius, free only and eligible women-only filters in a sheet with Reset and Show results. Apply only on confirmation. Keep active constraints visible. Respect audience permissions in the query itself. Start with time order, optionally offer nearest when an origin is known.
- Use one reusable card. Show one category symbol, title, start date/time, public locality, attendance including host, cost basis, approximate distance and meaningful restrictions. Show host reliability only when available. Replace “Closed Plan” with “Approval required” when requests are possible. Reserve “Closed” for unavailable participation.
- Map and list share one result set. Cluster approximate pins. Selecting a pin opens a compact preview. Panning only refreshes upon Search this area. A list fallback works with no tiles. Never fetch private venues to draw public pins.
- Empty feed offers Create chai, Beach walk or Study. Filtered empty offers Clear filters. Offline shows last successful public data with timestamp where allowed. Error shows Retry. Keep existing cards visible during refresh.

## 5. Location and venue selection

Maintain separate state for the account area, temporary discovery origin, device fix, public plan area and private meeting point. Changing one must not silently overwrite another.

1. Tap the locality or Update location. Open a searchable sheet with Use current location, manual city/locality search, clearable recent areas and explicit confirmation. A saved manual area works without GPS.
2. Explain “Use your location to find nearby plans. You can also choose an area.” Request foreground access only after a tap. Configure Android coarse and fine foreground permissions as needed and iOS When In Use description in both languages. Accept approximate permission. No background tracking or automatic sharing.
3. Check service status and permission separately. Disabled services offer device settings and manual search. Denial keeps manual selection active. Permanent denial offers Open app settings. On return recheck once. Never loop prompts. Timeout after a proposed 8 seconds and offer Retry or manual selection.
4. For a one-time fix show accuracy and suggested locality before applying. If live recentering is desired, expose a separate Follow me toggle only on the visible map. Stop updates on navigation, pause, logout or toggle off. Do not move the camera while a user explores manually. Keep raw fixes ephemeral.
5. Query by the selected origin, with units and source visible. Manual selection uses the locality center. With approximate location avoid false precision. If origin is missing hide distance and disable radius until selection. Never silently fall back to fixed Kakkanad. Avoid logging precise query parameters.
6. For venue search support cafes, parks, turf grounds, landmarks and locality names in English and Malayalam. Show place name, area, district and state. Bias toward the chosen area while allowing explicit wider search. Distinguish duplicate names. Provide retry, no matches, dropped pin and address correction.
7. Use a provider permitting typeahead. For example, evaluate a hosted Places autocomplete service against Kerala coverage, licensing and budget. Debounce by about 350 ms, cancel superseded calls and discard late results. With public Nominatim use explicit submit only, service-wide rate control, attribution and permitted caching. Its public endpoint forbids client autocomplete. Respect tile terms separately. See [Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/) and [tile policy](https://operations.osmfoundation.org/policies/tiles/).
8. Open the interactive map only in a dedicated picker with a fixed center pin, recenter, address preview and Confirm place. Keep attribution visible. Allow typed venue directions when geocoding fails. Require a valid public area before publication. Provide a non-map route for accessibility.
9. Preview “Everyone sees Kaloor” and “Approved members see the exact meeting point”. Generate a coarse public point independently. Redact private coordinates, directions and venue identifiers server-side across feed, links, push, logs and map. Use coarse distances so repeated searches cannot reveal a private point. Recheck membership on details and clear protected content on removal.

## 6. Plan creation, editing and publication

Replace the continuous form with four steps. Use a progress label, Close, Back, one sticky primary action and keyboard-aware scroll. Preserve input across picker cancellations, rotation and retries. Keep drafts account-scoped and protect private fields. Offer Save draft, Discard and Keep editing on dirty exit.

1. **What** — Choose category, title up to 80 characters and optional description up to 400. Provide editable examples like “Evening chai near Kaloor”. Show counters near limits. Keep templates editable.
2. **When and where** — Date, start time, duration displayed once, public area and private venue picker. Show computed end time. Validate current scheduling window, past times and timezone on both client and server. Store instants consistently and display local dates across midnight.
3. **Who can join** — Choose Join instantly or Request approval with distinct unlocked and locked icons. Keep visibility and eligibility independent. Explain who can see, request and attend. Show minimum and maximum counters with large targets, host included. Unlimited hides maximum. Reject minimum above maximum. Preserve cost choices, per-person amount where supported, activity level and optional instructions. Collapse advanced settings with a visible summary.
4. **Review** — Show the actual public card and member-only details separately, each with Edit. Include schedule, cost, attendance, eligibility and approval. Review edits return here. Publish once with a stable request ID and a server-side duplicate guard. On timeout reconcile before retrying. Preserve draft on failure. On success replace the wizard with hosted details and return to My plans → Hosted.

For editing a published plan, preload current values, detect stale edits and explain attendee impact. Do not lower capacity below confirmed membership. Confirm cancellations separately and update affected members through the existing notification flow.

## 7. My plans, details and chat

My plans opens with the next commitment. Provide Upcoming, Hosted, Pending, Invites and Past, with All available. Use scrollable labels and counts as appropriate. Distinguish requests you sent from requests needing host approval. Sort upcoming soonest first and past newest first. Empty states link to Discover or Create. Keep pending invitations actionable.

Detail header has Back, Share and More. Use a real title instead of repeating the tappable list card. Follow with date and duration, public area, attendance, cost, host, description and conditions. Approved members get the exact venue and directions. Share only a public link with server-side access checks. Place Help and Report where users can reach them immediately.

| Viewer or state | Main action | Additional actions |
|---|---|---|
| Eligible visitor | Join or Request to join | View host and rules |
| Pending | Pending status | Withdraw request with confirmation |
| Member | Open chat or Check in when eligible | Directions, Running late, Help, Leave plan under More |
| Host | Review requests with count or Manage plan | Participants, chat, check-in tools, edit, cancel |
| Full, ineligible or cancelled | Clear status and reason allowed by policy | Browse other plans, preserve existing member access where applicable |
| Finished | Existing feedback or attendance action if supported | Chat until its actual cutoff, then show closed state |

Revalidate capacity and eligibility atomically on join or approval. If two people try the final spot, refresh the losing view with a useful explanation. Confirm withdrawal or leaving with the plan name. Keep check-in codes private and validate server-side. Avoid implying attendance from GPS alone.

Chat shows Back, title, member count and safety menu. Show the actual closure date and time calculated from the existing start plus 24 hours. Replace blank space with a first-message suggestion and selectable greetings that fill a draft. Keep composer above keyboard and gesture bar. Support multiline text, pending, sent, failed and retry. Preserve reading position, paginate older messages, deduplicate optimistic and realtime updates by ID. Recheck access after reconnection. Disable sending at closure on the server and client. Running late offers editable estimates. SMS opens a preview for explicit sending and must not expose private member numbers.

## 8. Activity, profile and safety

- Activity groups requests, invitations, updates and messages by day. Use timestamp, unread indicator with accessible label, plan title and the next action. In-app copy can say “You’re in for Evening chai”. Open the right route, handle deleted plans, and roll back read changes if saving fails. Disable Mark all read when unnecessary.
- Profile begins with avatar, display name, locality, Edit and interests. Explain pending show-up score without implying a zero rating. Group connections, trusted contacts, reports and rules under Community and safety. Group location, language and notifications under Preferences. Group phone, recovery, sign out and account deletion under Account.
- Replace both trusted contact rows with one list. Add or edit using a keyboard-safe full-width sheet with Name, country code and Phone number labels, field errors, Save and Cancel. Support edit and confirmed removal. Explain what is shared and when. Allow manual entry without contacts permission. Never treat this number as the member’s login.
- Help opens trusted-contact options and reporting with explicit recipient and content preview. Keep reporting reachable even after a meetup. Verify blocking and report visibility rules. Never claim an SMS was sent merely because a draft opened.
- Localize every validation error, category, date, permission explanation and notification string. Test Malayalam at large text sizes. Show the active language unambiguously.

## 9. Measure and fix lag

Run a profile build on the physical TECNO LJ8k and a second lower-end Android if available. Confirm a release build too. Record build ID, refresh rate, network, cache and seed count. Compare identical runs before and after. Separate rendering stalls from server wait time. The project guide reports an Ireland backend. Measure latency from Kerala before proposing infrastructure changes.

~~~bash
flutter devices
flutter run --profile -d DEVICE_ID
flutter analyze
flutter test
~~~

| Reproduction | Inspect | Change only where supported by evidence |
|---|---|---|
| Cold launch and tab switching | Initialization timeline, repeated session/profile calls | Defer nonessential work, reuse session and scoped state, lazy-load tabs |
| Scroll 100 cards and return from detail | Flutter DevTools frame timeline, rebuild counts, image decoding | Lazy builders, stable keys, scoped listeners, sized thumbnails, avoid intrinsic layouts |
| Open Create, type, move map | Platform view creation, geocoder calls, rebuilds | Dedicated lazy map, isolate text state, cancel stale search, dispose controllers |
| Chat burst and reconnect | Duplicate subscriptions, repeated full fetch, memory | One subscription per active room, coalesce authorized refreshes, incremental pages, dispose on exit |
| Slow feed or approval | Request waterfall, payload, query plan and permission checks | Paginate with stable tie-breaker, batch summaries, examine indexes, retain RLS and redaction |

Proposed acceptance targets, not measurements. Give visible tap feedback within 100 ms. Target fewer than 1% over-budget frames during warmed scrolling, using about 16.7 ms per frame at 60 Hz or 8.3 ms at 120 Hz. Record UI and raster timings separately. Run 10 cold launches and 20 tab/detail cycles. Report median and p95 time to usable feed, network wait, slow frames and retained memory. Investigate growth after repeated open/close. Avoid caching protected content across sessions. Reference [Flutter performance tools](https://docs.flutter.dev/tools/devtools/performance).

## 10. Delivery sequence and acceptance

1. Add regression tests for direct links, missing arrows, state restoration and privacy. Capture timings. Deliver the shared header, tokens and bottom bar.
2. Add startup routing, phone verification behind a flag, legacy account linking and resumable onboarding. Keep existing sessions valid.
3. Deliver area selection, privacy-safe discovery, map and creation flow. Exercise host and participant accounts together.
4. Finish chat, activity, profile and safety. Repeat profiling, accessibility and localization tests. Roll out in stages with rollback to existing auth and routes.

### Required test evidence

- [ ] Walk every Back path above via arrow and hardware gesture, including launch from a terminated app, expired session, deleted plan and dirty draft.
- [ ] Test 320, 360, 390 and 430 logical pixel widths, keyboard open, large text up to 200%, TalkBack, VoiceOver, Malayalam, reduced motion and slow/offline transitions. No clipped labels, inaccessible CTA or stuck refresh indicator.
- [ ] Test new phone, returning session, legacy linking, duplicate number, wrong OTP, restart mid-form, denied permissions and user switching on one device.
- [ ] Search two similarly named areas, force a late response, deny GPS, turn services off mid-session, select a manual origin and verify list/map agreement.
- [ ] Compare authorized and unauthorized responses for the same plan. Check map, share preview and notifications for private data. Revoke membership with chat open.
- [ ] Double-tap Publish, simulate timeout, race two final-seat joins, test check-in and chat cutoff. No duplicate plans or phantom confirmations.
- [ ] Return changed files, migrations and rollback, before/after captures, measured results, test output, outstanding provider settings and untested cases. Never report simulated data as a live result.
