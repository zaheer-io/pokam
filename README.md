# Pokam

Pokam is a Flutter app for small, spontaneous plans near an area you choose. The project documents are in [requirements](requirements/) and the [MVP plan](Pokam%20MVP%20Plan.pdf).

## Run Pokam

Use Flutter 3.50 and Dart 3.14 with an Android device or emulator.

```sh
flutter pub get
flutter run
flutter test
```

The default build connects to Supabase and opens an SMS-code flow on a fresh install. Returning users use the same verified number. First-time users complete consent and profile setup. Discover uses the saved area from GPS, place search, or a map pin. GPS is requested only after tapping **Use my current location**. A member can browse with a manually selected area.

For the offline demo, run `flutter run --dart-define=POKAM_DEMO=true`. Add `--dart-define=DEMO_ONBOARDING=true` to preview signup. Enter a mobile number and code `123456` in demo mode. Demo state stays on the device.


The Android debug build is produced by `flutter build apk --debug`. The web target is available for UI preview.

## Connect Supabase and Tigris

The live backend uses Supabase Auth, PostgreSQL/PostGIS, Realtime, and a Supabase Edge Function for private avatars in Supabase Storage or Tigris. The SQL migration enforces venue redaction, join and hosting limits, moderation thresholds, and chat expiry. Discover uses the member’s saved area with a 1–10 km filter. The public map uses approximate pins and OpenStreetMap raster tiles.

