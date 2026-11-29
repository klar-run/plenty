# PRD: mac-cleaner: Safe Cleanup That Measurably Helps Performance

| | |
|---|---|
| **Status** | Draft v0.1 |
| **Date** | 2026-11-29 |
| **Scope** | Cleanup and the performance problems cleanup can actually fix. Malware, VPN, app updater and similar extras are out of scope. |
| **Input** | [research/cleanmymac-safe-cleaning.md](research/cleanmymac-safe-cleaning.md) |

---

## 1. Problem

Mac cleaners sell "speed" they mostly can't deliver. On a modern Mac with plenty of free space, deleting caches doesn't make anything faster. Caches *are* the speed-up, and rebuilding them makes things temporarily slower. Users still have real problems, though:

1. **The disk is nearly full.** macOS needs free space for swap, APFS snapshots, updates and caches. When space runs low, the Mac really does slow down, apps get killed ("Your system has run out of application memory"), and updates fail.
2. **Background load.** Leftover launch agents and daemons and forgotten login items use CPU, memory and battery every day.
3. **Runaway processes.** One app or helper stuck at 100% CPU feels like "my Mac is slow".
4. **Fear of deleting the wrong thing.** Users don't know what's safe to remove, and existing tools don't offer an undo.

**Our position:** measure first, fix only what is actually wrong, prove the result with before/after numbers, and make every action undoable.

---

## 2. Product principles (the "no BS" rules)

1. **Every claim is a measurement.** We never show a "speed score" or say "your Mac is now 2x faster". We show disk free, memory pressure, swap and CPU, before and after.
2. **We tell you when cleaning won't help.** If the disk has plenty of free space, the app says *"Cleaning will free space, but it won't make this Mac faster."*
3. **We report freed space honestly.** Freed space is measured as the change in the volume's free space, not the sum of file sizes. APFS clones, hard links and local snapshots mean that deleting a file often frees less than its size, sometimes nothing.
4. **Every item shows what it costs to remove.** For example, a browser cache costs *"next page loads are slower"* and Xcode DerivedData costs *"the next build takes longer"*.
5. **Undo is the default.** Nothing is permanently deleted until a retention window passes, except where the user explicitly chooses permanent deletion.
6. **No scare tactics.** We don't inflate "junk found" numbers, show red warnings for normal caches, or send nag notifications.
7. **The cleaner itself is lightweight.** No resident background daemon by default. The app does nothing when it isn't open.

---

## 3. Target users

| Persona | Pain | What they need |
|---|---|---|
| **Low-storage user** (256 GB MacBook Air) | Constant "disk almost full" warnings, slowdowns, failed macOS updates | Find the big, safe wins fast, with a clear answer to "what's eating my disk" |
| **Developer** | Xcode, simulators, Docker, npm, Gradle and Homebrew caches grow to tens of GB | Developer-aware cleanup with accurate rebuild-cost labels |
| **"My Mac is slow" user** | Vague slowness, wants it fixed | A diagnosis that names the actual cause, even when the cause isn't junk |

---

## 4. Goals and non-goals

### Goals (v1)
- G1: Diagnose the real cause of slowness or low space in under 30 seconds.
- G2: Reclaim space safely, with zero reported data-loss incidents.
- G3: Measurably reduce background load by disabling unneeded background items, reversibly.
- G4: Make every cleanup action recoverable for 7 days.
- G5: Keep the cleaner fast and light: a scan finishes in under 20 s on a typical 500 GB SSD, and the app uses no CPU when closed.

### Non-goals
- Malware scanning, VPN, app updating, privacy/history wiping, and duplicate-photo AI.
- iOS, Windows, or iCloud cleanup in v1.
- Fully automatic cleaning without review, except an opt-in Safe-tier schedule (see F2).

---

## 5. What actually affects Mac performance

This table drives the feature set. If something has no real effect, we don't build it.

