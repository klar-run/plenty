# How CleanMyMac Cleans a Mac Safely: Research Notes

**Scope:** cleanup features only (System Junk, Smart Care cleanup, Uninstaller leftovers, Trash, Mail attachments, Large & Old Files, Space Lens, AI Clutter). Malware, performance, and marketing features are covered only where they affect cleanup safety.
**Date:** 2026-11-29
**Product:** current CleanMyMac (2024+, the "CleanMyMac 5" line). Older CleanMyMac X and Classic pages are used only for comparison and are marked as such.

> **Source caveat:** Every source here is MacPaw's own marketing page or knowledge base, so these are vendor claims, not independently verified behaviour. The marketing landing page (`cleanmymac.macpaw.com/20`) explains almost none of the safety design; it just says "safely". The real detail is in the support knowledge base, listed at the end.

---

## 1. Summary: CleanMyMac's seven safety layers

| # | Layer | What it does |
|---|-------|--------------|
| 1 | **Safety Database** | A built-in "remove-or-keep" rulebook of cleaning rules, exceptions, and app-specific instructions. It is checked on every scan. |
| 2 | **Protected locations** | Essential system paths (`/System/Library`, essential parts of `/Library`) and system apps are hard-excluded through an internal ignore list. |
| 3 | **Category-limited scope** | It only targets auto-generated, recreatable data (caches, logs, localizations, broken links). Personal files are never offered unless the user picks them. |
| 4 | **Smart Selection** | Risky items are found but **not pre-selected**, and some categories always keep the newest copy (for example backups and document versions). |
| 5 | **Review before delete** | Results are grouped by category and the user can deselect items, Reveal in Finder, or Quick Look. Only the category currently shown gets cleaned. |
| 6 | **User ignore lists** | Each module has its own list, plus a global "Other" list. Items on a list are hidden from all future scans, including Smart Care. |
| 7 | **App-awareness** | It quits apps that must be closed before cleaning (with consent) and relaunches them afterward. Apps that store real data in "cache" folders get exceptions. |

Supporting infrastructure: a **privileged helper (Agent)** that runs only on demand, **Full Disk Access** for scan coverage, and **Apple notarization**.

---

## 2. The Safety Database (core mechanism)

- **What it is:** "an extensive remove-or-keep reference book built into CleanMyMac." It holds "a large list of cleaning rules, exceptions, and app-specific instructions" tailored to different macOS versions and apps.
- **When it is used:** "CleanMyMac checks this database every time it scans your Mac."
- **History:** MacPaw says it has been built up since 2008.
- **Updates:** "Our engineers update Safety Database regularly" to track new macOS releases and new apps. User reports to Support become new rules "when it's reasonable."
- **What it does:**
  1. **Protects system files.** "Safety Database prohibits removal of essential system files and applications by adding their locations to an ignore list." "CleanMyMac won't delete essential files in the /Library or /System/Library folders."
  2. **Handles app-specific exceptions.** Example: Spotify keeps its offline music library among its cache files, so the database has rules that remove only Spotify's truly temporary data ("continue listening to your favorite playlist offline").
  3. **Manages running apps.** Some apps must be quit before their caches can be removed safely: Safari, Google Chrome, Electron-based apps, JetBrains IDEs, and Skype in X. The database "has a list of such apps and gives CleanMyMac instructions to quit them with your consent and reopen them after cleanup."
  4. **Knows app versions** (documented for CleanMyMac X). Rules describe how to interact with specific app versions. For example, Photo Junk refused to touch Photos library versions that hadn't been verified for compatibility.
  5. **Finds uninstaller leftovers.** The Uninstaller uses it to locate app files in unusual places, such as launch daemons and config files.
- **Not documented:** storage format, whether it ships in the app bundle or is fetched remotely, signing or versioning, and the full list of protected paths.

---

## 3. What gets cleaned and the safety rule for each category

Source: current "System Junk" and "System junk cleanup list" KB pages (updated Oct 2026).