1. Enable the Supabase Phone provider and configure an SMS provider with phone verification on. Keep the default six-digit SMS template and configure delivery limits for the project. SMTP is for email and does not deliver SMS. Verify SMS delivery on a test phone before distributing the APK. [Supabase phone sign-in](https://supabase.com/docs/guides/auth/phone-login)
2. Link the Supabase CLI and apply the migration.

   ```sh
   supabase link --project-ref zxclsedmflrurjqenngi
   supabase db push
   ```

3. The migration provisions a private Supabase avatar bucket. When a valid private Tigris bucket is ready, configure `TIGRIS_BUCKET`, `TIGRIS_ACCESS_KEY_ID`, and `TIGRIS_SECRET_ACCESS_KEY` in the Edge Function secret store. New avatars will use Tigris and existing avatars will stay with their original provider. The endpoint accepts JPEG, PNG, and WebP up to 4 MiB.
4. Deploy the account function.

   ```sh
   supabase functions deploy account --use-api
   ```

5. Pass the project's **publishable key** from Supabase to the app.

   ```sh
   flutter run --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

   Set `SUPABASE_URL` too if using a separate Supabase project. Privileged credentials belong in the CLI environment or Edge Function secret store.

6. Enable Supabase Cron and schedule the cleanup in the SQL editor. Expired chats close at the API boundary even between runs.

   ```sql
   select cron.schedule('pokam-expiry', '*/10 * * * *',
     'select pokam_private.expire_ephemeral_data()');
   ```

7. To test moderation, provision the moderator after profile setup with the Supabase SQL editor. Profile then shows the moderator's queue and controls.

   ```sql
   insert into pokam_private.moderators(user_id) values ('<moderator-auth-user-uuid>');
   ```

## Hosted development project

The database migration and account Edge Function are deployed to the supplied Supabase project. A hosted test used synthetic accounts to verify profile setup, plan creation, venue redaction, host approval, and chat, then removed both accounts. The [development configuration](config/supabase-dev.json) contains only public API settings. The default build loads this configuration automatically.

```sh
flutter run --dart-define-from-file=config/supabase-dev.json
```

Version 0.5.0 requires the staged `20261220001200_location_discovery.sql` migration to move hosted nearby queries to the selected area. A signed-in legacy email account can keep its profile by verifying a mobile number in **Profile → Settings → Mobile number**. Existing members who are signed out should first sign in using the previous email build, then update in place and link the number before signing out. Keep legacy email Auth available during this transition. The cleanup job is inactive and requires approval because it permanently deletes expired chat messages and invitations.

This app targets the supplied AWS Ireland project (`eu-west-1`).

## Deployment status

The app opens an SMS draft addressed to the trusted contact when a member shares their check-in. Posting it requires the member to send it from their SMS app. Device push notifications and continuous location tracking are pending. Plan and chat availability is enforced by time in the API. Activating the cleanup schedule, production email delivery, production map tile hosting, and release signing remain deployment work. The current Android artifact is for testing.

See the [feature and operations guide](POKAM.md) for screen behavior, media handling, and product research.

## Testing the P0 increment

See the [implementation audit and rollout notes](POKAM.md#implementation-brief-audit-and-first-p0-increment) for version 0.3.0. The new lifecycle controls require the staged migration `20261219000100_eligibility_and_lifecycle.sql`. A live build pointed at the previous schema keeps the previous plan controls. No new provider key is required for this increment.

Run `flutter analyze` and `flutter test`. On an isolated migrated staging database run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/eligibility_and_lifecycle.sql`. Test sign-in, birthday boundaries, withdrawal, host cancellation, refresh and access revocation with separate host and guest devices before approving a hosted rollout.

## Location provider setup

Place search uses Photon and OpenStreetMap data. The default public Photon endpoint is intended for occasional testing. For public rollout, configure your own compatible provider with `--dart-define=GEOCODING_API_URL=https://your-geocoder.example.com`. No geocoder credentials belong in Flutter source. Typed search text and coarse reverse-geocoding coordinates are sent to the geocoder. The client and server round personal discovery coordinates to two decimal places. Plan venue visibility remains controlled separately by the server. [Photon demo terms](https://github.com/komoot/photon#demo-server)

Android requests foreground coarse and fine permissions, so users can choose approximate access. On iOS use the when-in-use permission. With SwiftPM build with `BYPASS_PERMISSION_LOCATION_ALWAYS=1`, or set that compiler flag for the geolocator Apple pod if using CocoaPods. Test precise, approximate, denied, permanently denied, and disabled-device GPS on hardware. [Geolocator platform setup](https://pub.dev/packages/geolocator)

## Plan chat update (0.6.0)

Deploy the new [chat migration](supabase/migrations/20261220001400_plan_chat_sharing.sql) in staging to enable approximate chat pins and protected meetup notes. Realtime uses the existing `pokam_chat_updates` publication and authenticated chat RPC. No new credentials are required. See the [feature and validation notes](POKAM.md#060-profile-meetup-privacy-and-plan-chat).

## Meetup review update (0.7.0)

Apply pending migrations in order on staging through [20261220001600_meetup_review.sql](supabase/migrations/20261220001600_meetup_review.sql). The migration activates adult confirmation for new and existing members, restores optional host approval, and enables saving plans and inbox reminders. The reminder uses the existing notification job and member preferences. Check that the scheduled job is active before testing delivery. The Android client enables these controls when the server advertises support. Client-side changes such as Quick Plan and the 25 km cap work with the existing compatible plan APIs.

Run the [SQL review fixture](supabase/tests/meetup_review.sql) on an isolated migrated project and exercise the same flows with a host and guest device. The fixture rolls back. Earlier fixtures that create unconfirmed profiles describe earlier migration behavior.

The default build uses the existing Supabase URL and publishable key. For live sign-in, validate the SMS provider credentials and test delivery to an actual mobile number. If the Supabase Auth logs return Twilio error 20003, correct the configured Twilio credentials before retesting. No additional Tigris bucket or key is required for this update.

The release build accepts these optional public settings:

| Build setting | Purpose |
| --- | --- |
| `POKAM_PRIVACY_URL`, `POKAM_TERMS_URL` | Published HTTPS pages linked from phone sign-in. |
| `POKAM_SUPPORT_EMAIL` | Support and grievance inbox linked from Profile. |
| `POKAM_SHARE_BASE_URL` | An HTTPS route that accepts a plan ID as its final path segment. Hosting the page and configuring verified Android App Links or iOS Universal Links are separate release tasks. |

Use `flutter run --dart-define=POKAM_DEMO=true` to try the local experience without SMS. See the [current feature guide](POKAM.md#070-review-update) for screen behavior.
