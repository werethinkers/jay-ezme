# KeyDo — local build and release setup

Any authorised developer can build, sign, notarise and publish a KeyDo release from their Mac. The app is built and signed locally; GitHub only hosts the release assets and the update feed.

---

## What you need

| Requirement | Why |
|---|---|
| Mac with Xcode Command Line Tools | Swift compiler (`xcrun swiftc`) |
| Developer ID Application certificate | Code-signing — Gatekeeper |
| Apple ID on the `PY9D2VJ6VQ` team | Notarisation — removes the malware warning |
| App-specific password for that Apple ID | `notarytool` keychain credential |
| `gh` CLI authenticated with GitHub | Creating releases and pushing |
| Push access to `werethinkers/jay-ezme` | Writing releases and `update/latest.json` |

---

## One-time setup (per machine)

### 1 — Xcode Command Line Tools

```bash
xcode-select --install
```

### 2 — Import the Developer ID certificate

Get the `.p12` file and its password from the team (password manager / Slack).

```bash
# Double-click the .p12 or import via Keychain Access → File → Import Items
# Then verify it landed:
security find-identity -p codesigning -v | grep "Developer ID Application"
```

You should see:
```
"Developer ID Application: abhijay jain (PY9D2VJ6VQ)"
```

### 3 — Store notarisation credentials

Generate an **app-specific password** at [appleid.apple.com](https://appleid.apple.com) → Sign-In and Security → App-Specific Passwords. Name it something like `KeyDo Notarization`.

```bash
xcrun notarytool store-credentials "KeyDoNotarization" \
  --apple-id "YOUR_APPLE_ID@email.com" \
  --team-id "PY9D2VJ6VQ" \
  --password "xxxx-xxxx-xxxx-xxxx"
```

Verify it works:
```bash
xcrun notarytool history --keychain-profile "KeyDoNotarization" --limit 1
```

### 4 — Install and authenticate the GitHub CLI

```bash
brew install gh
gh auth login
# Choose: GitHub.com → HTTPS → Authenticate with browser
```

Verify:
```bash
gh auth status
```

### 5 — Clone the repo (if you haven't already)

```bash
git clone https://github.com/werethinkers/jay-ezme.git
cd jay-ezme
```

---

## Releasing

```bash
cd /path/to/jay-ezme
./release.sh
```

The script will:
1. Pull the latest from `origin/main` (prevents build-number collisions)
2. Auto-increment the build number from `update/latest.json`
3. Compile, sign and notarise the app locally
4. Create a GitHub release with the zip
5. Update `update/latest.json` and push to `main`

Installed copies of KeyDo pick up the new build through "Check for updates" within an hour.

---

## Customising without editing the script

If your keychain profile or signing identity has a different name, set env vars before running:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARIZATION_PROFILE="MyNotarizationProfile" \
./release.sh
```

---

## Rules

- **One release at a time.** The script pulls before computing the build number, but coordinate with the team (Slack/chat) so two people don't start `./release.sh` within the same minute.
- **Write the release notes first.** Edit `app/RELEASE_NOTES.md` before running. That file is what users see in the update window and on the GitHub release.
- **Don't bump `app/VERSION` unless it's a real new version.** The build number is auto-incremented; the version number is changed manually for significant releases.
- **Never put the signing cert, p12, or any secret in the repo.**

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `security: SecKeychainSearchCopyNext` / cert not found | Re-import the p12; make sure it's in the login keychain |
| `notarytool: keychain profile not found` | Re-run step 3 above |
| `gh: not logged in` | Run `gh auth login` |
| `git push rejected` | The script retries 3 times; if all fail, run `git pull --rebase origin main && git push` manually |
| Two devs get the same build number | The second `gh release create` will fail (tag exists). The second dev should pull, re-run `./release.sh` — the build number will be correct now |
