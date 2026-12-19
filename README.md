# Pokam

Pokam is a Flutter app for small, spontaneous plans in Kakkanad, Kochi. The project documents are in [requirements](requirements/) and the [MVP plan](Pokam%20MVP%20Plan.pdf).

## Run Pokam

Use Flutter 3.50 and Dart 3.14 with an Android device or emulator.

```sh
flutter pub get
flutter run
flutter test
```

The default build connects to Supabase. A fresh installation opens the email sign-in and registration screen. To open the offline demo, run `flutter run --dart-define=POKAM_DEMO=true`. The following examples apply to that demo. Open the chai plan to test instant joining, or request to join the turf plan to test venue redaction. A plan you create with approvals enabled gets a simulated request so you can try the host controls. The demo saves changes on the device. Sign out from Profile to try email sign-in with `demo@example.com` and `PokamDemo123!`. For the full onboarding flow, use a fresh install with both `--dart-define=POKAM_DEMO=true` and `--dart-define=DEMO_ONBOARDING=true`.

The Android debug build is produced by `flutter build apk --debug`. The web target is available for UI preview.

## Connect Supabase and Tigris

The live backend uses Supabase Auth, PostgreSQL/PostGIS, Realtime, and a Supabase Edge Function for private avatars in Supabase Storage or Tigris. The SQL migration enforces venue redaction, join and hosting limits, moderation thresholds, and chat expiry. The Kakkanad feed uses a fixed discovery center with distance filters. The public map uses approximate pins and OpenStreetMap raster tiles.

1. Enable email sign-in in Supabase Auth. Add `com.pokam.pokam://auth` to the allowed redirect URLs for the mobile app. Configure SMTP to send password reset links and email confirmations when enabled.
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

Email and password sign-up uses the project’s existing auto-confirm setting. Sending password reset and confirmation emails to the public requires SMTP. The cleanup job is inactive and requires approval because it permanently deletes expired chat messages and invitations.

This app targets the supplied AWS Ireland project (`eu-west-1`).

## Deployment status

The app opens an SMS draft addressed to the trusted contact when a member shares their check-in. Posting it requires the member to send it from their SMS app. Device push notifications and continuous location tracking are pending. Plan and chat availability is enforced by time in the API. Activating the cleanup schedule, production email delivery, production map tile hosting, and release signing remain deployment work. The current Android artifact is for testing.

See the [feature and operations guide](POKAM.md) for screen behavior, media handling, and product research.

## Testing the P0 increment

See the [implementation audit and rollout notes](POKAM.md#implementation-brief-audit-and-first-p0-increment) for version 0.3.0. The new lifecycle controls require the staged migration `20261219000100_eligibility_and_lifecycle.sql`. A live build pointed at the previous schema keeps the previous plan controls. No new provider key is required for this increment.

Run `flutter analyze` and `flutter test`. On an isolated migrated staging database run `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/eligibility_and_lifecycle.sql`. Test sign-in, birthday boundaries, withdrawal, host cancellation, refresh and access revocation with separate host and guest devices before approving a hosted rollout.
