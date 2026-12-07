# AlexLMP Account (optional authentication)
This feature does not change audio extraction, search, streaming, music provider credentials or the local library. It is not a streaming entitlement and cannot remove a provider's own requirements. No listening information is uploaded. Cloud sync is future work.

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
- Check account deletion and privacy-policy processes before inviting public users. Do not claim library synchronization is implemented.
