# صلاتي (MyPrayer) — implementation audit against the FivePrayer specification

Audit date: 2026-12-14 · Commit audited: `fbbb995` · Auditor: Claude (code inspection only)

Companion documents:
- [`FEATURE_COMPARISON_MATRIX.md`](FEATURE_COMPARISON_MATRIX.md): one row per requirement (95 rows), with the totals.
- [`IMPLEMENTATION_ROADMAP.md`](IMPLEMENTATION_ROADMAP.md): remaining work ordered P0–P3.

---

## 0. Scope, method and limits of this audit

### Master requirements used
This conversation never had a written 22-section "FivePrayer-inspired specification". What it had:
1. The FivePrayer App Store listing (US + TR, id6755536905), summarised in [`replica/recon.md`](../../replica/recon.md): 15 functions.
2. The owner's scope decisions (2026-12-13/14): personal use only, **no Pro plan**, **Arabic only**, **focus on the app lock**, plus a nearest/home mosque with iqama times. Late-prayer (قضاء) logging, widgets and timetable import were added later at the owner's request.
3. The 22 feature headings in the audit request (which add Qibla, an Islamic calendar, Android, Chrome, cloud sync and Live Activities).

The audit uses **(3) as the master list**, broken down into requirements using (1). Where (2) excluded something, the row is still **NOT IMPLEMENTED** but is labelled *Descoped by owner*, so it is never counted as done.

### Method
- Read every source file in the repo (≈2,700 lines of Swift, `project.yml`, the CI workflow, README, `replica/`).
- Checked the CI history: three runs on `main`, all `** BUILD SUCCEEDED **` (unsigned, iOS Simulator SDK).
- Scanned for secrets, tests, accessibility modifiers, force-unwraps and personal data.

### Hard limits (read before the statuses)
- **The app has never run on a device or simulator.** The development machine is Linux. CI only compiles, with `CODE_SIGNING_ALLOWED=NO`, so **entitlements, App Group sharing, Screen Time behaviour, notifications, widgets and OCR are all unverified**.
- **There are no automated tests.**
- For these reasons **no device-dependent requirement is marked COMPLETE**. The only COMPLETE row is the CI build itself (TD-1).

### Status totals (from the matrix)

| Status | Count |
|---|---|
| COMPLETE | 1 |
| PARTIALLY COMPLETE | 15 |
| UI ONLY | 0 |
| MOCKED | 0 |
| NOT IMPLEMENTED | 37 (11 descoped by owner) |
| BLOCKED | 4 |
| NEEDS VERIFICATION | 38 |
| **Total** | **95** |

No screen is a UI-only shell and no data is faked. Every screen in the repo is backed by real logic and persistence. The gap is **verification** plus **out-of-scope features**.

---

## 1. Architecture as it exists

| Layer | Files | Role |
|---|---|---|
| Models | `Shared/Core/Models.swift` | `Salah`, `AppSettings`, `Mosque`, `PrayerLog`, `PrayedWhere`, `ActiveLock`, `DayKey` |
| Persistence | `Shared/Core/SharedStore.swift` | JSON blobs in App Group `UserDefaults` (keys `*.v1`) |
| Formatting | `Shared/Core/Format.swift` | Arabic date, time, distance and Hijri formatters |
| Domain services | `Shared/Scheduling/PrayerTimesService.swift`, `LockScheduler.swift`, `NotificationScheduler.swift` | Prayer calculation (Adhan library), Screen Time scheduling and shielding, local notifications |
| App state | `App/AppModel.swift` (`@Observable`, `@MainActor`) | Single source of truth for views; writes through to `SharedStore` |
| Services (app only) | `App/LocationProvider.swift`, `App/MosqueFinder.swift`, `App/TimetableImporter.swift` | GPS, MapKit mosque search, Vision OCR |
| UI | `App/Views/*.swift`, `App/MyPrayerApp.swift` | 5 tabs + onboarding + import sheet |
| Extensions | `Extensions/ActivityMonitor`, `ShieldConfig`, `ShieldAction`, `PrayerWidget` | Lock start/end, lock-screen look, lock-screen buttons, widgets |
| Build | `project.yml` (XcodeGen), `.github/workflows/build.yml` | Project generation; unsigned CI build on `macos-15` |

There is **no backend, no account system and no network API of our own**. That is by design for a single-user app.

---

## 2. Feature-by-feature audit

