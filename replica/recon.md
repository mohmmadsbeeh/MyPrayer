# Recon map: FivePrayer – Pray on Time → صلاتي (My Prayer)

Source: App Store listing (US + TR), id6755536905, read 2026-12-13. Public sources only.

## Scope (decided with user)
- Personal use, Arabic only, iPhone, no paywall, no accounts.
- Focus: **app locker at prayer time**. Added (not in original): **nearest / home mosque + iqama times**.

## Original app functions
| # | Function | Clone |
|---|---|---|
| 1 | Prayer times (5) by location | ✅ |
| 2 | Adhan notifications | ✅ (default sound) |
| 3 | Reliable Fajr alarm | ➖ time-sensitive notification |
| 4 | Overlay reminder | ✅ via Screen Time shield |
| 5 | App blocker until prayed | ✅ core |
| 6 | One-tap prayer tracker | ✅ (+ mosque/home) |
| 7 | Streak | ✅ |
| 8 | Weekly/monthly stats | ✅ |
| 9 | Quran player | ⛔ out of scope |
| 10 | Articles | ⛔ out of scope |
| 11 | Circles (social) | ⛔ out of scope |
| 12 | Onboarding | ✅ |
| 13 | 20 languages | ➖ Arabic only |
| 14 | Pro subscription | ⛔ not wanted |
| 15 | Support center / What's new | ⛔ |
| — | Chrome extension, Creator Program | ⛔ |

## Screens
S01 Onboarding (welcome, location, notifications, Screen Time + app picker, done)
S02 Today (header: date, hijri, streak, next-prayer countdown; active-lock banner; 5 prayers + sunrise, iqama times, mark button)
S03 Lock (authorization, toggle, app picker, trigger adhan/iqama, delay, auto-unlock, per-prayer toggles, upcoming locks, test lock)
S04 Mosque (home mosque card, directions/call, iqama offsets, reminder; map + nearest list)
S05 Stats (streaks, mosque count, 7-day chart, 35-day heatmap, per-prayer rate)
S06 Settings (location, method, Asr madhab, notifications)
S07 Shield (system shield screen, Arabic)

## Flows
F01 Adhan → apps locked → user prays → Today "صلّيت" → where? → unlocked (2 taps)
F02 Pick home mosque: Mosque tab → tap result → "اجعله مسجدي" (2 taps)
F03 Emergency unlock: hold 3 s (counted)

## Data (on device, App Group UserDefaults)
AppSettings, PrayerLog (day → salah → home|mosque), Mosque (name, coord, phone, iqama offsets), FamilyActivitySelection, ActiveLock, emergencyUnlocks.

## Hard parts
1. Screen Time scheduling must survive without the app open → monitor extension re-schedules itself.
2. DeviceActivity windows ≥ 15 min, ≤ 20 activities → only next 24 h scheduled.
3. Family Controls entitlement (distribution needs Apple approval; dev OK for personal use).

Size: S–M.