| Factor | Real effect on speed? | What we do |
|---|---|---|
| **Low free disk space** (below ~10% or ~20 GB; a heuristic we will validate) | **Yes.** It limits swap, snapshots and updates, and leads to app kills and stalls. | Detect it, rank the biggest safe wins, and reclaim space |
| **Memory pressure / swap use** | **Yes.** Heavy swapping is the most common real cause of slowness. | Show memory pressure and swap, name the top memory users, and suggest quitting or reviewing them. We *never* "free RAM". |
| **Runaway CPU process** | **Yes** | Show it with a one-click Quit, and flag repeat offenders |
| **Background items** (launch agents/daemons, login items) | **Yes**, mostly on battery, memory and startup | List them with their resource use and let the user disable them reversibly |
| **Orphaned agents from uninstalled apps** | **Yes**, small but continuous | Detect broken or orphaned agents and offer to disable or remove them |
| **Local Time Machine snapshots** | Indirect: they hold onto "deleted" space | Show the space held by snapshots and offer to thin them |
| **Spotlight reindexing** (`mds_stores`) | Temporary | Explain it ("indexing, will finish") and don't touch it |
| **Caches with plenty of free disk** | **No**, and it's negative right after cleaning | Treat them as space-only and label the rebuild cost |
| **"RAM cleaning" / `purge`** | **No**, and it's negative because it forces reloads | Never built |
| **Repairing disk permissions** | **No**. It has been obsolete since macOS 10.11 because of SIP. | Never built |
| **Flushing DNS / running "maintenance scripts"** | **No** speed effect | Not offered as a speed fix. DNS flush may appear later under "Fix network issue". |
| **Removing language files or thinning universal binaries** | **No** speed effect, and it breaks code signatures | Never built (see §9) |
| **Defragmenting the SSD** | **No** | Never built |

---

## 6. Features

### F1: Diagnose (the home screen)
Read-only, no permissions needed for the basics, done in 5–30 s.

**Measures:**
- Disk: total, free, "available for important usage" (includes purgeable space), and space held by snapshots.
- Memory: memory pressure level, swap used, and the top 5 processes by memory.
- CPU: the top 5 processes over a 10-second sample, flagging anything above 80% sustained.
- Background items: count of launch agents, daemons and login items, flagging broken or orphaned ones.

**Output:** one verdict with its evidence, for example:
- 🔴 *"Disk is 96% full. This is likely slowing your Mac. 38 GB can be safely reclaimed."*
- 🟠 *"Memory pressure is high: 9 GB in swap. Top users are Chrome (6.1 GB) and Docker (4 GB)."*
- 🟢 *"Nothing is slowing this Mac down. You can still free 14 GB, but it won't change speed."*

**Acceptance:**
- The verdict always cites the metric behind it.
- "Nothing is wrong" is a valid and common verdict.

### F2: Safe Cleanup engine
Scans known categories only, using an allow-list. Every candidate is checked against the rules database (§7).

**Three tiers:**

