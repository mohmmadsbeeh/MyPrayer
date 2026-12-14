# Implementation roadmap

Built from [`FIVEPRAYER_IMPLEMENTATION_AUDIT.md`](FIVEPRAYER_IMPLEMENTATION_AUDIT.md) and [`FEATURE_COMPARISON_MATRIX.md`](FEATURE_COMPARISON_MATRIX.md).
Defect IDs (D-n) and requirement IDs (PT-1, L-3, …) refer to those documents.

- No dates or hour estimates are given; complexity is Low / Medium / High.
- Work marked **Owner** needs the owner (approval, Mac/iPhone, or an outside party).
- Descoped features are listed under P3 only so they aren't lost. They are not planned unless the owner re-scopes.

**Recommended order:** P0-1 → P0-2 (device verification decides whether the lock design holds) → P0-3 … P0-5 → P1 by user value → P2 → P3.

---

## P0 — Critical

### P0-1 Remove personal email from the public git history (D-3, SP-4)
- **Description:** rewrite the 4 commits to use the GitHub `noreply` address, force-push `main`, and set a repo-local `user.email` for future commits.
- **Dependencies:** **Owner approval** (force-push rewrites public history; existing clones diverge).
- **Complexity:** Low.
- **Files:** git metadata only.
- **Acceptance:** `git log --format=%ae` on GitHub shows only the noreply address, and CI is green on the rewritten `main`.
- **Tests:** CI build.

### P0-2 Device verification of the Screen Time lock (L-1…L-9, IOS-1/2, TD-4)
- **Description:** install a signed build on the owner's iPhone and run a written test plan:
  - authorization and picker;
  - a lock fires at a scheduled time with the app killed;
  - unlock by logging;
  - auto-unlock;
  - "until I pray";
  - the chain continues the next day without opening the app, and after a reboot;
  - the shield renders correctly in Arabic;
  - the shield button sends the notification;
  - emergency unlock;
  - iqama-triggered lock.

  If full-date non-repeating schedules turn out not to fire, switch to hour/minute components limited to the next 24 h. That is a contained change in `LockScheduler.reschedule`.
- **Dependencies:** **Owner** — a Mac with Xcode, a paid Apple Developer team, `DEVELOPMENT_TEAM`, registered App Group and bundle IDs.
- **Complexity:** Medium.
- **Files:** `docs/` (new test plan), possibly `Shared/Scheduling/LockScheduler.swift:76-101`.
- **Acceptance:** every plan step passes on device for 3 consecutive days; results recorded in the test plan.
- **Tests:** the manual plan itself, plus unit tests for window calculation (P0-5).

### P0-3 Notifications must not stop (D-1, N-9)
- **Description:** replenish the 6-day notification horizon even when the lock is off and the app isn't opened, using a `BGAppRefreshTask` (best effort). Optionally also register a lightweight daily `DeviceActivity` "heartbeat" that runs regardless of the lock.
- **Dependencies:** P0-2 (to verify on device).
- **Complexity:** Medium.
- **Files:** `Shared/Scheduling/NotificationScheduler.swift`, `App/MyPrayerApp.swift`, `project.yml` (background modes, `BGTaskSchedulerPermittedIdentifiers`).
- **Acceptance:** with the lock off and the app not opened for 7+ days, adhan notifications keep arriving.
- **Tests:** unit test that the schedule builder produces ≤64 requests with correct IDs and times; device check.

### P0-4 Onboarding dead end + manual location (D-2, U-5, PT-7)
- **Description:** when location is denied or fails, offer "choose city manually" (search with `MKLocalSearch` / `CLGeocoder`, or coordinates) and allow continuing.
- **Dependencies:** none.
- **Complexity:** Medium.
- **Files:** `App/Views/OnboardingView.swift:42-57`, `App/Views/SettingsView.swift`, `App/LocationProvider.swift`.
- **Acceptance:** with location denied, the owner can finish onboarding and see correct times for a chosen city; the manual city persists and can be changed in Settings.
- **Tests:** UI smoke test of the denied path; unit test for saving a manual location.

### P0-5 Unit-test target for pure logic (TD-2)
- **Description:** add a test target covering:
  - `PrayerTimesService`: fixtures for 2–3 cities and methods, adjustments, `endTime`, `next`, `current`;
  - `LockScheduler.lockWindow` / `upcomingWindows`: adhan/iqama triggers, delay, minimum 15 min, 24 h horizon;
  - `PrayerLog`, streaks and rates;
  - `TimetableImporter.parse`: make it `internal`; row and column layouts, duplicates, 12-hour times, "+N", Arabic-Indic digits;
  - `AppSettings` tolerant decoding.
