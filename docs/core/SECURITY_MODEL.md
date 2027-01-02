# Security & Authentication Model

## Overview
Financial OS uses a comprehensive security model protecting data at rest, in transit, and via access control.

## 1. Authentication
*   **Provider**: Supabase Auth (JWT).
*   **Session Management**:
    *   Tokens stored in `flutter_secure_storage` (Android: Keystore-backed encryption, iOS: Keychain).
    *   Auto-refresh via Supabase SDK.
    *   **Web Storage & XSS Threat Model**: On Web platform, full Supabase session JWT tokens are stored in browser `localStorage`.
        *   *Risk*: `localStorage` is accessible by any JavaScript running in the same origin. An XSS vulnerability could allow an attacker to read the token and perform account takeover.
        *   *Mitigation & Blast Radius Reduction*:
            1. Sessions are explicitly cleared from `localStorage` immediately on user logout (`removePersistedSession`).
            2. Console logging of session existence or tokens in web storage adapter (`WebLocalStorage`) is strictly removed.
            3. A Content Security Policy in `web/index.html` allows scripts only from the app's own origin and `www.gstatic.com` (CanvasKit). A `<meta>` policy cannot set `frame-ancestors`; that needs a response header, which `nginx.conf` sends and the Vercel deployment does not.
*   **App lock**: After five wrong PINs each further attempt waits longer. The wait is kept in secure storage, so restarting the app does not clear it (`lib/core/auth/pin_guard.dart`).

## 2. Authorization (RLS)
Supabase Row Level Security (RLS) policies enforce access control at the database level.
The policies live in `supabase/migrations`; `20270101000001_security_hardening.sql` holds the current version. The files in `supabase/rls` are superseded and must not be run.

| Table | Read | Write |
| :--- | :--- | :--- |
| `profiles` | Own row. Group members see only each other's name and UPI id, through a function | Own row |
| `groups` | Members | Create: any signed-in user. Change or delete: admins |
| `group_members` | Members of the group | Join: through an invite only. Change or remove: admins. Leave: yourself |
| `group_invites` | Admins | Admins |
| `expenses`, payers, splits | Members | Members who are not viewers. Delete an expense: its creator or an admin |
| `settlements` | Members | The payer, for a positive amount |

*   `SECURITY DEFINER` functions bypass these policies, so each one must check the caller itself and set `search_path`. `EXECUTE` is granted only to the roles that need it.
*   The `receipts` and `settlement_proofs` storage buckets are private. The database stores paths, not links. No screen shows these files yet; one that does must ask for a signed URL.
*   Edge functions accept browser calls only from the origins in the `ALLOWED_ORIGINS` secret (comma separated).

The Deploy Web workflow applies migrations and then deploys the functions, once it is set up as described in [DEPLOYMENT.md](DEPLOYMENT.md).

## 3. Data Protection
*   **Local Storage (Hive)**:
    *   Hive boxes are encrypted using AES-256 if the device supports secure storage.
    *   Encryption keys are generated and stored securely via `flutter_secure_storage`.
    *   `HiveKeyCorruptionException` (unreadable or missing key) stops startup on a recovery screen. Local data is deleted only if the user chooses to reset.
    *   Logging out keeps the encryption key, so data that has not synced yet is not lost.
    *   Backup files are encrypted with a key derived from the user's password (PBKDF2, 210,000 rounds) and authenticated, so a modified file is rejected.
    *   Cloud backups are protected in transit and by row level security, but not end-to-end encrypted: whoever runs the database can read them. Each person can store at most 8 MB per copy and about ten copies.
*   **Network**:
    *   All communication over HTTPS (TLS 1.2+).
    *   Supabase API keys (Anon key) are safe to expose in client code, but Service Role keys are **strictly forbidden**.

## 4. PII Handling
*   **Logging**:
    *   `print()` is forbidden in production code.
    *   `GoRouterObserver` logs the type of a route's arguments, never their value.
    *   User IDs (UUIDs) are allowed in logs for debugging but names/emails are redacted.
*   **Crash Reporting**:
    *   Ensure no PII is sent to crash reporting services (e.g., Sentry/Firebase) unless explicitly consented.

## Payments and accounts
*   Only the service role writes `subscriptions`, `billing_customers` and `billing_prices`. Users read their own plan and the prices on sale.
*   `stripe-webhook` runs without a Supabase token (`verify_jwt = false`). It trusts a call only if Stripe signed it in the last five minutes.
*   Pro is checked on the device. A feature that costs money to run must check `subscriptions` in its edge function.
*   `delete-account` ends the plan, erases the profile and disables the sign-in. Shared expenses stay under "Deleted user", because they are also other people's records.
