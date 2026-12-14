# Feature comparison matrix

Generated from one requirement table. Every status was checked against the code at commit `fbbb995`.
No feature has been run on a physical iPhone yet, so nothing that depends on device behaviour can be COMPLETE.

## Totals

| Status | Requirements |
|---|---|
| COMPLETE | 1 |
| PARTIALLY COMPLETE | 15 |
| UI ONLY | 0 |
| MOCKED | 0 |
| NOT IMPLEMENTED | 37 |
| BLOCKED | 4 |
| NEEDS VERIFICATION | 38 |
| **Total** | **95** |

11 of the NOT IMPLEMENTED rows were descoped by the owner on 2026-12-13 (personal app, Arabic only, no Pro, no Quran / articles / Circles).

## Matrix

| ID | Feature | Requirement | Current status | Implementation evidence | Missing work | Priority | Note |
|---|---|---|---|---|---|---|---|
| PT-1 | Prayer Times | Five daily times from device location | NEEDS VERIFICATION | Shared/Scheduling/PrayerTimesService.swift:32-48 (Adhan 1.4+) | Run on device; compare against an official timetable for the user's city | P0 |  |
| PT-2 | Prayer Times | Multiple calculation methods | NEEDS VERIFICATION | Shared/Core/Models.swift:57-79; PrayerTimesService.swift:12-29 (12 methods) | Device check per method; Diyanet is approximated by the library | P1 |  |
| PT-3 | Prayer Times | Asr juristic method (Hanafi / Shafi'i) | NEEDS VERIFICATION | PrayerTimesService.swift:38; SettingsView.swift:31 | Device check | P2 |  |
| PT-4 | Prayer Times | High-latitude handling | NOT IMPLEMENTED | params.highLatitudeRule never set (PrayerTimesService.swift:37-41) | Set a rule (e.g. recommended(for:)) and expose it in settings | P1 |  |
| PT-5 | Prayer Times | Manual per-prayer adjustment (minutes) | NEEDS VERIFICATION | Models.swift:106-133; PrayerTimesService.swift:42-46; SettingsView.swift:34-53 | Device check | P2 | Beyond original |
| PT-6 | Prayer Times | Sunrise (shuruq) time | NEEDS VERIFICATION | PrayerTimesService.swift:47; TodayView.swift:96-105 | Device check | P2 |  |
| PT-7 | Prayer Times | Manual city / coordinates without GPS | NOT IMPLEMENTED | Only CLLocationManager (App/LocationProvider.swift) | City search or manual coordinates | P1 |  |
| PT-8 | Prayer Times | Auto-update location when travelling | PARTIALLY COMPLETE | Location refreshed only when app comes to foreground (MyPrayerApp.swift:21-26) | Background location or time-zone change handling; widgets/notifications use stale coordinates until app is opened | P2 |  |
| PT-9 | Prayer Times | Next-prayer countdown | NEEDS VERIFICATION | TodayView.swift:45-53 | Device check | P1 |  |
| PT-10 | Prayer Times | Home-mosque iqama times (offset or fixed) | NEEDS VERIFICATION | Models.swift:138-151; PrayerTimesService.swift:50-56; MosqueView.swift:149-198 | Device check; DST-day edge case | P1 | Beyond original |
| PT-11 | Prayer Times | Automatic mosque timetable sync (Mawaqit) | BLOCKED | Not implemented; Mawaqit robots.txt blocks Anthropic crawlers, official API needs a key | Official API key + docs from Mawaqit | P1 | Owner requested |
| PT-12 | Prayer Times | Import mosque timetable from screenshot (OCR) | NEEDS VERIFICATION | App/TimetableImporter.swift; App/Views/ImportTimetableView.swift | Parser only tested with synthetic data (Python port); needs real Mawaqit screenshots; offset-only rows dropped | P1 | Beyond original |
| N-1 | Adhan & Notifications | Notification at each adhan | NEEDS VERIFICATION | Shared/Scheduling/NotificationScheduler.swift:12-63 | Device check incl. time-sensitive delivery under Focus | P0 |  |
| N-2 | Adhan & Notifications | Adhan audio sound | NOT IMPLEMENTED | c.sound = .default (NotificationScheduler.swift:39) | Bundled, licensed adhan clip ≤30 s (.caf) | P1 |  |
| N-3 | Adhan & Notifications | Choose adhan per prayer | NOT IMPLEMENTED | No per-prayer sound setting | Per-prayer sound picker | P2 |  |
| N-4 | Adhan & Notifications | Reliable Fajr alarm | NOT IMPLEMENTED | Fajr uses the same notification as others | AlarmKit (iOS 26+) alarm for Fajr, fallback to critical-style repeated notifications | P1 |  |
| N-5 | Adhan & Notifications | Reminder before iqama | NEEDS VERIFICATION | NotificationScheduler.swift:46-58; MosqueView.swift:138-139 | Device check | P1 | Beyond original |
| N-6 | Adhan & Notifications | Reminder before adhan / per-prayer toggles | NOT IMPLEMENTED | Single global toggle (Models.swift:94) | Per-prayer on/off and pre-adhan reminder | P2 |  |
| N-7 | Adhan & Notifications | Handle denied notification permission | PARTIALLY COMPLETE | Request button only (SettingsView.swift:57-59, OnboardingView.swift:62-68) | Read authorization status; deep link to Settings when denied | P1 |  |
| N-8 | Adhan & Notifications | Full-screen overlay reminder | BLOCKED | iOS forbids drawing over other apps; the Screen Time shield is the substitute (ShieldConfigurationExtension.swift) | None possible; shield already covers locked apps | P3 | Platform restriction |
| N-9 | Adhan & Notifications | Notifications keep coming without opening the app | PARTIALLY COMPLETE | Only 6 days scheduled (NotificationScheduler.swift:27); replenished by app foreground or ActivityMonitor intervalDidEnd (ActivityMonitorExtension.swift:20) which only fires when the lock is enabled | BGAppRefreshTask replenishment and/or lock-independent DeviceActivity heartbeat | P0 |  |
| L-1 | App Lock | Screen Time authorization (individual) | NEEDS VERIFICATION | AppModel.swift:113-121; LockView.swift:22-26 | Device check (paid team + Family Controls dev entitlement) | P0 |  |
| L-2 | App Lock | Choose apps, categories, websites | NEEDS VERIFICATION | LockView.swift:36-53, 105-106; SharedStore.swift:49-52 | Device check | P0 |  |
| L-3 | App Lock | Lock automatically at prayer time while app is closed | NEEDS VERIFICATION | LockScheduler.swift:76-101 (non-repeating DeviceActivitySchedule with full date components); ActivityMonitorExtension.swift:6-12 | Highest technical risk: confirm DeviceActivity honours full-date non-repeating schedules and fires intervalDidStart on time | P0 |  |
| L-4 | App Lock | Unlock when prayer is logged | NEEDS VERIFICATION | AppModel.swift:92-101; LockScheduler.swift:145-148 | Device check | P0 |  |
| L-5 | App Lock | Custom lock (shield) screen | NEEDS VERIFICATION | Extensions/ShieldConfig/ShieldConfigurationExtension.swift | Device check of Arabic layout in shield | P0 |  |
| L-6 | App Lock | Shield button opens the app | PARTIALLY COMPLETE | Sends a notification instead (ShieldActionExtension.swift:21-35) | Platform cannot open host app from shield; notification is the accepted workaround | P3 | Platform restriction |
| L-7 | App Lock | Lock timing options (adhan/iqama, delay, auto-unlock, which prayers) | NEEDS VERIFICATION | Models.swift:97-102; LockScheduler.swift:43-53; LockView.swift:55-80 | Device check | P1 |  |
| L-8 | App Lock | Emergency unlock with friction | PARTIALLY COMPLETE | HoldButton 3 s (Components.swift:15-49); AppModel.swift:153-160 | No limit, cooldown or per-period counter; widget not refreshed after unlock | P2 |  |
| L-9 | App Lock | Self-sustaining reschedule chain | NEEDS VERIFICATION | ActivityMonitorExtension.swift:11,19; LockScheduler.swift:56-72 (24 h horizon) | Verify chain survives days without app launch and device reboot | P0 |  |
| L-10 | App Lock | Tamper resistance | BLOCKED | User can revoke Screen Time access in iOS Settings; app cannot prevent it | Detect revocation on launch and warn; nothing stronger is possible for .individual | P2 | Platform restriction |
| L-11 | App Lock | App Store / TestFlight distribution | BLOCKED | Family Controls distribution entitlement requires Apple approval | Request entitlement only if distribution is ever wanted | P3 | Not needed for personal Xcode installs |
| L-12 | App Lock | Test-lock mode | NEEDS VERIFICATION | AppModel.swift:144-151; LockView.swift:96-101 | Device check | P2 | Beyond original |
| L-13 | App Lock | Isha lock after midnight recovered by app | PARTIALLY COMPLETE | syncNow only checks today's windows (LockScheduler.swift:104-116) | Also check previous day's Isha window | P2 |  |
| T-1 | Prayer Tracker | One-tap prayer logging | NEEDS VERIFICATION | TodayView.swift:143-155; Components.swift:72-91 | Device check | P0 |  |
| T-2 | Prayer Tracker | Record mosque / home | NEEDS VERIFICATION | Models.swift:155-177 | Device check | P2 | Beyond original |
| T-3 | Prayer Tracker | Record late (qada) prayers | NEEDS VERIFICATION | Models.swift:157-176; AppModel.swift:84-90; PrayerTimesService.swift:59-69 | Device check | P1 | Owner requested |
| T-4 | Prayer Tracker | Edit past days | NEEDS VERIFICATION | TodayView.swift:67-91 (30 days back) | Device check | P1 |  |
| T-5 | Prayer Tracker | Persistent storage | NEEDS VERIFICATION | SharedStore.swift:39-42 (JSON in App Group UserDefaults) | Device check; no backup (see AC-3) | P0 |  |
| T-6 | Prayer Tracker | Log from widget or notification | NOT IMPLEMENTED | No AppIntent / notification actions | Interactive widget button + notification action 'صلّيت' | P1 |  |
| ST-1 | Statistics | Weekly chart | NEEDS VERIFICATION | StatsView.swift:19-34 | Device check | P2 |  |
| ST-2 | Statistics | Monthly view | PARTIALLY COMPLETE | 35-day grid (StatsView.swift:36-56) | Not weekday-aligned, no weekday headers, no month navigation | P2 |  |
| ST-3 | Statistics | Per-prayer consistency | NEEDS VERIFICATION | AppModel.swift:235-240; StatsView.swift:58-71 | Device check | P2 |  |
| SK-1 | Streak | Current streak | NEEDS VERIFICATION | AppModel.swift:206-216 | Counts qada days as complete — product decision needed | P1 |  |
| SK-2 | Streak | Best streak | NEEDS VERIFICATION | AppModel.swift:218-228 | Same qada question | P2 |  |
| SK-3 | Streak | Milestones / celebrations | NOT IMPLEMENTED | — | Milestone feedback | P3 |  |
| C-1 | Prayer Circle | Groups joined by code | NOT IMPLEMENTED | — | Requires backend + accounts | P3 | Descoped by owner (2026-12-13) |
| C-2 | Prayer Circle | Member profiles and photos | NOT IMPLEMENTED | — | Requires backend | P3 | Descoped by owner (2026-12-13) |
| C-3 | Prayer Circle | Nudge notifications | NOT IMPLEMENTED | — | Requires push backend | P3 | Descoped by owner (2026-12-13) |
| Q-1 | Qibla | Qibla direction compass | NOT IMPLEMENTED | — | Adhan's Qibla(coordinates) + CLHeading compass view | P2 | Not in original listing; in owner's master list |
| QR-1 | Quran | Quran text reader | NOT IMPLEMENTED | — | Licensed text source (e.g. Tanzil) | P3 | Descoped by owner (2026-12-13) |
| QR-2 | Quran | Reciter audio, full-surah playback | NOT IMPLEMENTED | — | Audio source + licensing | P3 | Descoped by owner (2026-12-13) |
| QR-3 | Quran | Translations | NOT IMPLEMENTED | — | — | P3 | Descoped by owner (2026-12-13) |
| IC-1 | Islamic Calendar | Hijri date shown | NEEDS VERIFICATION | Shared/Core/Format.swift:18-24; TodayView.swift:34 | Device check; Umm al-Qura only | P2 |  |
| IC-2 | Islamic Calendar | Hijri month view and key dates | NOT IMPLEMENTED | — | Calendar screen with Ramadan, Eid, etc. | P3 |  |
| IC-3 | Islamic Calendar | Hijri day adjustment (±1) | NOT IMPLEMENTED | — | Setting for local moon-sighting difference | P3 |  |
| A-1 | Islamic Content | Articles / learning library | NOT IMPLEMENTED | — | Own or licensed content | P3 | Descoped by owner (2026-12-13) |
| W-1 | Widgets | Home-screen widgets (S/M/L) | NEEDS VERIFICATION | Extensions/PrayerWidget/PrayerWidget.swift:84-233 | Device check | P1 | Owner requested |
| W-2 | Widgets | Lock-screen widgets | NEEDS VERIFICATION | PrayerWidget.swift:235-270 | Device check | P1 |  |
| W-3 | Widgets | Widget refresh when lock state changes | PARTIALLY COMPLETE | Only the app calls reloadAllTimelines (AppModel.swift:38,108) | ActivityMonitor and emergencyUnlock should reload widgets | P2 |  |
| W-4 | Widgets | Interactive widget (mark prayed) | NOT IMPLEMENTED | — | AppIntent button (iOS 17) | P2 |  |
| W-5 | Widgets | Live Activity / Dynamic Island countdown | NOT IMPLEMENTED | — | ActivityKit Live Activity | P2 |  |
| W-6 | Widgets | Apple Watch / StandBy | NOT IMPLEMENTED | — | — | P3 |  |
| O-1 | Offline | Prayer times without internet | NEEDS VERIFICATION | Local calculation (PrayerTimesService.swift) | Device check in airplane mode | P1 |  |
| O-2 | Offline | All personal data local | NEEDS VERIFICATION | SharedStore.swift; only network use is MapKit search and reverse geocoding | Device check | P1 |  |
| AC-1 | Account & Sync | Sign-in | NOT IMPLEMENTED | — | — | P3 | Descoped by owner (2026-12-13) (personal app) |
| AC-2 | Account & Sync | Cloud sync between devices | NOT IMPLEMENTED | — | iCloud (CloudKit / KVS) without own backend | P2 |  |
| AC-3 | Account & Sync | Backup / export / restore of history | NOT IMPLEMENTED | Deleting the app loses all history | iCloud backup or JSON export/import | P1 |  |
| SUB-1 | Subscription | Free / Pro paywall | NOT IMPLEMENTED | — | — | P3 | Descoped by owner (2026-12-13) |
| U-1 | UI/UX | Consistent design tokens | PARTIALLY COMPLETE | Theme in Components.swift:4-12, duplicated as WTheme in PrayerWidget.swift:61-77 | Single shared theme; asset-catalog colours | P3 |  |
| U-2 | UI/UX | Dark mode | NEEDS VERIFICATION | System backgrounds used; fixed dark-green header gradient | Visual check in dark mode | P2 |  |
| U-3 | UI/UX | Accessibility (VoiceOver, Dynamic Type) | PARTIALLY COMPLETE | 0 accessibilityLabel uses; icon-only buttons (TodayView.swift:80,89,143-153; MosqueView.swift:71) | Labels for icon buttons; check Dynamic Type in widgets and header | P2 |  |
| U-4 | UI/UX | Loading and error states | PARTIALLY COMPLETE | Present for mosque search and import; location errors swallowed (LocationProvider.swift:45-47) | Show location failures | P2 |  |
| U-5 | UI/UX | Onboarding | PARTIALLY COMPLETE | OnboardingView.swift | Dead end when location is denied or fails (lines 42-57): no skip | P0 |  |
| U-6 | UI/UX | Arabic typography and digits | PARTIALLY COMPLETE | System font; Arabic-Indic digits from Locale 'ar' but Latin digits in importer (TimetableImporter.swift:211-213) | Pick one digit style; consider an Arabic display font | P3 |  |
| U-7 | UI/UX | Support centre / What's New | NOT IMPLEMENTED | — | — | P3 | Descoped by owner (2026-12-13) |
| BE-1 | Backend & Database | Server backend | NOT IMPLEMENTED | None by design (on-device app) | Only needed for Circles / sync | P3 | Not needed for current scope |
| BE-2 | Backend & Database | Local data model and persistence | PARTIALLY COMPLETE | Models.swift; SharedStore.swift (JSON blobs in UserDefaults, keys .v1) | No schema versioning/migration plan beyond tolerant decode; read-modify-write races between app and extensions; whole-log rewrite on each change | P1 |  |
| SP-1 | Security & Privacy | No personal data leaves the device | NEEDS VERIFICATION | No networking code except MapKit/CLGeocoder (Apple) | Device check | P1 |  |
| SP-2 | Security & Privacy | Privacy manifest (PrivacyInfo.xcprivacy) | NOT IMPLEMENTED | File absent; UserDefaults is a required-reason API | Add manifest (needed for App Store/TestFlight) | P2 |  |
| SP-3 | Security & Privacy | In-app data deletion / export (GDPR-style) | NOT IMPLEMENTED | — | 'Delete all data' and export | P2 |  |
| SP-4 | Security & Privacy | No personal data in public repository | PARTIALLY COMPLETE | Repo has no secrets, but all 4 commits are authored with the owner's personal email | Rewrite history with GitHub noreply email (needs force-push approval) | P0 |  |
| R-1 | Localization & RTL | Arabic UI | NEEDS VERIFICATION | All UI strings in Arabic; CFBundleDevelopmentRegion ar (project.yml) | Device check | P0 | Owner requested Arabic only |
| R-2 | Localization & RTL | Right-to-left layout | NEEDS VERIFICATION | Forced RTL in MyPrayerApp.swift:15 and PrayerWidget.swift:94 | Device check incl. shield and chevron directions | P0 |  |
| R-3 | Localization & RTL | Other languages | NOT IMPLEMENTED | — | — | P3 | Descoped by owner (2026-12-13) |
| R-4 | Localization & RTL | String catalog / localizable strings | NOT IMPLEMENTED | Strings hard-coded in views | Only needed if languages are added | P3 |  |
| IOS-1 | iOS app | Native SwiftUI app + 4 extensions | NEEDS VERIFICATION | project.yml (MyPrayer, ActivityMonitor, ShieldConfig, ShieldAction, PrayerWidget) | Signed device install never performed | P0 |  |
| IOS-2 | iOS app | Entitlements and App Group configured | NEEDS VERIFICATION | project.yml:56-61, 83-87, 106-110, 129-133, 155-158 | CI builds with CODE_SIGNING_ALLOWED=NO so entitlements are never validated | P0 |  |
| AND-1 | Android | Android app | NOT IMPLEMENTED | — | Separate codebase; Android lock uses Accessibility/UsageStats with Play policy limits | P3 | Not in owner scope |
| CHR-1 | Chrome extension | Chrome extension | NOT IMPLEMENTED | — | declarativeNetRequest-based site blocker | P3 | Not in owner scope |
| TD-1 | Testing & Deployment | CI build | COMPLETE | Workflow .github/workflows/build.yml; runs 49167060410, 49169440155, 49242250054 all BUILD SUCCEEDED | — | P1 |  |
| TD-2 | Testing & Deployment | Unit tests | NOT IMPLEMENTED | No test target | Tests for PrayerTimesService, LockScheduler windows, TimetableImporter.parse, streaks | P0 |  |
| TD-3 | Testing & Deployment | UI tests | NOT IMPLEMENTED | — | Smoke tests for onboarding and logging | P2 |  |
| TD-4 | Testing & Deployment | Device test plan for Screen Time | NOT IMPLEMENTED | — | Written checklist run on the owner's iPhone | P0 |  |
| TD-5 | Testing & Deployment | Signed builds / TestFlight | NOT IMPLEMENTED | — | Not needed for personal installs | P3 |  |