- **Dependencies:** none (runs in CI on the simulator).
- **Complexity:** Medium.
- **Files:** `project.yml` (test target), new `Tests/`, `.github/workflows/build.yml` (`xcodebuild test`).
- **Acceptance:** CI runs the tests on every push; all pass.
- **Tests:** this task *is* the tests.

---

## P1 — Important

| ID | Description | Dependencies | Complexity | Files | Acceptance criteria | Required tests |
|---|---|---|---|---|---|---|
| P1-1 | **Backup and restore** of history, settings and mosque (AC-3): JSON export/import via the share sheet, and/or iCloud KVS | — | Medium | `SharedStore.swift`, `SettingsView.swift` | Export → delete app → reinstall → import restores everything | Round-trip encode/decode unit test |
| P1-2 | **Persistence safety** (D-9): log decode errors, keep the last good raw blob, never silently return empty history | — | Low | `SharedStore.swift:21-32` | A corrupt or changed blob doesn't erase visible history | Unit test with malformed data |
| P1-3 | **Adhan audio** (N-2): bundled, licensed adhan clip ≤30 s as `.caf`, optional per prayer | Licensed audio file (Owner) | Low | `NotificationScheduler.swift:39`, resources | Adhan sound plays on the device notification | Device check |
| P1-4 | **Fajr alarm** (N-4): AlarmKit alarm on iOS 26+, repeated time-sensitive notifications on older iOS | P0-2 | Medium | new `Shared/Scheduling/FajrAlarm.swift`, `SettingsView.swift` | The alarm rings through silent mode / Focus as AlarmKit allows | Device check; unit test of next-Fajr selection |
| P1-5 | **Notification permission state** (N-7, D-15, D-14): show the status, deep-link to Settings when denied, separate adhan and iqama toggles | — | Low | `SettingsView.swift:55-60`, `NotificationScheduler.swift:21`, `Models.swift` | Denied state visible with a working link; toggles independent | Unit test of the schedule builder with each toggle |
| P1-6 | **High-latitude rule** (PT-4, D-8) with a setting | — | Low | `PrayerTimesService.swift:37-41`, `Models.swift`, `SettingsView.swift` | Valid times for e.g. 60°N in June | Fixture unit test |
| P1-7 | **Log from widget and notification** (T-6, W-4): AppIntent button in the medium widget; "صلّيت" action on adhan notifications. Both must also clear an active lock | P0-2 | Medium | `PrayerWidget.swift`, new intents file, `NotificationScheduler.swift`, `LockScheduler.swift` | Logging from either place updates the log, unlocks and refreshes widgets | Unit test of the intent's handler; device check |
| P1-8 | **Mosque & import fixes** (D-4, D-5, D-6): keep iqama settings when re-selecting the same mosque; keep "+N"-only rows; ask for the mosque location instead of using the user's coordinates | — | Low | `MosqueView.swift:81-83`, `ImportTimetableView.swift:182-213`, `TimetableImporter.swift:184-187` | All three scenarios behave as described | Parser unit tests (P0-5) |
| P1-9 | **OCR tuning with real screenshots** (PT-12, D-13): use real Mawaqit screenshots from the owner; word-boundary keyword matching | Owner screenshots | Medium | `TimetableImporter.swift` | Owner's mosque screenshots import all 5 prayers correctly | Screenshot-derived token fixtures in unit tests |
| P1-10 | **Mawaqit official API** (PT-11) | **BLOCKED**: Mawaqit API key + docs (Owner) | Medium | new `App/MawaqitClient.swift`, `Models.swift` (`Mosque.source`) | Daily automatic update of adhan/iqama for the owner's mosque | Unit tests with recorded API responses |
| P1-11 | **Today-screen performance** (D-7): per-minute timeline, cached formatters, compute the day's times once per redraw | — | Low | `TodayView.swift:10`, `Format.swift` | Same UI, CPU near idle while open | Instruments check (Owner) |
| P1-12 | **Streak definition** (SK-1): decide whether a قضاء day keeps the streak, then implement | **Owner decision** | Low | `AppModel.swift:206-228` | Matches the decision | Unit tests |
| P1-13 | **Data model hardening** (BE-2, D-12): serialize writes through one helper and re-read before writing in extensions | — | Medium | `SharedStore.swift`, `LockScheduler.swift` | No lost updates when app and extension write together | Unit test of merge logic |