Each section follows the format: requirement → implementation → files → dependencies → working → missing → weaknesses → platform limits → status → next actions.

### 2.1 Prayer Times Engine — **NEEDS VERIFICATION** (core), with gaps

- **Original requirement:** accurate five daily prayer times for the user's location, with calculation settings.
- **Current implementation:** on-device calculation with `batoulapps/adhan-swift` (≥1.4.0). 12 methods (default Turkey/Diyanet), Hanafi/Shafi'i Asr, ±30 min manual adjustment per prayer, sunrise, Hijri date, a countdown, and Friday showing «الجمعة».
- **Files:** `Shared/Scheduling/PrayerTimesService.swift:31-88`, `Shared/Core/Models.swift:57-134`, `App/Views/SettingsView.swift:26-53`, `App/Views/TodayView.swift:29-64`.
- **Backend/API:** none. **Database:** `AppSettings` (lat/lon, method, madhab, `adhanAdjust`).
- **Working (by code inspection):** method mapping is complete; adjustments are applied before any consumer (lock, notifications, widget, UI), so they stay consistent; `endTime` gives each prayer's window (Fajr→sunrise, Isha→next Fajr).
- **Missing:** a **high-latitude rule** (`params.highLatitudeRule` is never set, `PrayerTimesService.swift:37-41`); manual city entry (GPS only); location updates in the background.
- **Weaknesses:**
  - `DayTimes.time(_:)` force-unwraps (`PrayerTimesService.swift:9`). It is safe today because all five keys are always set, but fragile.
  - Fixed iqama is `startOfDay + minutes` (`:53`), which is an hour off on DST-change days.
  - The library's Turkey method approximates Diyanet. Its times may differ from Diyanet's published tables by a minute or two; the per-prayer adjustment is the mitigation.
- **Platform limits:** none.
- **Mosque timetable (added scope):** iqama offsets or fixed times (`Models.swift:138-151`). Screenshot OCR import (`App/TimetableImporter.swift`, `App/Views/ImportTimetableView.swift`) exists, but its parser was only checked against **synthetic** layouts with a Python port. **Mawaqit sync is BLOCKED**: Mawaqit's `robots.txt` explicitly disallows Anthropic crawlers, and the official API needs a key.
- **Next actions:** compare a week of computed times with Diyanet / the mosque's Mawaqit page on the device; add a high-latitude rule; unit-test `PrayerTimesService` against known fixtures; test OCR on real Mawaqit screenshots.

### 2.2 Adhan & Notifications — **PARTIALLY COMPLETE**

- **Original requirement:** smart notifications per prayer, adhan audio with a per-prayer choice, a reliable Fajr alarm, an overlay reminder.
- **Current implementation:** a time-sensitive local notification at each adhan, plus a reminder N minutes before iqama, scheduled 6 days ahead (≤62 requests).
- **Files:** `Shared/Scheduling/NotificationScheduler.swift:4-69`; permission in `OnboardingView.swift:58-70` and `SettingsView.swift:55-60`; time-sensitive entitlement in `project.yml:60`.
- **Working:** de-duplication by identifier prefix; Friday naming; the body text changes when the lock is on.
- **Missing:** adhan audio (`.default` sound only); per-prayer sound choice; a Fajr alarm; per-prayer toggles; a pre-adhan reminder.
- **Bug (P0) — notifications can stop.** Only 6 days are scheduled. They are replenished only when the app comes to the foreground (`AppModel.refresh`) or when the ActivityMonitor fires `intervalDidEnd` (`ActivityMonitorExtension.swift:20`), and **that only happens when the lock is enabled**. With the lock off and the app unopened for 6 days, notifications stop silently.
- **Weaknesses:**
  - The `notificationsEnabled` toggle, labelled "تنبيه عند الأذان" (adhan notification), also turns off iqama reminders (`NotificationScheduler.swift:21`).
  - If permission is denied, the button requests again, which iOS ignores. There is no status read and no link to Settings.
  - Notifications scheduled from an extension, with the time-sensitive level, have not been verified.
- **Platform limits:** iOS cannot draw an overlay over other apps, so the "overlay reminder" is **BLOCKED**. The Screen Time shield is the substitute and is already implemented. Notification sounds must be ≤30 s and bundled.
- **Next actions:** a `BGAppRefreshTask` that replenishes notifications regardless of the lock; a bundled, licensed adhan `.caf`; an AlarmKit-based Fajr alarm (iOS 26+) with a fallback; read the authorization status and deep-link to Settings.

