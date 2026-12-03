<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/Brand/logo-on-dark.png">
    <img src="Resources/Brand/logo-on-light.png" alt="Plenty" width="420">
  </picture>
</p>

<p align="center">
  <strong>An honest Mac cleaner.</strong> Plenty measures first, fixes only what's actually wrong,<br>
  and moves what it cleans to the Trash so you can put it back.
</p>

<p align="center">
  <a href="https://github.com/klar-run/plenty/releases/latest/download/Plenty.dmg"><strong>Download Plenty</strong></a>
  &nbsp;|&nbsp;
  <a href="https://plenty.klar.run">Website</a>
  &nbsp;|&nbsp;
  <a href="https://github.com/klar-run/plenty/releases">Release notes</a>
</p>

<p align="center">
  <img src="docs/screenshots/overview.jpg" alt="Plenty's Overview: 'Nothing is slowing this Mac down', with a segmented disk meter and cards for memory, swap, the busiest app and background items." width="860">
</p>

## Install

- **Download** [Plenty.dmg](https://github.com/klar-run/plenty/releases/latest/download/Plenty.dmg),
  open it and drag Plenty to Applications.
- **Or with Homebrew:**
  ```sh
  brew install --cask klar-run/tap/plenty
  ```

For macOS 14 or later, on Apple silicon and Intel. Signed and notarized by Apple.

## Why Plenty

Most cleaners sell a feeling. Plenty leaves out the tricks that make a Mac look cleaner
without making it better:

- **No health score.** You get gigabytes and percentages you can check in Finder and Activity
  Monitor.
- **No "free up RAM" button.** Purging memory makes a Mac slower for a while. Plenty shows
  which app is using memory, and measures what quitting it actually freed.
- **Fixes only what's wrong.** If your disk and memory are fine, it says so, and says that
  cleaning won't make your Mac faster.
- **Undo by default.** Cleanups go to the Trash, and History restores any item with one click.
- **Private.** No account and no analytics. The only time Plenty goes online is to ask GitHub
  whether a new version is out (daily by default; weekly or never in Settings → General).

## What it does

| | |
|---|---|
| <img src="docs/screenshots/memory.jpg" alt="Memory page: memory in use split into apps, compressed and available, with the apps using the most and a Quit button for each."> | <img src="docs/screenshots/cleanup.jpg" alt="Cleanup page: what can be removed safely, split into app caches and app logs, with what removing each costs."> |
| **Memory:** pressure, compressed memory and swap, and the apps using the most. | **Cleanup:** app caches, logs, old crash reports and broken leftovers, each with what you'll notice after it's gone. |

- **Overview:** one sentence on whether anything is slowing your Mac down, and the numbers
  behind it.
- **Large Files:** your own files over 100 MB, with Quick Look, Show in Finder and Move to Trash.
- **History:** every cleanup, with Restore, and the Trash size with Empty Trash.
- **Never clean these apps:** pick apps in Settings and Plenty leaves their files alone.
- **Updates:** when a new version is out, Plenty says so in the sidebar, with its release notes
  and a Download button. Plenty → Check for Updates… checks at once.

Found a problem? [Open an issue](https://github.com/klar-run/plenty/issues/new).

## How it stays safe

1. **Allow-list only.** The scanner looks at seven fixed folders and offers only their direct
   children. See `Scanner.root(for:)`.
2. **Rules database.** `Sources/PlentyCore/Rules/BuiltInRules.swift` holds the deny-list, cache and
   log exclusions (Apple's caches, Spotify, dev tool caches), app aliases and cost labels. It is
   compiled into the signed binary.
3. **Path guard.** Before every delete and every restore, the path is re-resolved (symlinks
   included). It must be a direct child of its category's folder and must not resolve into a
   protected location. A symlink in Caches that points at ~/Documents is refused (there's a test
   for this).
4. **Delete-time checks.** An item is skipped if it changed since the scan, if its app is open,
   or if it's already gone. Open apps can be quit (with consent) and reopened afterwards.
5. **Undo by default.** Items go to the Trash and can be restored from History. Deleting
   permanently is an explicit opt-in per clean. Emptying the Trash is labelled as permanent.
6. **Honest numbers.** Freed space is the measured change in the volume's available space. When
   that's less than the files' size (Trash, APFS clones, snapshots), the result sheet says why.

## For developers

- Product requirements: [PRD.md](PRD.md)
- Brand: [BRAND.md](BRAND.md)
- Research on how CleanMyMac cleans safely: [research/cleanmymac-safe-cleaning.md](research/cleanmymac-safe-cleaning.md)

### Status: version 0.1.0 (PRD milestone M1)

| PRD feature | State |
|---|---|
| **F1 Diagnose**: disk, memory pressure, swap, CPU by app, background items, plus a verdict with evidence | ✅ |
| **F2 Safe Cleanup**: app caches, app logs, old crash reports, incomplete downloads, damaged preference files, broken launch agents, Trash | ✅ Safe tier only |
| **F7 Undo**: Move to Trash by default, restore from History, "Free Space" to purge | ✅ via the Trash (no separate quarantine folder yet) |
| **F8 Results**: before and after disk space, measured, not summed | ✅ |
| **F3 Large Files**: your own files over 100 MB (adjustable). Never apps, app data, hidden folders or packages. Move to Trash one by one with Undo, Quick Look, and an iCloud warning | ✅ (list view; visual map later) |
| **Memory**: pressure, compressed memory and swap, apps ranked by memory, Quit with the freed amount measured. No "purge" (see PRD §9) | ✅ |
| F2 Review tier and developer pack (Yarn, Xcode, Docker…) | M2 |
| F4 Background Items manager, F5 Process actions | M3 (Overview already offers right-click Quit) |
| Privileged helper, system caches, F6 Uninstaller | M4 |
| Signed remote rules updates, "This broke something" reports | M5 |

### Build and run

Requires macOS 14+ and Xcode 16+ (Swift 6 toolchain).

```sh
swift test                 # safety, Trash and layout tests
scripts/build-app.sh       # → build/Plenty.app (ad-hoc signed)
open build/Plenty.app
```

During development you can also run `swift run Plenty`. In debug builds,
`PLENTY_ROUTE=cleanup` opens straight into a (read-only) scan.

### Releasing

The version lives in `Resources/Info.plist` and shows in Plenty → About Plenty.
[docs/RELEASING.md](docs/RELEASING.md) has the full steps: setting up a Mac (including another
Mac), building, notarizing, publishing on GitHub and updating the website.

### Known gaps (v0.1)

- **No open-file check yet.** Only the "app is open" check is done. A cache used by a background
  daemon of a closed app could still be removed. That's low risk, because caches are recreatable,
  but it doesn't yet meet PRD §7.2.
- **Restoring needs Full Disk Access on some systems**, because macOS protects `~/.Trash`. The
  app says so and points to Finder's Put Back instead.
- **Process list covers your own processes only.** System daemons owned by root aren't shown
  (no privileged helper yet).
- **Disk thresholds are heuristics** (below 20 GB, or 10% on small disks) until the PRD §12
  benchmarks are done.
- `scripts/build-app.sh` makes an ad-hoc signed build for local use. Releases are signed and
  notarized by `scripts/release.sh`.

### Layout

```
Sources/PlentyCore/      No UI. Everything that measures or touches files.
  Rules/                   Rules + PathGuard (deny-list, direct-child check)
  System/                  Disk, memory, process sampling, launch items, permissions
  Cleanup/                 Scanner, Cleaner (delete/restore/purge), history store
  Diagnosis/               Findings with evidence, no scores
Sources/Plenty/          SwiftUI app (Overview, Cleanup, History, Settings)
Tests/PlentyCoreTests/   Safety tests (path guard, scanner, cleaner, Trash)
Tests/PlentyAppTests/    Layout tests for the app
scripts/                   build-app.sh, make-icon.sh/.swift
```

## Contributing

Issues and pull requests are welcome. Anything that deletes files needs a test in
`Tests/PlentyCoreTests` that runs it against a fake home folder (see `FakeHome` in
`SafetyTests.swift`).

## License

[MIT](LICENSE). Hubot Sans and Lucide icons keep their own licences; see
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