---

## P2 — Secondary

| ID | Description | Dependencies | Complexity | Files | Acceptance criteria | Required tests |
|---|---|---|---|---|---|---|
| P2-1 | Qibla compass (Q-1) using Adhan `Qibla` + heading | — | Low | new `App/Views/QiblaView.swift` | Arrow points to Mecca within a few degrees | Unit test of the bearing; device check |
| P2-2 | Widget refresh from extensions and emergency unlock (D-10, W-3) | — | Low | `ActivityMonitorExtension.swift`, `AppModel.swift:153-160` | Widget shows the lock state within a minute | Device check |
| P2-3 | After-midnight Isha handling in `syncNow` (D-11, L-13) | — | Low | `LockScheduler.swift:104-116` | Isha lock restored after midnight if missed | Unit test |
| P2-4 | Emergency-unlock policy (L-8): daily limit / cooldown, monthly count in Stats | Owner preference | Low | `AppModel.swift:153-162`, `StatsView.swift` | Limit enforced; count per period shown | Unit test |
| P2-5 | Detect revoked Screen Time access (L-10) and warn | — | Low | `AppModel.swift:31-39`, `LockView.swift` | Banner appears after revoking in Settings | Device check |
| P2-6 | Per-prayer notification toggles and pre-adhan reminder (N-6) | P1-5 | Low | `Models.swift`, `NotificationScheduler.swift`, `SettingsView.swift` | Each toggle respected | Unit test |
| P2-7 | Statistics month view (ST-2): weekday-aligned month grid with headers and month navigation | — | Medium | `StatsView.swift` | Correct weekday alignment for any month | Unit test of grid dates |
| P2-8 | Accessibility (U-3): labels for icon buttons, Dynamic Type for the countdown and header | — | Low | `TodayView.swift`, `MosqueView.swift`, `Components.swift` | VoiceOver reads every control meaningfully | UI test with accessibility identifiers |
| P2-9 | Privacy manifest + "delete all data" + export link (SP-2, SP-3) | P1-1 | Low | new `PrivacyInfo.xcprivacy`, `SettingsView.swift` | Manifest valid; delete resets to onboarding | Unit test of reset |
| P2-10 | Live Activity countdown to the next prayer / active lock (W-5) | P0-2 | Medium | new ActivityKit target | Lock-screen and Dynamic Island countdown | Device check |
| P2-11 | iCloud sync between devices (AC-2) | P1-1, P1-13 | High | `SharedStore.swift` | Log merges across two devices | Merge unit tests |
| P2-12 | Location refresh policy (PT-8, D-17): only geocode when moved > N km; handle time-zone change | — | Low | `MyPrayerApp.swift:21-26`, `AppModel.swift:58-67` | No geocode on foreground if not moved | Unit test |
| P2-13 | DST-safe fixed iqama (D-16) | — | Low | `PrayerTimesService.swift:53` | Correct on DST-change days | Unit test with a DST date |
| P2-14 | Dark-mode visual pass (U-2) | P0-2 | Low | Views | No contrast problems | Screenshots |

---

## P3 — Enhancements and descoped items

| ID | Description | Dependencies | Complexity | Files | Acceptance criteria | Required tests |
|---|---|---|---|---|---|---|
| P3-1 | Single theme source shared by app, widget and shield (U-1) | — | Low | `Components.swift`, `PrayerWidget.swift`, `ShieldConfigurationExtension.swift` | Colours defined once | — |
| P3-2 | One digit style everywhere (U-6, D-18) | Owner preference | Low | `Format.swift`, `TimetableImporter.swift` | Consistent digits | Unit test |
| P3-3 | Hijri month calendar, key dates, ±1 day adjustment (IC-2, IC-3) | — | Medium | new view, `Format.swift` | Correct dates for the current year | Unit test |
| P3-4 | Streak milestones (SK-3) | P1-12 | Low | `StatsView.swift` | Milestones shown | — |
| P3-5 | String Catalog (R-4); only if languages return | Owner re-scope | Low | all views | — | — |
| P3-6 | Quran, articles, Circles, accounts, Pro (QR-*, A-1, C-*, AC-1, SUB-1, U-7) | **Owner re-scope** | High | — | — | — |
| P3-7 | Android app, Chrome extension (AND-1, CHR-1) | **Owner re-scope** | High | — | — | — |
| P3-8 | App Store / TestFlight readiness (L-11, TD-5) | Apple distribution entitlement | Medium | `project.yml`, privacy manifest | Accepted TestFlight build | — |