| Category | What it is | Auto-selected? | Safety rule |
|---|---|---|---|
| User Cache Files | Per-app caches in the user's Library, grouped by app | Yes, except **Gradle cache** (X also excluded **Spotify**) | Exceptions for apps whose "cache" holds real data |
| System Cache Files | Caches of system apps | Yes | Needs the privileged Agent |
| User Log Files | App logs | Yes | Recreatable |
| System Log Files | System logs | Yes | Needs the Agent |
| Language Files | Unused app localizations | Yes | The languages set in macOS **Language & Region** are on a permanent ignore list that can't be edited |
| Broken Login Items | Login items whose target app no longer exists | Yes | Only *dangling* items count |
| Broken Preferences | Damaged `.plist` preference files | Yes | Only damaged prefs are flagged, never all prefs |
| Document Versions | macOS auto-saved document versions | Partly: only versions saved **less than 4 hours apart**, keeping the latest in each range | "CleanMyMac never offers to remove the earliest and the latest version of a document." |
| iOS Device Backups | iPhone, iPad, and Watch backups | All **except the most recent** | "CleanMyMac never selects the most recent backup for removal automatically." |
| Deleted Users | Home folders of deleted accounts that macOS kept as DMGs in `/Users` | **No** | "aren't necessarily waste, so review them" |
| Universal Binaries | Removes the CPU-architecture slice the Mac doesn't use | **No** | Opt-in only. The slice can come back after an app update. |
| Xcode Junk | DerivedData, module caches, device support, device logs, archives, simulators | Yes, except **module caches and archives** | Shown only if Xcode is installed and has built something |
| Unused Disk Images (X) | Leftover `.dmg` installers | **No** | Opt-in |
| Downloads (X) | Broken Safari downloads; Slack downloads that are broken or more than 1 month old | Partly | Only broken or old files |
| Old Updates (X) | Leftover app-update packages | Yes | "Removing old application updates is safe." |

**Other cleanup modules**

| Module | Behaviour and safety rule |
|---|---|
| **Trash Bins** | Empties the system Trash, Mail trash, and trash on external drives. The user selects files and clicks Clean Up. |
| **Mail Attachments** | "finds and removes recoverable attachments from Mail, without touching files you've already modified." Smart Select picks everything **except modified attachments**. Whether it only removes local copies (which Mail can re-download) is not stated; "recoverable" suggests it does. |
| **AI Clutter** (new) | *AI Junk Files* are caches, logs, and temp files from AI tools such as Claude, Codex, Gemini, and Cursor. *Local Models* are Ollama and LM Studio models of several GB each. Models need manual review ("choose which ones to remove"), and the tile's quick Review button doesn't include them. |
| **Large & Old Files / Space Lens / Duplicates / Similar Images** | Fully **user-driven**: nothing is removed unless the user chooses it. There's a "Review and Remove" list with deselect and Reveal in Finder. |
| **Uninstaller** | Removes an app together with its "associated resources", which can be expanded and reviewed one by one. **System apps can't be removed** ("Ignore system applications" is on by default). The App Store edition can't delete App Store app binaries. Apps are grouped as Unused (more than 6 months), Vendors, Stores, Suspicious, and so on. The matching logic (bundle ID or name) is **not documented**. |

---

## 4. Smart Care (one-click flow) and its safety

- It runs Cleanup (System Junk, Mail Attachments, Trash Bins) together with other modules.
- Cleanup **auto-selects** only the "safe" items from the Smart Selection rules above.
- Every tile can be unchecked, and **Review** opens the detailed list. The user still clicks **Run**.
- "CleanMyMac doesn't delete any user files or app data unless you choose to."
- Smart Care "doesn't fully replace" the individual modules. Riskier categories are left for manual review in their own module.

**Caveat:** several modules have a **Clean** shortcut that deletes everything found *without review*, such as "click Clean to delete all found system junk without reviewing." The review step is the default path but can be skipped.

---

## 5. Review and selection rules (UX safety)

1. **Default offer = auto-generated data only.** "By default, CleanMyMac only offers to remove automatically generated system or app-related data."
2. **Per-item controls:** right-click gives Select, Reveal in Finder, Get Info, Quick Look, and Add to Ignore List.
3. **Category scoping:** "CleanMyMac only removes items in the currently viewed category." This prevents deleting things the user didn't see.
4. **Keep-newest rules:** the latest backup and the first and last document version are never auto-selected.
5. **Post-clean screen:** View Log, Review Remaining Items, Done. There is a **log of what was removed**.
6. **No extra confirmation dialog** is documented for cleanup itself; the review screen is the confirmation.

---

## 6. Ignore lists (user-controlled exclusions)

