# San Verano Roleplay — Community Portal

A static, GitHub Pages-compatible community forum using HTML, CSS, JavaScript and Supabase. No Node.js server, Express, SQLite, or always-on backend is required. Supabase provides authentication, Postgres, Row Level Security and the optional Discord Edge Function.

## Included

- Email one-time-password registration and sign-in (six-digit code, configured through Supabase email templates)
- Persistent Supabase sessions, editable usernames and profile colours
- Public forum, categories, discussion creation/edit/delete and replies
- Rules sections with administrator-managed database rules
- Private complaints (only the author and admins can read; admins update status)
- Private applications for department leadership, companies and gangs
- Administrator workspace for applications, complaints, discussions, rules and member roles
- Discord approval notification through a server-side Supabase Edge Function
- Responsive dark/light themes

## 1. Create and configure Supabase

1. Create a project at https://supabase.com/.
2. Open **SQL Editor**, create a new query, paste all of `supabase/schema.sql`, and run it.
3. Open **Project Settings → API**. Copy the Project URL and the `anon` / publishable public key. Never use the `service_role` key in the website.
4. Open `js/config.js` and replace `YOUR-PROJECT` and `YOUR_SUPABASE_ANON_PUBLIC_KEY` with those two public values.
5. In **Authentication → URL Configuration**, set the Site URL to your GitHub Pages URL, for example `https://YOUR-USERNAME.github.io/YOUR-REPOSITORY/`. Add that URL to Redirect URLs as well.
6. In **Authentication → Providers → Email**, enable email. Set email confirmation as desired. To use six-digit codes, edit the Supabase email confirmation template so it displays `{{ .Token }}` (not only a confirmation link). Keep the OTP length at 6 in Auth settings if your project exposes that option.
7. For passwordless sign-in, ensure email OTP sign-in is enabled. Registration uses Supabase Auth sign-up and verification. Supabase Auth handles duplicate email identities; do not create user rows directly.

**Email delivery note:** Supabase's default email service is rate-limited and intended for testing. For a real community, configure a trusted SMTP provider in Supabase Auth settings and test delivery, spam placement, and rate limits.

## 2. Upload to GitHub and enable Pages

1. Extract the ZIP.
2. Create a new GitHub repository.
3. Upload the contents of the `san-verano-roleplay` folder to the repository root (so `index.html` is at the root).
4. Commit the files.
5. In GitHub, open **Settings → Pages**. Under Build and deployment, choose **Deploy from a branch**, select `main` and `/ (root)`, then Save.
6. Wait for the Pages deployment and open the published URL.
7. Add the exact published URL to Supabase **Authentication → URL Configuration**.

This is a single-page site. Navigation uses URL hashes and does not require server-side rewrite rules.

## 3. Set up the first administrator safely

1. Register through the published website and verify the email code.
2. In Supabase Dashboard, open **Authentication → Users** and copy the UUID for your verified account.
3. Open **SQL Editor** and run this statement after replacing the UUID:

```sql
update public.profiles
set role = 'admin'
where id = 'PASTE-YOUR-AUTH-USER-UUID-HERE';
```

4. Sign out and sign back in, or refresh the page. The Administration link should appear.

Only a Supabase project owner/operator with SQL access can perform the first promotion. The public website has no self-promotion action. After bootstrap, administrators can promote or demote other members from Administration → Members. Database policies enforce that permission.

## 4. Optional Discord notifications

The website never contains the Discord webhook URL or service-role key.

Deploy the Edge Function `supabase/functions/application-approved/index.ts` as `application-approved` in your Supabase project. You can deploy with the Supabase CLI from a trusted development environment or use the Supabase Dashboard's Edge Functions editor. Configure these Edge Function secrets:

- `SUPABASE_URL` — project URL
- `SUPABASE_ANON_KEY` — public anon key
- `SUPABASE_SERVICE_ROLE_KEY` — secret service-role key (server-side secret only)
- `DISCORD_WEBHOOK_URL` — private Discord webhook URL
- `DISCORD_APPLICATION_PING_ROLE_ID` — numeric Discord role ID to mention (optional)

Keep JWT verification enabled for this function. It independently verifies the caller's Supabase access token and checks the caller's database role before sending. The function also verifies that the requested application is already approved. The client calls it after an admin changes an application to approved.

To obtain a role ID, enable Developer Mode in Discord, right-click the application ping role and copy its ID. The bot/webhook integration must have permission to post in the selected channel. Do not paste the webhook URL into `config.js`, HTML, or JavaScript.

## 5. Important configuration and operations

- `js/config.js` contains only the public Supabase URL and anon key. These are expected to be visible in a static website; Row Level Security is the security boundary.
- Never expose `service_role`, database passwords, SMTP credentials, or Discord webhook secrets.
- Set sensible Auth rate limits and SMTP settings in Supabase.
- Keep a project owner account secure with multi-factor authentication.
- Back up the database and review administrator access regularly.
- Profile email addresses are not exposed by the public profile SELECT grants. Public profile fields are username, role, colour and creation date. The owner/admin permissions are enforced by RLS and column-level grants.
- The rules page has built-in starter text if the database has no rules. Admins can add database-managed rules in Administration → Rules.
- The site uses Google Fonts and the Supabase JS CDN; those services must be reachable by visitors.

## 6. Verification checklist

Before opening to the public:
- Register a test member and verify the six-digit email code.
- Confirm duplicate registration is rejected by Supabase Auth.
- Sign in and test creating a discussion and reply.
- Test that a member sees only their own complaints and applications.
- Promote a test administrator using the SQL bootstrap procedure.
- Test admin moderation and member role changes.
- Test Edge Function notification in a private Discord test channel.
- Test the published GitHub Pages URL on desktop and mobile.

## Project structure

```text
san-verano-roleplay/
├── index.html
├── styles.css
├── js/
│   ├── app.js
│   └── config.js
└── supabase/
    ├── schema.sql
    └── functions/
        └── application-approved/
            └── index.ts
```

## Limitations to understand

GitHub Pages hosts static files only. Authentication, database security and private records are provided by Supabase, not by GitHub Pages. Discord delivery requires the Edge Function to be deployed and its secrets configured. A public forum cannot be fully exercised until you connect a real Supabase project and configure email delivery.