| Tier | Pre-selected | Examples |
|---|---|---|
| **Safe** | Yes | User and app caches (minus exceptions), user logs, crash reports older than 30 days, broken login items, corrupt `.plist` files, incomplete downloads, the Trash (with its size shown) |
| **Review** | No | iOS backups (never the latest), old `.dmg`/`.pkg` installers, Xcode archives, simulators for old runtimes, local AI models (Ollama, LM Studio), Mail attachment local copies (never ones you've modified), Docker images |
| **Never shown** | – | Anything on the deny-list (§7.2), user documents, anything inside a `.app` bundle |

**Each item shows:**
- its size, measured as allocated size;
- the app that owns it;
- its last-modified date;
- what removing it costs: *none*, *slower next launch*, *re-download*, or *rebuild*;
- Reveal in Finder and Quick Look actions.

**Developer pack** (shown only when the tool is detected): Xcode DerivedData, DeviceSupport and unavailable simulators (via `xcrun simctl delete unavailable`), Homebrew (`brew cleanup`), npm/yarn/pnpm caches, pip, Gradle, CocoaPods, and Cargo registry caches. Where a tool has its own clean command, we use it instead of deleting files ourselves.

**Optional schedule:** off by default. When enabled, only Safe-tier items are cleaned on the schedule, and the user gets a summary notification.

**Acceptance:**
- Only the categories currently visible are cleaned.
- Every removed path is written to a log.

### F3: Space Map (large and old files)
- Visual folder map plus a list of files over 500 MB or not opened in over 1 year.
- **Nothing is ever pre-selected.** Everything here is chosen by the user.
- Shows when a file was last opened and whether it is in iCloud (local copy only vs. the only copy).

### F4: Background Items manager (the biggest real performance win)
- Lists every launch agent and daemon (user and system locations) and every login item, with:
  - the owning app and its signature/team,
  - whether that app is still installed,
  - whether it is running right now, and its CPU and memory use.
- Actions:
  - **Disable** is the default action, and it can be undone.
  - **Remove** is only offered for orphaned items.
- Flags:
  - *orphaned*: the app it belongs to is gone;
  - *heavy*: it uses a lot of CPU or memory;
  - *unsigned*.
- **Acceptance:** we measure background CPU and memory before and after (over a 24-hour sample if the user opts in) and show the change.

### F5: Process insight
- Live list of the top CPU and memory processes, explained in plain language (*"WindowServer: draws your screen. High CPU means many windows or displays are open."*).
- Actions: Quit, Force Quit (with a confirmation), Reveal app.
- No automatic process killing, ever.

### F6: Uninstaller
- Finds an app's leftover files by **bundle ID and team ID first**, and by name only as a lower-confidence match (shown as Review tier).
- Covers Application Support, Caches, Preferences, Containers, Group Containers, Saved Application State, LaunchAgents/Daemons, and the app's own privileged helpers.
- Apple apps that ship with macOS can't be removed.
- Asks the user to quit the app before uninstalling it.
- Also detects **leftovers from apps that were already deleted** (orphans).

### F7: Undo / Restore
- User-level items are moved to the **Trash** (`FileManager.trashItem`), so the system's own "Put Back" works.
- System-level and bulk-cache items go to our **quarantine folder** on the same volume (a move, not a copy, so it's instant). They are kept for **7 days** (configurable) and then permanently removed.
- **Restore** screen: lists each clean session with its items, and restores them one at a time or all at once.
- **Honesty about space:** the UI says that space from quarantined items is only fully freed after the retention period, and offers "Free now" (permanent) per session.

### F8: Results report
After every action, a before/after card with **measured** values: disk free (change in volume free space), number of background items, swap, and memory pressure. If the freed space is less than the selected size, we explain why (snapshots, clones, quarantine).

---

## 7. Safety architecture

### 7.1 Rules database
- A versioned, **signed** JSON file shipped inside the app. Signed updates can be downloaded later, and nothing runs without a signature check.
- Rule types:
  - `target`: a category, its paths or globs, and its tier and cost label.
  - `exception`: things never to touch, for example `~/Library/Caches/com.spotify.client/Storage`.
  - `mustQuit`: apps that must be closed before their caches are touched (Safari, Chrome, Electron apps, JetBrains).
  - `keep`: rules such as "keep the latest backup" or "keep the first and last document version".
- Rules can be filtered by macOS version and app version.
- **Feedback loop:** a "This broke something" button restores the affected files and files a report (with explicit user consent, sending only the path pattern and bundle ID, never file contents).

### 7.2 Hard deny-list (cannot be overridden in the UI)
- `/System`, `/usr` (except `/usr/local`), `/bin`, `/sbin`, `/private/var/db`, and anything protected by SIP.
- Any `.app` bundle's contents. We never modify apps, which also rules out localization stripping and binary thinning.
- `~/Documents`, `~/Desktop`, `~/Pictures`, `~/Movies`, `~/Music` and iCloud Drive for any automatic category. These only appear in F3, and only by user choice.
- Keychains, Mail and Messages databases, Photos libraries, and `.git` folders.
- Any file currently open, checked by file coordination or an open-file check at the moment of deletion.

### 7.3 Delete-time checks
For each item, right before it is removed:
1. Re-resolve the path, so a symlink can't redirect the delete.
2. Re-check it against the deny-list.
3. Confirm it hasn't been modified since the scan.
4. Confirm the owning app isn't running (or has been quit with consent).
5. Move it to the Trash or quarantine.
6. Log the result.

Any failed check skips the item; it never aborts the whole run.

### 7.4 Least privilege
- The app runs as the user by default.
- The privileged helper (`SMAppService` daemon) is installed **only** when the user picks a system-level category. It only accepts operations on paths that match the rules database, and it exits when the app quits.
- **Full Disk Access:** an onboarding screen explains why it's needed and links straight to the settings pane. Without it, the app still works and clearly marks which areas it couldn't scan.
- **App Management permission** is requested only when uninstalling an app.

---

## 8. Technical requirements

| Area | Requirement |
|---|---|
| Platform | macOS 14 Sonoma or later, Apple Silicon and Intel |
| Stack | Swift, SwiftUI. No Electron, so the app stays light. |
| Distribution | Developer ID, notarized. This can't be a sandboxed Mac App Store app with full features. A separate reduced App Store edition is a later decision. |
| Scanning | Parallel directory traversal per root (`getattrlistbulk` or `FileManager` with prefetched resource keys); allocated size via `totalFileAllocatedSizeKey`; hard links counted once |
| Disk metrics | `volumeAvailableCapacityForImportantUsageKey` and `volumeAvailableCapacityKey`; `tmutil listlocalsnapshots` |
| Memory and CPU metrics | `host_statistics64`, `sysctl vm.swapusage`, `kern.memorystatus_vm_pressure_level`, `proc_pid_rusage` |
| Background items | Parse launchd plists in `~/Library/LaunchAgents`, `/Library/LaunchAgents` and `/Library/LaunchDaemons`; `launchctl` for running state. Listing modern login items is a known gap (see §12). |
| App's own footprint | Under 150 MB of memory while scanning, 0% CPU when idle, and no launch-at-login unless the user enables the schedule |
| Privacy | No analytics by default. Opt-in crash reports. File names and contents never leave the Mac. |

---

## 9. Explicitly NOT building

| Feature | Why not |
|---|---|
| RAM cleaner / "free memory" | macOS manages memory itself. Forcing a purge makes the Mac slower. |
| "Speed score" or "health %" | Can't be measured honestly |
| Repairing disk permissions | Obsolete since SIP (macOS 10.11) |
| Removing language files from apps | Breaks the app's code signature, saves almost nothing, and is undone by the next update |
| Thinning universal binaries | Same reasons |
| Defragmenting | Pointless on APFS SSDs |
| Fake or inflated junk counts, scare notifications | Against principle 6 |
| Automatic process killing | Too likely to kill something the user needs |
| A resident background "health monitor" | Costs the very performance we claim to protect |

---

## 10. Success metrics

| Metric | Target |
|---|---|
| Data-loss incidents (user-reported, unrecoverable) | **0** |
| Restore rate (share of cleaned items later restored) | < 1%. A higher rate means our rules are wrong. |
| "This broke something" reports per 1,000 cleanups | < 0.5 |
| Users with low disk space who end up above the threshold after one session | > 80% |
| Honest verdict rate (scans that end in "nothing is slowing this Mac") | Tracked, not minimized. It shows we're telling the truth. |
| Change in background load after F4 (median CPU-seconds per hour) | Measured and reported, with the target set after the beta |
| Scan time, 500 GB SSD with ~1M files | < 20 s (p50), < 45 s (p95) |

---

## 11. Milestones

| Phase | Scope |
|---|---|
| **M1: Diagnose + Safe tier** | F1, F2 (Safe tier only, user level, no helper), F7 using the Trash, F8 |
| **M2: Big wins** | F2 Review tier and developer pack, F3 Space Map, snapshot thinning |
| **M3: Background load** | F4 Background Items, F5 Process insight |
| **M4: System level + Uninstaller** | Privileged helper, system caches and logs, F6, quarantine-based restore |
| **M5: Rules updates** | Signed remote rules updates and the "This broke something" feedback loop |

---

## 12. Open questions and risks

1. **Listing modern login items:** login items registered through `SMAppService` live in macOS's background-items database, and reading it needs root (`sfltool dumpbtm`). Do we parse that output through the helper, or only send users to System Settings › General › Login Items?
2. **The disk-space threshold:** we need data on where slowdowns actually start (a percentage vs. a fixed number of GB, and whether it differs by RAM size). Plan: benchmark on 8 GB and 16 GB machines at 5%, 10% and 20% free.
3. **Quarantine vs. space:** users with an almost-full disk need space *now*. Should the Safe tier for low-disk users default to "Trash plus empty after 24 hours" instead of 7 days?
4. **Cleaning Docker images and volumes** can destroy real data. Offer only `docker system prune` for dangling images and never touch volumes? Decide in M2.
5. **Liability:** even with undo, cleaning another app's data can break it. We need clear terms of use and the in-app feedback loop from day one.