- "a separate ignore list for each category that supports one. There's also the **Other** list that works across all modules and categories."
- Current lists: System Junk, Mail Attachments, AI Clutter, Malware Removal, Uninstaller (apps and leftovers), Updater, Downloads, Similar, Duplicates, Other.
- **To add an item:** right-click it in the results and choose "Add [item] to Ignore List", or use **+** in Settings › Ignore List.
- **To remove an item:** only in Settings, with the **−** button. It shows up in results again after the next scan.
- Changes "take effect after the next scan." Ignored items are also hidden from Smart Care.
- Some lists have **built-in default entries**, such as system languages and system apps.
- You can reset one list or all of them. Lists are **not migrated** when upgrading from X.
- **Two separate concepts share the name:** the *user* ignore list filters scan results, while the Safety Database's *internal* ignore list hard-protects system locations.

---

## 7. Permissions and privileged operations

### Full Disk Access (FDA)
- "Without Full Disk Access, CleanMyMac cannot scan all areas of your Mac for junk files or malware." FDA unlocks Mail, Messages, Safari, Time Machine, and Trash data.
- **Flow:** run a scan first, because "During the Smart Scan, CleanMyMac registers its components with macOS." Then go to System Settings › Privacy & Security › Full Disk Access, turn on CleanMyMac, and confirm with Touch ID or a password. A built-in Assistant can open the right pane for you.
- On older macOS (Big Sur/Monterey) the Health Monitor and Menu components also needed FDA.

### Privileged helper: "CleanMyMac Agent"
- "a privileged helper tool called CleanMyMac Agent."
- It is installed **only when needed**: "macOS asks for your administrator password to install and authorize the Agent."
- It is used for system caches and logs, language files, maintenance scripts, uninstalling protected or system-owned apps, and removing malware.
- "When you quit CleanMyMac, the Agent exits automatically as well." You can deauthenticate it from the menu bar (Action › Deauthenticate).
- The App Store edition has **no Agent**, so the system-level categories aren't available there.

### Other background processes
- **Health Monitor:** subscribes to macOS notifications and passes status to the app (disk space, menu, notifications).
- **Updater:** app updates.

---

## 8. Trust and privacy claims

- **Apple notarized**, so it has passed Apple's malware check. It is also sold on the Mac App Store as a sandboxed, reduced edition.
- "We do not transfer any personal data beyond your Mac, including your work documents, chat histories, or emails." It does collect usage and diagnostic analytics.
- GDPR statements: no sale of personal data, and deletion on request within 30 days.

---

## 9. Documented failure cases (lessons)

- **Self-verifying apps** (Classic-era KB): after cache or file cleaning, "the app may check its own files for any inconsistencies and then report itself as corrupted." The fix was to reinstall the app and add it to the Ignore List, with optional sharing of ignore lists back to MacPaw. MacPaw's admission: "we can't check all Mac software available on the Internet." This is why the database is fed by user reports.
- **Universal binary thinning:** the removed slices come back after an app updates. This is probably why it's opt-in. Stripping binaries can also invalidate code signatures; that comes from general macOS knowledge, not MacPaw's docs.
- **Independent user reports** (Apple Discussions) are mixed. Some users report deleted files that mattered, and some say cleaners are unnecessary on modern macOS.

---

## 10. What MacPaw does NOT document (unknowns)

- **Trash vs. permanent delete.** No page says whether cleaned items go to the Trash or are deleted directly, and **no undo or restore** is mentioned. Space Lens says "deletes the items from your Mac". Treat cleanup as **permanent** unless you test otherwise.
- The **full protected-path list**, and how SIP-protected paths, `/usr`, `/bin`, and `/Applications` are handled.
- **In-use or open file detection**, beyond the list of apps it quits.
- **How the Uninstaller matches leftovers**, for example by bundle ID, app name, or team ID.
- **Safety Database delivery**: whether it ships in the bundle or is fetched, and whether it is signed.
- Use of **APFS/Time Machine snapshots** before cleaning. None is documented, although a separate "thin local snapshots" feature exists.

---

## 11. Takeaways for our own mac-cleaner

Design principles drawn from the research above. Items marked ➕ go beyond what CleanMyMac documents.

