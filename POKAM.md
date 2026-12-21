# Pokam feature and operations guide

Pokam helps people organize small, short-notice meetups around a discovery area they choose. The Android and iOS clients share a Flutter codebase. The release notes below describe current behavior. The earlier sections document how the app first shipped.

## First launch

The native launch screen shows Pokam’s green-and-lime arrow. Flutter then shows the wordmark while loading preferences and starting Supabase. A fresh live install opens email sign-in. **Create an account** opens registration, and **Forgot password?** requests a recovery link. A returning user with a saved live session goes directly to their profile setup or Discover. The language switch offers English and Malayalam.

Plain `flutter run` and `flutter build apk --debug` load the public project settings from [config/supabase-dev.json](config/supabase-dev.json). An older build could select the seeded demo when a build argument was missing. Version 0.2.0 requires an explicit `--dart-define=POKAM_DEMO=true` for that behavior. Demo data stays in local preferences and is separate from hosted accounts. The live feed can be empty until someone posts.

## Screens and member actions

| Screen | What a member can do |
| --- | --- |
| Registration and onboarding | Register with email and password, read the bilingual consent notice, confirm adulthood, enter birth year, name, gender and city, select three interests, and optionally choose a profile photo. The backend repeats the age and profile checks. |
| Discover | Browse time-ordered cards or approximate map pins. Search titles, areas and category aliases such as “chaya”. Filter by category, time or distance from the fixed Kakkanad center. Cards show capacity, time, area, women-only status and host reliability where available. |
| Empty feed and availability | Start from a chai, beach-walk or study template, or mark yourself free for two hours. Eligible hosts can invite available members. Invitations appear in My Plans. |
| Create | Enter a title, select an activity from the category chips, name the public area, enter the private meeting point and tap an approximate map pin. Pick a start within 48 hours and 2–8 spots including the host. Choose open joining or host approval and optionally women-only eligibility. Review the plan in a bottom sheet, return to editing, or publish. |
| Plan details and My Plans | Track hosted plans, memberships, invitations and request status. Join open plans or request approval. Hosts approve or decline requests up to capacity. Approval unlocks the exact venue and plan chat. |
| Chat and attendance | Approved members exchange group messages. Supabase Realtime signals changes and the client refreshes messages with an authorized request. Chat closes 24 hours after the start. After the start, members can record attendance and rate the plan. Attendance contributes to show-up scores. |
| Profile and safety | Edit profile and interests, switch language, configure one trusted contact, sign out, or delete the account. The check-in action opens an addressed SMS draft containing plan details for the member to send. Report a plan or host, or block a host. |
| Moderator queue | A provisioned moderator can view pending reports and counts, hide or restore a reported plan, suspend or restore a reported account, and mark reports reviewed. The backend verifies the moderator role. |

## How a profile photo travels

1. The member selects a gallery image. The picker requests a maximum width of 1200 pixels and image quality of 84. The editor checks the file size and shows a circular preview before saving. The member can replace or remove the selection.
2. Flutter sends the image to the authenticated `account` Edge Function. The function checks the upload size and file signature, accepts JPEG, PNG and WebP up to 4 MiB, and chooses the object path using the authenticated user ID.
3. The current deployment uses the private `pokam-avatars` Supabase Storage bucket. A signed URL grants temporary read access for 15 minutes. The provider is recorded in server-managed account metadata so later edits and deletion reach the same storage service.
4. Tigris support is implemented. Its supplied credential pair previously returned `SignatureDoesNotMatch`. Once a valid bucket and key pair are in the Edge Function secret store, new avatars can use Tigris. Existing avatars stay with their recorded provider. Account deletion removes the stored avatar before deleting the auth user.

Profile photos are the implemented media feature. Shared event albums, plan-cover uploads and chat attachments are outside the current build.

## Server and deployment

The current Supabase project runs in Ireland (`eu-west-1`). Supabase Auth manages sessions. The client uses only a publishable key. PostgreSQL/PostGIS holds profiles, plans, memberships, chat, invitations, attendance, ratings, contacts and moderation data. Private tables use row-level security. Authenticated RPCs enforce membership, venue redaction and capacity. Map tiles come from OpenStreetMap. [Database migrations](supabase/migrations/) · [Account Edge Function](supabase/functions/account/index.ts)

Hosting is limited to three plans per day and joining to five active plans. Women-only joins check eligibility. New or low-score hosts have restrictions on late-night and women-only plans. Chat filters and rate limits apply on the server. Three pending reports can hide a plan and five can suspend a host. Block relationships affect visibility. Access to expired chats closes at request time. Physical cleanup of expired chat and invitation records requires the separately scheduled job.

