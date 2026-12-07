# AlexLMP Account (optional authentication)
This feature does not change audio extraction, search, streaming, music provider credentials or the local library. It is not a streaming entitlement and cannot remove a provider's own requirements. Optional cloud backup uploads selected library metadata and activity only after consent.

## Configure a project
1. An eligible project owner creates an AlexLMP Supabase project on the Free plan. Review the provider's terms and privacy requirements before public launch.
2. In Supabase Authentication > URL Configuration, allow the exact redirect `com.alexlmp.app.revived://account-callback`. Set Site URL to your legitimate project website.
3. Enable email/password authentication with email confirmation. Configure production SMTP and rate limits before public use. The default Supabase mail service has restrictive quotas and recipient restrictions.
4. In Google Auth Platform, configure the OAuth consent screen for AlexLMP Revived, including the actual home page, privacy policy and test users. Create a Web application OAuth client with the Supabase Google provider callback URL (usually `https://PROJECT_REF.supabase.co/auth/v1/callback`) as an authorized redirect URI.
5. Enable Google in Supabase Authentication > Providers, adding the Google client ID and secret **only in Supabase**. The app asks for identity scopes (openid, email, profile), not YouTube access.
6. In GitHub repository Settings > Secrets and variables > Actions > Variables, set `ALEX_AUTH_URL` to the HTTPS project URL and `ALEX_AUTH_PUBLIC_KEY` to the project publishable or legacy anon key. Never put a secret/service-role key or Google client secret in the APK or repository. Build again.

## Test before merging
- Build without variables: account page shows unavailable, local playback and provider playback work as before.
- Build with variables: email sign-up, verification, sign-in, password reset and Google browser sign-in return to the app; test cold and warm app launch. For password reset, reopen Settings > AlexLMP Account after following the email link.
- Verify restored session after restarting; sign out of AlexLMP and confirm provider sessions and local playlists are unchanged.
- Test cancellation, no network, expired session, and incorrect credentials.
- Check account deletion and privacy-policy processes before inviting public users. This is a backup/restore preview, not live multi-device merge.

## Cloud backup
Run `supabase/alex_library.sql` once in the project SQL editor before testing. The table is private to its owner through RLS; writes are authenticated and revision-checked. In Settings > AlexLMP Account, enable automatic backup. The first backup is immediate, then changes are checked each minute while the app is running. On another device sign in, choose Restore cloud library and confirm; if an existing backup is found enabling backup will not overwrite it. Restore replaces streaming metadata and activity, not audio. Local tracks are device-specific, local paths and source URLs are omitted. No provider credentials are uploaded. Test conflict, sign-out, account switching, failed requests, and a two-account isolation check. Automatic backups pause on sign-out, restart or conflict; enable again or restore. Do not enable in a public release before reviewing privacy, deletion and retention.

Preview limitations: only portable yt_/td_ track IDs and per-day streaming counts/time are backed up. Device-only audio and likes are not synced, nor are hourly totals, custom cover files, or provider-only playlists. TIDAL IDs are backed up, but track resolution is still dependent on the existing provider and its library refresh. The local library is shared on a device; do not enable backup for a different account unless you intend to share the currently visible library with that account. This is not a conflict-free merge or account-isolated local profile.