### 2.3 Smart Salah App Lock — **NEEDS VERIFICATION** (implemented end-to-end, never run)

- **Original requirement:** block chosen apps at prayer time until the user has prayed.
- **Current implementation:**
  - FamilyControls `.individual` authorization, and `FamilyActivityPicker` for apps, categories and websites.
  - A `DeviceActivitySchedule` per prayer for the next 24 h (non-repeating, full date components).
  - The ActivityMonitor extension applies a `ManagedSettingsStore` shield at the start of each window and re-schedules the next windows, so the chain continues without the app.
  - Unlock happens when the prayer is logged, or by auto-unlock after 15–120 min, or never ("until I pray").
  - The lock can start at the adhan or at the mosque's iqama, with a delay. Locked prayers are chosen per prayer.
  - A 3-second hold gives an emergency unlock, which is counted. A test-lock mode exists.
  - The shield is an Arabic custom screen, and its secondary button sends a notification that opens the app.
- **Files:** `Shared/Scheduling/LockScheduler.swift:23-149`, `Extensions/ActivityMonitor/ActivityMonitorExtension.swift`, `Extensions/ShieldConfig/ShieldConfigurationExtension.swift`, `Extensions/ShieldAction/ShieldActionExtension.swift`, `App/Views/LockView.swift`, `App/AppModel.swift:111-167`, `App/Views/Components.swift:93-134`.
- **Database:** `FamilyActivitySelection`, `ActiveLock`, `emergencyUnlocks` in `SharedStore`.
- **Working (by code):** activity names encode prayer and day (`LockScheduler.swift:29-37`); windows are ≥15 min (a Screen Time requirement, `:51`); the currently active activity is preserved during rescheduling (`:81-84`); overlapping windows don't clear a newer lock (`endLock` checks `activeLock`, `:129-135`); emergency-unlocked prayers are not re-locked (`:124`).
- **Highest-risk unknowns (device-only):**
  1. Whether non-repeating `DeviceActivitySchedule`s with year/month/day components fire `intervalDidStart` at the right time. The code relies on this.
  2. Whether the reschedule chain survives a reboot and days without opening the app.
  3. Whether the shield extension renders the Arabic text correctly.
- **Weaknesses:**
  - `syncNow` ignores the previous day's Isha window after midnight (`LockScheduler.swift:104-116`).
  - In "until I pray" mode a new prayer's lock silently replaces an unprayed previous lock (`:120-127`).
  - Emergency unlock is unlimited and doesn't refresh the widget (`AppModel.swift:153-160`).
  - App and extensions both read-modify-write `activeLock` with no coordination (`SharedStore.swift:54-57`).
- **Platform limits (BLOCKED rows):**
  - The user can revoke Screen Time access in iOS Settings at any time; the best possible is to detect this and warn.
  - The shield cannot open the host app; a notification is the accepted workaround (implemented).
  - Distributing through TestFlight or the App Store needs Apple's Family Controls **distribution** entitlement. Personal installs from Xcode need a **paid** developer team, because free teams can't use Family Controls or App Groups for extensions.
- **Next actions:** run the device test plan (roadmap P0-2); then fix the after-midnight Isha case; handle revoked authorization; reload widgets from the extension.

### 2.4 Prayer Tracker (+ Statistics) — **NEEDS VERIFICATION**, statistics **PARTIALLY COMPLETE**

- **Original requirement:** one-tap logging, statistics with weekly and monthly charts.
- **Current implementation:**
  - Logging records **where** you prayed (mosque / home) or **قضاء** (late).
  - Missed prayers are highlighted in red; you can navigate back 30 days to fill in past days.
  - Statistics: current and best streak, mosque and qada counts over 30 days, a 7-day bar chart, a 35-day heat-map, and the on-time rate per prayer.
- **Files:** `App/Views/TodayView.swift:67-162`, `App/Views/Components.swift:63-91`, `App/AppModel.swift:79-109, 201-246`, `App/Views/StatsView.swift`, `Shared/Core/Models.swift:153-194`.
- **Database:** `PrayerLog.days: [dayKey: [salahRaw: PrayedWhere]]`.
- **Better than the original:** distinguishes mosque/home/qada and supports editing past days.
- **Missing:** logging from a widget or notification action; month navigation and history beyond 35 days; the heat-map isn't aligned to weekdays and has no headers (`StatsView.swift:40`).
- **Weaknesses:**
  - The whole log is re-encoded on every tap (fine at personal scale).
  - `DayKey` uses `Calendar.current`, so a user who switches the device calendar to Hijri changes the key format.
  - There is no backup, so deleting the app loses all history.