No new key or manual source edit is needed to sign up, post plans, join, chat or upload a profile photo. The hosted project was configured to auto-confirm new email accounts. Public password-reset and confirmation email delivery require a custom SMTP provider. Tigris credentials belong in server-side secrets. Production signing, store distribution, device push notifications and continuous live location are pending. For setup commands, recovery redirects, moderator provisioning and the optional cleanup schedule, see [README](README.md).

## Comparable apps and product decisions

| Product behavior in the published help guide | Implication for Pokam |
| --- | --- |
| Meetup organizers configure capacity and optional event settings before publishing. Eligible capped events offer a waitlist, and an opening can promote a waiting member. [Event creation](https://help.meetup.com/hc/en-us/articles/39790436736525-Creating-an-event) · [Waitlists](https://help.meetup.com/hc/en-us/articles/41229648295181-How-to-Join-an-Event-Waitlist-on-Meetup) | Pokam now gives hosts a final review of timing, capacity and access rules before publishing. Its pending list represents approval requests. A capacity waitlist would require its own status and promotion rules. |
| Meetup members can contribute photos to an event, and the first upload creates its event album. The mobile flow includes image selection and an optional caption. [Meetup event photos](https://help.meetup.com/hc/en-us/articles/360002865392-Uploading-photos-of-an-event) | Pokam now previews the selected avatar before upload. An event-album feature would need plan-level audience rules and moderation of individual images in addition to the existing account-level storage controls. |
| Strava offers a shareable club-event flyer using event information, a starting location and club imagery. Club posts also have moderation controls. [Strava event flyers](https://support.strava.com/en-us/articles/15401588-how-do-i-create-and-share-a-club-event-flyer) · [Club post moderation](https://support.strava.com/en-us/articles/15401655-how-do-i-create-and-manage-club-posts-on-strava) | A future public Pokam invitation could show the category, time and public area. The exact meeting point belongs in the approved-member view. The current trusted-contact SMS is an explicit private share. |

These sources describe user-visible product behavior. They do not establish which storage providers or internal infrastructure those companies use.

## Implementation brief audit and first P0 increment

The repository includes a new local migration and Flutter changes for the first increment of [the improvement brief](pokam-imp.md). Hosted setup described earlier refers to the previous release. The client discovers lifecycle support from the home RPC, so an older backend keeps its existing plan controls.

| Brief section | Status | Implemented and outstanding |
| --- | --- | --- |
| 6.1 Auth and onboarding | Partial | Saved sessions, email registration and recovery, adult declaration, three interests, deletion and bilingual consent exist. The new check asks for a birthday only in the year a member turns 18. Flutter checks the India date and the new RPC independently checks the same boundary. Only the year is persisted in profile data. Eligibility remains self-reported. Auth stream errors surface a recovery hint; generic fallbacks avoid displaying raw provider messages. SMTP, verified-email transition, optional phone verification, anti-bot policy, support contact and real-device recovery tests remain open. |
| 6.2 Lifecycle | Partial | Upcoming approved members can leave and pending applicants can withdraw. Both transitions preserve the membership record, release any seat, and revoke venue/chat access. Withdrawal is final for that plan in this increment. Hosts can cancel future plans; cancelled plans close to joins and chat. My Plans shows recent cancellation notices to hosts and affected approved/requesting members on refresh. Notifications contain the title only. Edits, rescheduling, removal, minimum attendance, conflicts and reconfirmation remain open. |
| 6.3 Notifications | Missing | Chat already uses Realtime. Cancellation summaries are available on refresh. A durable inbox, outbox, device tokens, preferences, reminder jobs and FCM/APNs delivery still need implementation and two-device testing. |
| 6.4 Moderation | Partial | Plan and host reports now have bilingual categories and optional details. Categories are stored as prefixes in the existing reason field for compatibility with the deployed queue. The current block and moderation rules remain. Participant/message reporting, severity-based triage, action audit, status and appeals remain open. |
| 6.5 Meetup safety | Partial | Privacy and community rules are available on signup and in Profile. Authorized members can share an SMS check-in. Additional contact actions, delayed check-ins and support procedures remain open. |
| 6.6 Operations | Partial | Private storage and an expiry routine exist. A hosted cleanup schedule, retention approval, observability, restore drill, release signing and store review are outstanding. |
| 7.1–7.2 Discovery | Partial | Area pins, list/map, time/category/radius search and templates exist. Search remains centered on Kakkanad. Area selection, permission-denial tests and privacy/performance benchmarks remain. |
| 7.3 Availability | Partial | Two-hour availability and invitations exist. Configurable duration, activity/language/budget matching and explicit invitation preferences remain. |
| 7.4–7.5 Plan details and capacity | Partial | Current creation, review, privacy and hard capacity checks exist. Rich details, a separate waitlist, promotion and minimum-participant decisions remain. |
| 7.6–7.8 Participation | Partial | My Plans, guarded chat, attendance feedback, withdrawal and cancellation notices exist. Unread state, verified check-in, disputes, safe public previews and verified share links remain. |
| 8.1–8.4 Retention and locality | Partial / deferred | Interests, bilingual UI, aliases and attendance scores exist. Mutual connections, explainable ranking, recurring plans, venue catalog and fluent-language review remain. |
| 9 Optional features | Deferred | Albums, paid plans, booking, advanced matching and time-limited live location depend on beta evidence and policy decisions. |
| 10–13 Cross-cutting QA and operations | Partial | Repository layers, RLS, PostGIS and regression tests exist. Multi-device and concurrency testing, metadata stripping, accessibility review, private aggregate metrics, partnerships and beta recruitment remain. |

### Migration and rollout

Apply the new migration in an isolated staging database after the existing migrations. It moves the original RPC implementation into the private schema and revokes client access to that implementation. Its public wrapper retains the original signature. Both cancellation and withdrawal use the same transactional advisory lock as joins and approvals. Cancellation uses the existing hidden-plan protections plus a database constraint preventing reopening a cancelled plan through moderation.

Older clients can still read and join plans. **Users who turn 18 this calendar year need the updated client to save their profile** after the migration. Existing profiles can still sign in. The transient birthday is a self-declaration used for eligibility calculation, not identity verification. Avoid retaining RPC request bodies in external logging.

The SQL regression fixture in [supabase/tests/eligibility_and_lifecycle.sql](supabase/tests/eligibility_and_lifecycle.sql) runs inside a rolled-back transaction on an isolated database. It covers missing birthday, birthday-day acceptance, guest cancellation denial, repeated withdrawal/cancellation, capacity release, venue redaction, cancellation visibility and RPC privileges. It exercises serial transactions. Parallel-session last-seat contention and actual device push delivery remain unverified.

For an application rollback, reinstall the previous client and retain the new database state. Review the birthday-boundary compatibility case before rollout. A database rollback requires a staging rehearsal, backup and reconciliation of withdrawn members and cancelled plans. Restoring an old constraint or un-hiding plans would change participation history.

### Next increments and owner decisions

1. Exercise signup, confirmation and recovery on two real mobile platforms using staging SMTP. Decide the transition for existing accounts, phone eligibility policy, support address and retention periods before changing hosted settings.
2. Finish lifecycle edits, removal, minimum attendance and reconfirmation alongside the private inbox and deduplicated event outbox. Notifications need committed state transitions as their source. Native push then needs Firebase platform registrations and APNs credentials server-side.
3. Extend reporting to messages and members, add moderator audit/appeals, and validate blocks, privacy and capacity under concurrent sessions. Rehearse monitoring, backups and cleanup in staging.
4. Deliver area selection, richer plans, waitlist and matching after those foundations. Defer mutual connections and optional media until participation evidence supports them.

**Local validation for 0.3.0.** Flutter analysis reported no issues, six Flutter tests passed, and the Android debug APK built successfully. The baseline and new RPC migration passed the SQL regression fixture in local PostgreSQL/PostGIS using PGlite with a simulated Supabase Auth schema. Hosted migration, mobile email delivery and iOS validation are pending.

## 0.5.0 phone identity and location

Phone verification replaces email login in the client. Supabase Auth owns number uniqueness and verification. Pokam keeps the existing Auth user ID as its profile and membership key. Signed-in email members can attach a verified number to that same account from Settings. Onboarding now offers area selection, and Settings groups phone, discovery area, language, notifications and account actions.

The location picker supports foreground GPS, debounced Photon search and a manual map pin. A denied permission does not prevent area selection. Saved discovery coordinates are coarse. Plans are filtered by the member’s selected area once the new migration is applied. Existing plans that the member hosts or has joined remain in My Plans. The [setup guide](README.md#location-provider-setup) explains SMS, geocoding and the migration prerequisites.

## 0.6.0 profile, meetup privacy and plan chat

- **Profile → Trusted contacts** explains the feature before asking for a phone number. A contact is someone you choose to text from a confirmed plan's **Need help** menu. Pokam opens an SMS draft and lets you choose the recipient. It sends no automatic SMS or location updates. The contact list is private to your account. There are up to five contacts on the current backend.
- **Create → Group size** separates capacity, joining rules and optional settings. Open plans let eligible people join directly when there is room. Host-approval plans require the host to accept requests. Both reserve the exact venue for the host and confirmed members. The review shows what a guest can see separately from the private section.
- **New migration behavior:** private meetup notes are omitted from guest feed responses and public map coordinates are rounded. The client enables editing private notes only after the server announces support. Do not place private details in a plan title, area name or public description.
- **Plan chat** has a visible connection state and per-message times. It subscribes to the plan's Realtime update signal, refreshes on connection and reconnect, and coalesces overlapping reads so updates arriving during a fetch are picked up. An eight-second authorization and sync check covers missed signals and revoked membership.
- **Share a meetup pin** opens GPS, search or manual pin selection and requires a confirmation. The server accepts only a one-time approximate point, rounded to two decimals. Only confirmed chat members can fetch it. The sender can remove it from the conversation. Someone who already opened or copied a pin may retain it. Pins follow chat expiry and delete with their parent message.
- **Deferred:** chat photo uploads, background location and continuous live location sharing. Profile photos still use the existing private avatar flow. Chat attachments need private per-plan storage authorization, removal, moderation and retention first.

Meetup's documented event rooms include confirmed attendees. WhatsApp pairs live-location sharing with a way to stop sharing. Pokam uses the confirmed-member boundary and a sender removal control with a one-time meetup pin. The Realtime subscription transports a revision signal, and message content still goes through the authenticated RPC. [Meetup event chat](https://help.meetup.com/hc/en-us/articles/48377254200589-Joining-event-chats-and-third-party-messaging-on-Meetup) · [WhatsApp live location](https://faq.whatsapp.com/480865177351335/?cms_platform=android&helpref=faq_content) · [Supabase Realtime](https://supabase.com/docs/guides/realtime/postgres-changes)

### Rollout and validation

Apply `20261220001400_plan_chat_sharing.sql` after the existing migrations in staging. Ensure `public.pokam_chat_updates` is published through `supabase_realtime`. The migration adds it to an existing publication when necessary. No extra key or storage bucket is needed. Test with two actual devices or sessions: join a plan, send text and a pin from one session, observe the other updating, remove the pin, withdraw and check that the withdrawn session can no longer read the chat.

The [SQL fixture](supabase/tests/plan_chat_sharing.sql) exercises guest venue and note redaction, coarse feed and pin coordinates, host/guest message authorization, author-only removal and withdrawn-member access. The transaction rolls back.

## 0.7.0 review update

| Screen | Current behavior |
| --- | --- |
| Sign-in | Phone verification starts with an editable `+91` prefix. Errors and retry states appear inline. Privacy and terms appear when their HTTPS URLs are configured. |
| Discover | The saved discovery area remains the center. With zero matches inside the selected radius, an optional section can show up to six matching plans within 25 km. The same search and filters apply. **I’m Free Now** opens the existing timed availability and matching flow. |
| Create | **Quick plan** publishes an open four-person meetup including the host, starting in 15, 30, or 60 minutes and lasting one hour. **Custom plan** keeps the full editor, can estimate expenses, and offers host approval once the new migration is active. Both show a public area and protect the exact meeting point. |
| Location picker | The meetup picker shows up to three recent coarse areas from the current app session and curated landmarks where coverage exists. Search, foreground GPS, manual pins and a confirmation preview remain available. |
| My Plans and plan details | My Plans starts on Upcoming. Cards show capacity and the plan's phase. Details show the host's bio when supplied. Eligible guests can mark **I’m interested** and find the plan under Saved, with an inbox reminder near its start when the notification job runs. A saved plan does not reserve a seat or unlock chat or the meeting point. |
| Profile | Profile shows an optional 160-character bio, hosted plans, verified check-ins and mutual connections. A host's bio is visible to eligible plan viewers. Trusted contacts remain private. A configured support address opens the device email app. |
| Plan chat | Confirmed members retain the existing Realtime chat and can confirm and send a one-time approximate meetup pin. The sender can remove it. |

The staged release limits meetup participation to people who self-declare an age of 18 or over. New and existing accounts confirm their age once. Pokam stores a birth year and confirmation timestamp. SMS verifies control of a number. The age confirmation is self-declared.

The sharing sheet copies the plan title, time, estimated cost and public area. It includes a URL when `POKAM_SHARE_BASE_URL` points to a working HTTPS plan page. A public preview website, verified app links, install handoff, standalone Plan Requests, persistent favorite spots, and chat photos remain pending. The existing **Meet again** flow records only mutual connections.

See [setup and rollout](README.md#meetup-review-update-070) for the staged database change and configuration. [Shared product review](https://chatgpt.com/share/6b27f681-dba0-83ec-a219-c5e44130b6ce)
