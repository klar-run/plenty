# Releasing Plenty

A release is a signed, notarized `Plenty.dmg` attached to a GitHub release. The website's
Download buttons always fetch the newest one:
`https://github.com/klar-run/plenty/releases/latest/download/Plenty.dmg`

- App: https://github.com/klar-run/plenty
- Website: https://gitlab.com/salehy/plenty-site, deployed on Vercel at https://plenty.klar.run

## Setting up a Mac (once per Mac)

Any Mac works, as long as it has these six things.

### 1. Xcode

Full Xcode 16 or later, not just the Command Line Tools: the universal (Apple silicon + Intel)
build needs it. Open it once to accept the licence.

### 2. The Developer ID certificate, with its private key

Signing uses **Developer ID Application: QuattroTech OU (Q7Y7BNH2BT)**. Check whether this Mac
has it:

```sh
security find-identity -v -p codesigning
```

If it's not listed, copy it from a Mac that has it:

1. On the Mac that has it, open **Keychain Access** → **login** keychain → **My Certificates**.
2. Right-click **Developer ID Application: QuattroTech OU** → **Export…** → save as `.p12`
   with a strong password. It must show a disclosure arrow with a private key under it; a
   certificate without its key can't sign.
3. Move the `.p12` to the other Mac (AirDrop or a USB stick, not email or chat), double-click
   it and enter the password.
4. Delete the `.p12` file on both Macs. Anyone with it can sign apps as your company.

Or create a second certificate instead: Xcode → Settings → Accounts → your team → Manage
Certificates → **+** → Developer ID Application. This needs the Account Holder role, and Apple
allows only a few Developer ID certificates per team, so copying is usually better.

### 3. Notarization credentials

Create an app-specific password at https://account.apple.com (Sign-In and Security →
App-Specific Passwords). You can reuse one you already made. Then:

```sh
xcrun notarytool store-credentials headroom-notary --apple-id YOUR_APPLE_ID --team-id Q7Y7BNH2BT
```

It's stored in that Mac's Keychain. `scripts/release.sh` uses the profile name `headroom-notary`
(named before the app was renamed; set `NOTARY_PROFILE` to use another).

### 4. GitHub

```sh
brew install gh
gh auth login                  # an account that can push to klar-run
git clone git@github.com:klar-run/plenty.git
```

### 5. Finder control (for the install window)

`release.sh` asks Finder to lay out the disk image's window (background, icon positions,
window size). macOS must allow the app you run it from to control Finder. Run once:

```sh
osascript -e 'tell application "Finder" to get name of startup disk'
```

Click **Allow** if asked. If it fails with `-1743`, turn it on in System Settings → Privacy &
Security → Automation → your terminal app → Finder.

The window's background is drawn by `scripts/make-dmg-background.swift`; its layout (660×400,
icons at 170 and 490) must match the Finder step in `release.sh`.

### 6. The website (only if you'll update it from this Mac)

```sh
git clone git@gitlab.com:salehy/plenty-site.git
cd plenty-site
npx vercel login
npx vercel link --project plenty-site --scope salehys-projects
```

## Making a release

From the `plenty` folder, for example for 0.1.1:

```sh
# 1. Set the version (also bumps the build number)
scripts/set-version.sh 0.1.1

# 2. Write the release notes (copy the last one as a starting point)
cp docs/releases/0.1.0.md docs/releases/0.1.1.md   # then edit it

# 3. Commit
git add -A && git commit -m "Plenty 0.1.1" && git push

# 4. Build, sign, notarize, staple (runs the tests first; notarizing takes a few minutes)
scripts/release.sh

# 5. Publish
gh release create v0.1.1 build/Plenty.dmg --title "Plenty 0.1.1" --notes-file docs/releases/0.1.1.md
```

`release.sh` prints the disk image's SHA-256 at the end. Put it at the bottom of the release
notes, as 0.1.0 does (`gh release edit v0.1.1 --notes-file …` after adding it).

### How users hear about it

Plenty 0.3.0 and later ask GitHub for the latest release (`releases/latest`) once a day, and
show "Plenty x.y.z is out" in the sidebar with the release notes and a Download button. For
that to work:

- **Tag `vX.Y.Z`** and keep it numeric (`v0.3.1`, not `v0.3.1-fix`): it's compared with the
  app's version part by part.
- **Name the asset `Plenty.dmg`.** Download fetches it directly.
- **Don't publish it as a draft or pre-release** until it should reach everyone. GitHub's
  "latest" skips both, so a pre-release is a safe way to test the download first.
- **The release notes are what users see in the app.** Headings, bullets and **bold** show; the
  `SHA-256` line is left out there.

To see the update UI without publishing anything:
`PLENTY_UPDATE=9.9.9 PLENTY_UPDATE_SHEET=1 swift run Plenty`.

### Update Homebrew

In `homebrew-tap/Casks/plenty.rb` (https://github.com/klar-run/homebrew-tap), set
`version` and `sha256` to the new values, then commit and push. Users get it with `brew upgrade`.

### Update the website

Nothing to do for the version: the page reads the newest release from GitHub (cached for a day
per visitor). The version written in `plenty-site/index.html` is only the fallback when GitHub
can't be reached, so update it when convenient (search for `data-latest-version`), then:

```sh
git commit -am "Plenty 0.1.1" && git push
npx vercel deploy --prod
```

Pushing to GitLab doesn't deploy by itself yet. To make it automatic, connect GitLab under
Vercel → Account Settings → Authentication, then run `npx vercel git connect` in the site folder.

### Check it

1. Download from https://plenty.klar.run, open the disk image and drag Plenty to Applications.
2. It opens without a Gatekeeper warning, and Plenty → About Plenty shows the new version.

## Choosing the version number

- **0.1.0 → 0.1.1** for fixes only.
- **0.1.0 → 0.2.0** for new features.
- **1.0.0** when the PRD's first public milestone is done.

## When something goes wrong

| Message | What to do |
|---|---|
| `No Keychain password item found for profile: headroom-notary` | Do setup step 3 on this Mac. |
| `no identity found` or `The specified item could not be found in the keychain` | The certificate or its private key is missing: setup step 2. |
| Notarization status `Invalid` | `xcrun notarytool log <submission id> --keychain-profile headroom-notary` shows why. |
| `Your cache folder contains root-owned files` (npx) | `sudo chown -R $(id -u):$(id -g) ~/.npm` |
| `Not authorized to send Apple events to Finder (-1743)` | Do setup step 5 on this Mac. |
| `gh release create` says the tag exists | That version was already released: set a new version. |