1. **Rule database, not heuristics.** Ship a versioned, signed rules file (JSON or plist) listing locations, app-specific exceptions, "must-quit" apps, and keep-rules. Check every candidate against it.
2. **Hard deny-list plus user ignore list as separate layers.** The deny-list (`/System`, essential `/Library`, system apps, anything SIP-protected, the user's Documents, Desktop, and Pictures) cannot be overridden from the UI. The user ignore list only filters results.
3. **Allow-list targeting.** Only scan known, recreatable categories: `~/Library/Caches`, `~/Library/Logs`, `/Library/Caches`, `/Library/Logs`, Xcode `DerivedData`, unused `.lproj` folders, broken login items, and corrupt plists. Never offer arbitrary user files automatically.
4. **Three-tier selection.** *Safe* is pre-selected. *Review* is shown but unchecked (DMGs, deleted users, Xcode archives, AI models, universal binaries). *Never* is not shown at all.
5. **Keep-newest rules.** Always keep the latest backup, the first and latest document version, and anything modified by the user, such as edited Mail attachments.
6. **App-awareness.** Before cleaning an app's cache, check whether the app is running (`NSWorkspace.runningApplications`). Ask the user to quit it, then relaunch it afterward. Maintain exceptions for apps whose "cache" holds real data, like Spotify.
7. **Category-scoped cleaning.** Only delete what is visible in the current view, and log every removed path.
8. ➕ **Recoverability.** Move items to the Trash by default (`FileManager.trashItem`) for user-level categories, or create a local APFS snapshot / staging folder before a system-level clean. This is CleanMyMac's biggest undocumented gap.
9. **Least privilege.** Run as the user by default. Install a privileged helper (`SMAppService`) only when the user picks a system-level category, and stop it when the app quits.
10. **Full Disk Access onboarding.** Explain why it's needed, deep-link to the settings pane, and degrade gracefully without it.
11. **Feedback loop.** Let users report "this broke my app" so the report turns into a new exception rule.
12. ➕ **Dry-run and in-use checks.** Skip files that are open (`lsof` or a file-coordination check) and offer a "scan only" report mode.

---

## Sources

Marketing pages:
- https://cleanmymac.macpaw.com/20
- https://macpaw.com/cleanmymac

Current CleanMyMac knowledge base:
- [Safety Database](https://macpaw.com/support/cleanmymac/knowledgebase/safety-database)
- [Safety considerations](https://macpaw.com/support/cleanmymac/knowledgebase/cleanmymac-safety)
- [Ignore lists](https://macpaw.com/support/cleanmymac/knowledgebase/ignore-lists)
- [Full Disk Access](https://macpaw.com/support/cleanmymac/knowledgebase/full-disk-access)
- [Remove system junk](https://macpaw.com/support/cleanmymac/knowledgebase/system-junk)
- [System junk cleanup list](https://macpaw.com/support/cleanmymac/knowledgebase/system-junk-cleanup-list)
- [Smart Care](https://macpaw.com/support/cleanmymac/knowledgebase/smart-care)
- [Uninstaller](https://macpaw.com/support/cleanmymac/knowledgebase/uninstaller)
- [Trash bins](https://macpaw.com/support/cleanmymac/knowledgebase/trash-bins)
- [Mail attachments](https://macpaw.com/support/cleanmymac/knowledgebase/mail-attachments)
- [AI Clutter](https://macpaw.com/support/cleanmymac/knowledgebase/ai-clutter)
- [Space Lens cleanup](https://macpaw.com/support/cleanmymac/knowledgebase/space-lens-cleanup)
- [Free up more space](https://macpaw.com/support/cleanmymac/knowledgebase/free-up-more-space)
- [CleanMyMac processes](https://macpaw.com/support/cleanmymac/knowledgebase/cleanmymac-processes)
- [CleanMyMac Agent](https://macpaw.com/support/cleanmymac/knowledgebase/cleanmymac-agent)
- [Is CleanMyMac safe (how-to)](https://macpaw.com/how-to/is-cleanmymac-safe)

Legacy versions, for comparison:
- [CleanMyMac X – Safety Database](https://macpaw.com/support/cleanmymac-x/knowledgebase/safety-database)
- [CleanMyMac X – Is it safe?](https://macpaw.com/support/cleanmymac-x/knowledgebase/cleanmymac-safety)
- [CleanMyMac X – System Junk](https://macpaw.com/support/cleanmymac-x/knowledgebase/system-junk)
- [Classic – What files CleanMyMac deletes](https://macpaw.com/support/cleanmymac-classic/knowledgebase/what-files-cleanmymac-delete)
- [Classic – App corrupted after cleaning](https://macpaw.com/support/cleanmymac-classic/knowledgebase/application-corrupted-after-cleaned-my-mac)

Independent discussion:
- [Apple Discussions – Is CleanMyMac safe for Mac?](https://discussions.apple.com/thread/256318329)