- **Next actions:** unit-test the log, streaks and rates; an interactive widget button and notification action; a backup/export (see 2.13).

### 2.5 Prayer Streak System — **NEEDS VERIFICATION**

- `currentStreak` / `bestStreak` (`AppModel.swift:206-228`) count a day as complete when all five prayers are logged, **including قضاء**. Whether a qada day should break the streak is a **product decision** that hasn't been made.
- Missing: milestones and celebration feedback.
- Weakness: `currentStreak` is recomputed on every 1-second redraw of the Today screen (see §3.4).

### 2.6 Prayer Circle — **NOT IMPLEMENTED** (descoped by owner)

- The owner chose a personal app with no accounts. Circles need a backend, accounts and push notifications.
- No code exists.
- **Alternative if wanted later:** CloudKit shared zones between known iCloud contacts, which avoids running a server.

### 2.7 Qibla Compass — **NOT IMPLEMENTED**

- It wasn't in the App Store listing but is in the master list.
- It is low effort: the Adhan library already includes `Qibla(coordinates:)`, and `CLLocationManager` heading updates give the compass.
- No code exists.

### 2.8 Holy Quran — **NOT IMPLEMENTED** (descoped by owner)

- The owner excluded it on 2026-12-13.
- It would need a licensed text source (e.g. Tanzil, with attribution), audio sources and storage.

### 2.9 Islamic Calendar — **NEEDS VERIFICATION** (date shown) / **NOT IMPLEMENTED** (calendar)

- The Hijri date (Umm al-Qura) is shown on Today and in the large widget (`Format.swift:18-24`).
- There is no month view, no key dates (Ramadan, Eids, Ashura) and no ±1-day moon-sighting adjustment.

### 2.10 Islamic Content & Learning — **NOT IMPLEMENTED** (descoped by owner)

- FivePrayer's articles are their content and cannot be copied. Only own or licensed content would be possible.

### 2.11 Widgets & Live Activities — widgets **NEEDS VERIFICATION**; Live Activities **NOT IMPLEMENTED**

