# KeyDo Dev (branch `arinjay-dev`)

Arinjay Jain's standalone copy of KeyDo. Nothing here releases to real users.

## Rules
- Work on `arinjay-dev` only. Never push to `main`, and never merge this branch into `main`
  (it carries dev-only settings). To hand a feature back, cherry-pick that feature's commits.
- Never use the production database, signing certificate or Apple credentials.

## Get your own copy (once)
1. On github.com/werethinkers/jay-ezme press **Fork**, and untick "Copy the main branch only".
2. Then:

       git clone https://github.com/YOUR-GITHUB-NAME/jay-ezme.git
       cd jay-ezme
       git switch arinjay-dev

You need an Apple silicon Mac on macOS 14 or later with Xcode command line tools.
Push only to your fork. To hand a feature back, open a pull request with just that feature's
commits on a branch made from `main`.

## Set up the separate database (once)
1. Create a free project at supabase.com under your own account.
2. In its SQL editor, run `backend/dev-setup.sql`.
3. Put the project URL and publishable key in `app/Sources/EzMe/EzMeUpdater.swift`
   (`supabaseURL`, `supabaseKey`). Never put a service role key in the repo.
4. For Apple or Google sign-in, add `keydodev://auth/callback` under Authentication → URL Configuration.

## Build and run
    ./app/build.sh && open app/build/KeyDoDev.app

The app is "KeyDo Dev" (`com.ezme.mac.arinjay`) with its own data folders, keychain entry and
URL scheme, so it can sit next to the real KeyDo. It is ad-hoc signed and does not self-update.
macOS will ask for Accessibility and other permissions separately. Quit the real KeyDo while
testing, or both will react to the backslash shortcut.

## Still shared with production
- The ezyourlife.com connection (`EzMeEzyourlife.swift`) is the live service. Use a test account.
- Guide pictures and the pricing link load from ezme.ezyourlife.com (read only).
