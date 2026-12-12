# Ostravistan Outlaws

Real-life missions for your crew. Send your friends dares, errands and pure chaos. They accept, upload photo or video proof, you approve, they earn XP and Ostra Dollars. It's a mobile-first progressive web app (PWA): it runs in the browser, installs to the home screen and works without an app store.

**Features:** email login, crews with invite codes and links, missions with difficulty, XP, cash, deadlines and categories, accept/decline, photo/video proof, approve/reject, live updates, a real map (OpenStreetMap) where you send friends to actual places with directions in Google or Apple Maps, activity feed, comments and reactions, weekly/all-time/hardest leaderboards, levels, achievements, random missions, a daily City Hall mission and a daily sport challenge for every player, partners and a couples leaderboard, a City Bank that creates Ostra Dollar codes, sound effects, installable app.

Open `index.html` without any setup and it runs in **demo mode** with sample players, so you can click around first.

---

## Setup (about 15 minutes, free)

You need a free [GitHub](https://github.com) account and a free [Supabase](https://supabase.com) account.

### 1. Create the Supabase project
1. In Supabase, click **New project**. Pick any name and region (Frankfurt is closest to Aachen), set a database password, and wait until it's ready.
2. Open **SQL Editor → New query**, paste the whole of `supabase/schema.sql`, and click **Run**. It should say "Success".
3. Open **Project Settings → API** and copy the **Project URL** and the **anon public** key.

### 2. Add your keys
Open `config.js` and paste both values:

```js
window.OUTLAWS_CONFIG = {
  supabaseUrl: "https://xxxxxxxx.supabase.co",
  supabaseAnonKey: "eyJhbGciOi..."
};
```

The anon key is designed to be public. The rules in `schema.sql` make sure every player only sees their own crew.

### 3. Put it on GitHub Pages
1. Create a new repository on GitHub, for example `ostravistan-outlaws`.
2. Upload all files from this folder, keeping the folder structure (`index.html`, `config.js`, `sw.js`, `manifest.webmanifest`, `.nojekyll`, `icons/`, `supabase/`).
3. In the repository go to **Settings → Pages**, choose **Deploy from a branch**, branch `main`, folder `/ (root)`, and save.
4. After a minute your app is live at `https://<your-username>.github.io/ostravistan-outlaws/`.

### 4. Tell Supabase where the app lives
In Supabase go to **Authentication → URL Configuration**:
- **Site URL:** `https://<your-username>.github.io/ostravistan-outlaws/`
- **Redirect URLs:** add `https://<your-username>.github.io/ostravistan-outlaws/**`

Without this step the login links in the emails won't open your app.

### 5. Play
1. Open the app, enter your email and a password, and tap **Create account**. In Supabase, turn off **Authentication → Sign In / Providers → Email → Confirm email** so no emails are needed.
2. Pick a username, colour and profile picture, then **start a new crew**.
3. Tap **Invite** to share the crew link or code with your friends. Anyone who opens the link signs in and lands straight in your crew.
4. Install it: on iPhone, open it in Safari → Share → **Add to Home Screen**. On Android, tap **Install** in the app or use the Chrome menu.

---

## Good to know
- **City Bank:** only the account `loui.recht@gmail.com` can create codes. To change who runs the bank, edit the email in the `is_bank` function in `schema.sql` and run it again.
- **Map:** map tiles and place search come from OpenStreetMap (tiles and Nominatim), free for small, non-commercial apps like this one.
- **Login emails:** Supabase's built-in email sender only allows a few emails per hour. That's fine for a group of friends. For more, add your own SMTP server under **Authentication → Emails → SMTP Settings**.
- **Free plan:** a free Supabase project pauses after a week without any use. Open the Supabase dashboard and click **Restore** to wake it up.
- **Uploads:** photos are shrunk before upload. Videos are uploaded as they are, up to 50 MB each.
- **Privacy:** uploaded proof photos are stored in a public bucket under random file names. Anyone with an image's exact link can open it, but nobody can list the files.
- **Updating:** change the files and push to GitHub. The app always loads the newest version when online. If you change `sw.js`, raise `VERSION` in it.
- **Notifications:** new missions, accepts and approvals pop up live while the app is open. Push notifications when the app is closed are not included.

## Files
| File | What it is |
|---|---|
| `index.html` | The whole app: screens, styles and logic |
| `config.js` | Your Supabase URL and key |
| `sw.js` | Service worker for offline start and fast loading |
| `manifest.webmanifest` | App name, colours and icons for installing |
| `icons/` | App icons |
| `supabase/schema.sql` | Database tables, security rules, realtime and storage setup |
| `supabase/add-bank-and-partners.sql` | Only for older databases: adds partners, City Bank codes and redemptions |
| `supabase/add-daily-missions.sql` | Only for databases created before daily missions: adds the column they need |
| `supabase/add-locations.sql` | Only for databases created before the real map: adds the place columns |