- **Implemented:** home-screen small/medium/large and lock-screen rectangular/inline/circular widgets (`Extensions/PrayerWidget/PrayerWidget.swift`). The timeline has an entry at each adhan, sunrise and midnight (`:25-39`). The widgets show prayed marks and a lock indicator, forced to RTL with the Arabic locale.
- **Weaknesses:**
  - The lock indicator and prayed marks only refresh when the **app** calls `reloadAllTimelines` (`AppModel.swift:38,108`). The ActivityMonitor and emergency unlock don't refresh them.
  - The countdown uses `Text(style: .timer)`, which counts **up** after the target time until the next timeline entry (normally within seconds, because there's an entry at each adhan).
- **Missing:** an interactive "mark prayed" widget (AppIntent), a Live Activity / Dynamic Island countdown, Apple Watch and StandBy-specific layouts.

### 2.12 Offline Mode — **NEEDS VERIFICATION** (by design)

- Prayer times, logging, the lock, widgets and notifications are all on-device.
- Network is only used for MapKit mosque search (`MosqueFinder.swift`) and reverse geocoding the place name (`AppModel.swift:58-67`). Both fail without crashing.

### 2.13 Account & Cloud Synchronization — **NOT IMPLEMENTED**

- Sign-in is descoped (personal app).
- The **gap that matters for the owner is backup**: all history lives in the App Group container, so uninstalling the app, or moving to a new phone without a full device backup, loses it.
- **Recommendation:** iCloud key-value store or CloudKit private database (no own server), or a JSON export/import.

### 2.14 Free & Premium Subscription — **NOT IMPLEMENTED** (descoped by owner)

- The owner stated they don't need a Pro plan. Nothing to build.

### 2.15 UI/UX and Design System — **PARTIALLY COMPLETE**

See §4 for the full UI audit. Key points:
- Theme colours exist (`Components.swift:4-12`) but are duplicated in the widget (`PrayerWidget.swift:61-77`).
- There are no `accessibilityLabel`s at all (0 occurrences), even on icon-only buttons.
- **Onboarding has a dead end** when location is denied or fails (`OnboardingView.swift:42-57`): there is no skip and no manual location.

### 2.16 Backend & Database Architecture — **PARTIALLY COMPLETE** (local only, by design)

- **Backend:** none, which is appropriate for the scope.
- **Local store:** JSON-encoded structs in shared `UserDefaults`.
  - **Good:** tolerant decoding of `AppSettings` (`Models.swift:111-129`) keeps settings across app updates; keys are versioned (`*.v1`).
  - **Weak:** no migration path for `PrayerLog` / `Mosque` shape changes beyond optional fields; no coordination between processes; the whole blob is rewritten per write; no integrity check (a decode failure silently returns empty data, `SharedStore.swift:21-24`, which **could wipe the visible history after a bad model change**).
- **Indexes and constraints:** not applicable (key-value).

### 2.17 Security & Privacy — **PARTIALLY COMPLETE**

- **Good:**
  - No secrets, API keys or tokens in the repository (scanned).
  - No analytics, ads or tracking SDKs.
  - Only one third-party dependency (Adhan, MIT).
  - Data stays on the device.
- **Finding — personal email in public git history (P0):** all 4 commits on the public repo `mohmmadsbeeh/MyPrayer` are authored as `mosbeeh <owner's personal email>`. The author set that identity while committing. The fix is rewriting history with the GitHub `noreply` address, which **requires a force-push, so it needs the owner's approval**.
- **Finding — development machine credentials:**
  - The GitHub token used to create the repo (scopes `repo`, `workflow`) is stored by `gh` in `~/.config/gh/hosts.yml`, mode 600.
  - Two secret files remain in `~/.t3/userdata/secrets/files/`.
  - Recommend revoking the token on GitHub when uploads are finished and deleting those files.
- **Missing:** `PrivacyInfo.xcprivacy` (required for App Store/TestFlight because `UserDefaults` is a required-reason API); an in-app "delete all my data" and export.
- **Not applicable:** authentication, authorization and server access policies (no server).

### 2.18 Localization and RTL — **NEEDS VERIFICATION** (Arabic), other languages descoped

- All strings are Arabic. `CFBundleDevelopmentRegion = ar` and `CFBundleLocalizations = [ar]` (`project.yml`).
- RTL is forced in the app (`MyPrayerApp.swift:15`) and the widget (`PrayerWidget.swift:94`).
- **Weaknesses:**
  - Strings are hard-coded rather than in a String Catalog.
  - Digits are mixed: Arabic-Indic through `Locale("ar")` in most places, Latin in the importer (`TimetableImporter.swift:211-213`).
  - Day-navigation chevrons are hard-coded `chevron.right/left` (`TodayView.swift:80,89`). That is correct for RTL as written but needs visual confirmation.

### 2.19 iOS Application — **NEEDS VERIFICATION**

- Native SwiftUI, iOS 17+, iPhone only (matches the original "Only for iPhone"), plus 4 extensions, all compiling in CI.
- **Never installed on a device.** Entitlements are never validated, because CI uses `CODE_SIGNING_ALLOWED=NO`.
- **Requirements for a device install:** a paid Apple Developer team, `DEVELOPMENT_TEAM` set, App Group and bundle IDs registered (`project.yml:19,25`).

### 2.20 Android Application — **NOT IMPLEMENTED**

- Not in the owner's scope (iPhone user).
- If ever wanted, it would be a separate codebase. Blocking apps on Android needs Accessibility/UsageStats, both restricted by Google Play policy.

### 2.21 Chrome Extension — **NOT IMPLEMENTED**

- Not in scope. Websites can already be blocked on iPhone through the FamilyActivityPicker web-domain selection.

### 2.22 Testing and Deployment — CI build **COMPLETE**, tests **NOT IMPLEMENTED**

- **CI:** `.github/workflows/build.yml` runs `xcodegen` + `xcodebuild` on every push. All three runs passed.
- **No unit tests, UI tests or device test plan.** The OCR parser was exercised only by a throwaway Python port outside the repo.
- **Deployment:** manual install from Xcode (documented in `README.md`).

---

## 3. Technical quality audit

### 3.1 Architecture
- **Separation:** good for this size. Domain logic (`Shared/Scheduling`) is separate from SwiftUI, and extensions reuse the same code.
- **Weak points:**
  - `AppModel` is a single growing object holding state, persistence and statistics.
  - `AppModel.refresh()` is a "do everything" call (sync lock, reschedule Screen Time, reschedule notifications, reload widgets) triggered by every setting change and every foreground. That is simple but wasteful and hard to test.
  - `TimetableImporter` mixes OCR and parsing (parsing is pure and testable, but private).
- **Scalability:** adequate for a single-user, on-device app. It would need restructuring only if sync or social features are added.
- **Platform handling:** correct use of App Groups, FamilyControls `.individual`, a named `ManagedSettingsStore`, and `DeviceActivityMonitor`.

### 3.2 Database
- All needed entities exist for the current scope.
- Relationships are implicit (log keyed by date string and prayer).
- No sync. Offline persistence: yes.
- **Risk:** a decode failure returns defaults silently (`SharedStore.swift:21-24`), which could make history "disappear" after a model change. Add decode-error logging and a raw-data backup key.

### 3.3 Security
See §2.17. There is no authentication surface. The two real issues are the **email in the public git history** and **development credentials left on the machine**.

### 3.4 Performance
- **Today screen:** `TimelineView(.periodic(by: 1))` (`TodayView.swift:10`) re-renders the whole screen every second.
  - Each redraw recomputes prayer times several times: per row, `current()`, `endTime()` (which for Isha computes the **next day's** times), `iqama()`, and `currentStreak`. It also allocates new `DateFormatter`s (`Format.swift:7-31`).
  - That is wasted CPU and battery while the tab is visible.
  - The countdown already updates itself (`Text(timerInterval:)`), so a per-minute timeline would do.
- **Startup:** light (no network, small JSON).
- **Background:** relies on system extensions (no background modes) — battery-friendly.
- **Location:** requested and reverse-geocoded on every foreground (`MyPrayerApp.swift:24`), a small but needless network call.
- **Memory:** small.

### 3.5 Code quality
- **Type safety:** good. Enums for prayers, methods and places; `Codable` models.
- **Error handling:**
  - Many `try?` that swallow errors: Screen Time scheduling (`LockScheduler.swift:99`), geocoding, mosque search, decoding.
  - Location failures are not shown (`LocationProvider.swift:45-47`).
- **Force-unwraps:** 3 (`PrayerTimesService.swift:9`, `AppModel.swift:209,213`). All are low risk.
- **Duplication:** the theme exists twice; the "minutes since midnight" helper exists in both the importer and the mosque view.
- **Dependencies:** one well-maintained library (Adhan).
- **Test coverage:** 0%.

### 3.6 Platform compatibility
- **iOS entitlements:** Family Controls on all 4 Screen Time targets, App Group on all 5, time-sensitive notifications on the app. All of them are unvalidated (unsigned CI).
- **App Store:** not ready and not needed. It would need the Family Controls distribution entitlement and a privacy manifest, and review of the shield text.
- **Android / Google Play / Chrome:** no code exists.

---

## 4. UI/UX audit (no redesign)

| Screen | Exists | Observations |
|---|---|---|
| Onboarding | ✅ `OnboardingView.swift` | 5 steps. **Dead end if location is denied or fails** (no skip, no manual city). The page indicator isn't announced to VoiceOver. |
| Home / Prayer dashboard | ✅ `TodayView.swift` | Clear header (Gregorian + Hijri dates, streak, countdown). Prayer list with iqama, missed state and day navigation. Icon-only buttons have no labels. Redraws every second. |
| Prayer lock screen (shield) | ✅ `ShieldConfigurationExtension.swift` | Arabic title, verse and two buttons. Appearance unverified. |
| Lock settings | ✅ `LockView.swift` | Complete controls and an upcoming-locks list. "Emergency unlocks" is a lifetime count with no time period. |
| Mosque | ✅ `MosqueView.swift` | Map, nearby list, home-mosque card, iqama editor, import. **Re-choosing a mosque from the list resets its iqama settings** (`:81-83`). Matching the selected mosque by name only. |
| Timetable import | ✅ `ImportTimetableView.swift` | Review-before-save screen. Raw OCR text is shown for debugging. **"+N"-only rows with no adhan are dropped** (`:182-194`). Without a home mosque it saves one at the user's own coordinates (or 0,0) (`:208-213`). |
| Statistics | ✅ `StatsView.swift` | Four tiles, a 7-day chart, a 35-day grid **not aligned to weekdays and with no headers**, per-prayer rates. |
| Settings | ✅ `SettingsView.swift` | Location, method, adjustments, notifications. No notification status, no data export or delete. |
| Widgets | ✅ `PrayerWidget.swift` | 6 families. Locked/prayed state can be stale (see 2.11). |
| Quran reader | ❌ | Descoped. |
| Qibla | ❌ | Not implemented. |
| Prayer Circle | ❌ | Descoped. |
| Subscription | ❌ | Descoped. |

- **Visual consistency:** a coherent green/gold palette across app, widget and shield, but the values are copied in three places.
- **Arabic typography:** system font (SF Arabic). Mixed digit systems (see 2.18).
- **RTL:** forced in app and widget. The sheet re-applies it explicitly (`MosqueView.swift:76`).
- **Dark mode:** system backgrounds adapt, the header gradient is fixed. Unverified visually.
- **Accessibility:** no custom labels; Dynamic Type not checked (fixed 44 pt countdown, `TodayView.swift:49`).
- **Loading and error states:** present for mosque search and import; missing for location failure and for Screen Time scheduling failures (silently ignored).

---

## 5. Bugs and defects found (code-level, not yet fixed)

| # | Severity | Defect | Location |
|---|---|---|---|
| D-1 | High | Notifications stop after 6 days when the lock is off and the app isn't opened | `NotificationScheduler.swift:27`; refresh paths `AppModel.swift:31-39`, `ActivityMonitorExtension.swift:20` |
| D-2 | High | Onboarding dead end when location is denied or fails | `OnboardingView.swift:42-57` |
| D-3 | High (privacy) | Owner's personal email in the public commit history | git metadata of all 4 commits |
| D-4 | Medium | Re-selecting a mosque wipes its iqama settings | `MosqueView.swift:81-83` |
| D-5 | Medium | Import drops iqama when only "+N" is read and no adhan | `ImportTimetableView.swift:182-194`, `TimetableImporter.swift:184-187` |
| D-6 | Medium | Import without a home mosque stores the mosque at the user's location (or 0,0) | `ImportTimetableView.swift:208-213` |
| D-7 | Medium | Today screen recomputes prayer times and allocates formatters every second | `TodayView.swift:10`, `Format.swift:7-31` |
| D-8 | Medium | No high-latitude rule | `PrayerTimesService.swift:37-41` |
| D-9 | Medium | Silent decode failure returns empty data | `SharedStore.swift:21-24` |
| D-10 | Low | Widget lock/prayed state is stale after extension or emergency changes | `ActivityMonitorExtension.swift`, `AppModel.swift:153-160` |
| D-11 | Low | After midnight, the app's `syncNow` ignores yesterday's Isha window | `LockScheduler.swift:104-116` |
| D-12 | Low | Uncoordinated read-modify-write between app and extensions | `SharedStore.swift` |
| D-13 | Low | OCR keyword false positives ("isha" in "Aisha", "asr" in "Nasr") | `TimetableImporter.swift:79-95` |
| D-14 | Low | The adhan-notification toggle also disables iqama reminders | `NotificationScheduler.swift:21` |
| D-15 | Low | Denied notification permission isn't detected | `SettingsView.swift:57-59` |
| D-16 | Low | DST-day offset for fixed iqama times | `PrayerTimesService.swift:53` |
| D-17 | Low | Location and geocoding requested on every foreground | `MyPrayerApp.swift:24` |
| D-18 | Info | Mixed Arabic-Indic and Latin digits | `Format.swift`, `TimetableImporter.swift:211` |

---

## 6. Requirements that are impossible or restricted, and alternatives

| Requirement | Restriction | Alternative (status) |
|---|---|---|
| Full-screen overlay at prayer time | iOS forbids drawing over other apps | Screen Time shield on locked apps (implemented) |
| Shield button opens the app | `ShieldActionResponse` can only close or defer | Notification that opens the app (implemented) |
| Lock that can't be disabled | `.individual` authorization can be revoked in Settings | Detect revocation and warn (P2) |
| App Store / TestFlight distribution | Family Controls distribution entitlement needs Apple approval | Personal Xcode install (paid team) |
| Pull times from Smart Mosque | No public data; app sandboxing | Screenshot import (implemented) |
| Pull times from Mawaqit automatically | robots.txt blocks Anthropic crawlers; API needs a key | Official API key requested by the owner (pending) |
