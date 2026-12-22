# Adhan sounds: free recordings and iOS limits

Research for issue #13 (map #1). Date: 2026-12-22.

How this was checked: licence and author were read from each file's Commons page and API metadata, its Freesound page, or its archive.org item metadata. Each recording was downloaded, then measured with ffprobe and ffmpeg `silencedetect` and transcribed with Whisper (medium) to confirm what it contains. Apple behaviour comes from developer.apple.com docs, WWDC sessions and Developer Forums. No audio was committed.

## TL;DR

- **Bundle these:** Aaqib Azeez (CC0, studio quality) as the default voice. Malmö Mosque Fajr (CC BY 3.0) as the only clean, first-party Fajr with «الصلاة خير من النوم». Optionally add "Beautiful adhan" (CC0) as a slower, more melodic voice.
- **Notification sounds** must be under 30 s, in Linear PCM, IMA4, µLaw or aLaw, inside `.caf`, `.aiff` or `.wav`. AAC is not on the list. A longer file makes iOS play the default sound instead.
- **No supported way plays a full adhan (2–4 min) while the app is closed.** AlarmKit also expects a sound under 30 s, though it does break through silent mode and Focus. Critical Alerts need an Apple-approved entitlement meant for health, home and public-safety apps. Background audio cannot start from a suspended app.
- **Recommended pattern:** the notification plays a clip of 29 s or less that ends on a complete phrase. Tapping it opens the app, which plays the full adhan with `AVAudioPlayer`.
- **Size:** 4 voices, each a full `.m4a` (AAC 64 kbps mono, about 1.2 MB) plus a 29 s IMA4 mono `.caf` clip (about 0.65 MB), come to roughly **7–8 MB**.

## 1. Recordings

### Ranked shortlist

| # | Recording | Licence / attribution | Muezzin / place | Length, source quality | Fajr? | Verdict |
|---|---|---|---|---|---|---|
| 1 | [The Adhan – Aaqib Azeez](https://commons.wikimedia.org/wiki/File:The_Adhan_-_Muslim_Call_to_Prayer_-_Aaqib_Azeez.mp3) | **CC0**. No attribution required; crediting "Aaqib Azeez" is preferred. | Aaqib Azeez, studio recording (USA) | 86.5 s, MP3 134 kbps 44.1 kHz stereo, very low noise (floor ≈ −64 dB) | No | **Default voice.** Best provenance: the reciter runs a deliberate CC0 project ([category note](https://commons.wikimedia.org/wiki/Category:Recitations_of_the_Qur%27an_by_Aaqib_Azeez): "CC0 … NOT registered with YouTube Content ID"). Brisk and short. |
| 2 | [Eid al-Fitr Fajr azan, Malmö Mosque](https://commons.wikimedia.org/wiki/File:Eid_al-Fitr_Fajr_azan_at_Malm%C3%B6_Mosque_-_19_August_2012.webm) | **CC BY 3.0**. Credit "Islamic Center Malmö", link the licence, and say it was trimmed. | Besim Azemi, Malmö Mosque, Sweden (2012) | 247.6 s, video with Opus 48 kHz stereo audio, hall reverb, clean pauses | **Yes**: «الصلاة خير من النوم» ×2 at 188.2–206.8 s (checked word by word) | **Fajr voice.** First-party: uploaded from the mosque's own YouTube channel under CC BY, with a Commons licence review dated 2020-02-12. |
| 3 | [Beautiful adhan](https://commons.wikimedia.org/wiki/File:Beautiful_adhan.ogg) | **CC0** ("own work") | Not named (uploader Adam-synagda, 2022) | 154 s, Vorbis 64 kbps 44.1 kHz, warm reverb | No | Optional slow, melodic voice. Provenance is weaker: an anonymous "own work" claim. The low bitrate is fine for a phone speaker. |
| 4 | [ICR Friday 1st Adhan, Asim Javed (archive.org)](https://archive.org/details/icr-friday-prayer-1st-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed) | **CC0** set by the uploader, who appears to run the mosque's (ICR) archive | Asim Javed, ICR mosque, 2024 | 219.7 s, **FLAC / WAV** 44.1 kHz, live PA with room noise (≈ −33 dB) | No | Usable backup. The adhan ends at about 194 s, followed by du'a and speech that must be cut. Only 2 of this uploader's 7 ICR adhans carry any licence. |
| 5 | [Morning call to prayer, Bodufolhudhoo, Maldives (Freesound)](https://freesound.org/people/jrosin/sounds/861625/) | **CC BY 4.0**. Credit "jrosin (Freesound)". | Local island mosque, field recording (2026) | 4:44, FLAC 48 kHz/24-bit stereo, with crickets and sea in the background | **Yes** (Fajr) | Atmospheric second Fajr option. It is a field recording, not a clean voice. Downloading needs a Freesound login. |

Field recordings with the same kind of licence exist but make poor notification sounds because of traffic and multiple minarets: Hassan II Casablanca ([CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Llamada_a_oraci%C3%B3n_Mezquita_Hassan_II.wav)), Hamtramck Dhuhr ([CC BY 3.0](https://freesound.org/people/RJStefanski/sounds/255231/), 96 kHz/24-bit) and Istanbul ([CC BY 4.0](https://freesound.org/people/volivieri/sounds/161185/)). Avoid BY-SA when possible, because every trimmed clip must then carry BY-SA too.

### Flagged: do not bundle

| Recording | Problem |
|---|---|
| [Call to prayer by Sabah Fakhry](https://commons.wikimedia.org/wiki/File:Call_to_prayer_by_Sabah_Fakhry.mp3) ("Public domain") | The `PD-Old` tag rests on the adhan *text* dating from c. 622. The 1985 *performance and recording* is protected, and Fakhri died in 2021. The file was copied from YouTube. |
| archive.org [`adhan.notifications`](https://archive.org/details/adhan.notifications) (PD mark) | Commercial recordings (Mishary Alafasy Fajr, Nasser al-Qatami, Ahmed al-Imadi …) re-uploaded under a false public-domain mark. |
| archive.org [`adhan.recordings.from.doha.qatar`](https://archive.org/details/adhan.recordings.from.doha.qatar) (PD mark), including a Fajr | Off-air broadcast capture: the Fajr file ends with the announcer saying «رفع أذان الفجر وفق التوقيت المحلي لمدينة الدوحة وضواحيها». |
| Makkah / Madinah captures: [Commons Makkah videos](https://commons.wikimedia.org/wiki/File:Adhan,_Great_Mosque_of_Mecca_-_Jan_21,_2013.webm) (CC BY via third-party YouTube), [Freesound 33937](https://commons.wikimedia.org/wiki/File:33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg), [Oración Al-Azzan](https://commons.wikimedia.org/wiki/File:Oraci%C3%B3n_Al-Azzan.ogg), archive.org "Makkah Azan" | The uploader recorded or copied the Haram broadcast. The muezzin's performance rights are not theirs to license. |
| [Freesound 639494](https://freesound.org/people/sonically_sound/sounds/639494/) (CC0) | The page says "Extracted from youtube.com/watch?v=4dpqrKYI-n4", so the CC0 is not the uploader's to give. |
| archive.org "Adhan-Tounsi" (BY-NC-SA), "ashhado" (BY-NC), "Sheikh Farooq al Hadraawi Maghrib" (BY-NC-ND) | NC: avoid in a public repo. ND: forbids trimming altogether. |
| [Islamic call to worship.oga](https://commons.wikimedia.org/wiki/File:Islamic_call_to_worship.oga) | Not an adhan: it is a spoken lecture about the adhan (checked by transcript). |

Licences: [CC0](https://creativecommons.org/publicdomain/zero/1.0/) (no conditions), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) and [4.0](https://creativecommons.org/licenses/by/4.0/) (credit, licence link, note changes). For CC BY files, add a small «حقوق الأصوات» row in Settings, or a `CREDITS` file shipped in the bundle, with: title, author, source URL, licence and "trimmed and converted".

## 2. iOS limits

| Mechanism | Plays a full adhan with the app closed? | Facts |
|---|---|---|
| **Local notification sound** (current) | No, under 30 s only | Formats: Linear PCM, MA4 (IMA/ADPCM), µLaw, aLaw, inside `aiff`, `wav` or `caf`. *"Sound files must be less than 30 seconds in length. If the sound file is longer than 30 seconds, the system plays the default sound instead."* Lookup order: app container `Library/Sounds`, an App Group container's `Library/Sounds`, then the main bundle. ([UNNotificationSound](https://developer.apple.com/documentation/usernotifications/unnotificationsound)) |
| **Time Sensitive** (already used, `interruptionLevel = .timeSensitive`) | No | Breaks through Focus and Notification Summary, and the user can switch it off ([doc](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive)). It does **not** bypass the Ring/Silent switch: only Critical does ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)). |
| **Critical Alerts** | No (same under-30 s sound rule) | Bypass mute and Do Not Disturb, and need *"a special entitlement issued by Apple"* ([doc](https://developer.apple.com/documentation/usernotifications/unnotificationsound/criticalsoundnamed(_:)), [entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.usernotifications.critical-alerts)). The HIG says they *"typically come from governmental and public agencies or apps that help people manage their health or home"*. An adhan app is very unlikely to be approved, even on a personal team. |
| **AlarmKit** (iOS 26) | **No, not reliably** | Breaks through silent mode and Focus. The user opts in per app, and `NSAlarmKitUsageDescription` is required. The custom sound is `AlertConfiguration.AlertSound.named(_:)`, with the file *"in your app's main bundle or Library/Sounds folder of your app's data container"* ([WWDC25-230](https://developer.apple.com/videos/play/wwdc2025/230/), [sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)). The docs state no length limit, but an Apple engineer requires *"supported format and less than 30 seconds"* ([forum 797172](https://developer.apple.com/forums/thread/797172)). Looping changed between versions: the sound played once on 26.0 and repeats until Stop on 26.1 ([forum 806697](https://developer.apple.com/forums/thread/806697)), so a clip would repeat. In iOS 26 betas, developers reported that bundle files play while `Library/Sounds` files fall back to the default tone ([797172](https://developer.apple.com/forums/thread/797172); see also [798140](https://developer.apple.com/forums/thread/798140), titled "Custom sounds in Library/Sounds do not play"). Prefer bundle sounds for AlarmKit. Only one developer claims multi-minute playback, and calls it flaky. |
| **Live Activity** | No | Can only play an `AlertConfiguration.sound` when an update arrives ([doc](https://developer.apple.com/documentation/activitykit/alertconfiguration)). It cannot be updated at a time of its own choosing without the app running or a push, and there is no server. |
| **Background audio** | No | Audio cannot start from a suspended app. Keeping the app alive with silent audio breaks [App Review 2.5.4](https://developer.apple.com/app-store/review/guidelines/#software-requirements) ("only … for their intended purposes"), drains the battery, and is killed by calls and other audio. |
| **Notification Content Extension** | Only after the user long-presses | The expanded notification can show a play button (`mediaPlayPauseButtonType`, [doc](https://developer.apple.com/documentation/usernotificationsui/unnotificationcontentextension/mediaplaypausebuttontype)) that plays the full file from the App Group. This is an optional extra. |

**Conclusion.** The notification plays a clip of 29 s or less. Tapping it, or the "صلّيت" flow, opens the app, which plays the full adhan in-app. A possible per-prayer extra is "منبّه" via AlarmKit (for example for Fajr in silent mode), using a bundled clip of under 30 s. Expect it to repeat until Stop on iOS 26.1 and later.

For the per-prayer choice: **أذان** = `UNNotificationSound(named:)`; **نغمة** = `.default`; **صامت** = `sound = nil` (the banner still appears).

## 3. Cutting the clip, and size

### Where to cut

- End on a **complete phrase, in a breath pause**, with a 0.5–1 s fade-out. Never cut mid-word, and never end on «أشهد أن لا إله» without «إلا الله» (meaning truncated).
- **Opening clip**, the usual choice: the four «الله أكبر», optionally plus the first «أشهد أن لا إله إلا الله» if it fits. Slow Levantine or Hijazi styles fill about 25–30 s with the takbirat alone.
- **Fajr clip:** «الصلاة خير من النوم» ×2 is the phrase that marks Fajr.
- **Alternative:** the closing «الله أكبر الله أكبر، لا إله إلا الله», which is short and complete in meaning.
- Keep the clip at **≤ 29.5 s** (the current code uses 29 s) and trim the leading silence.

Measured cut points (`silencedetect` −28/−35 dB plus transcript):

| Recording | Clip | In → out | Length |
|---|---|---|---|
| Aaqib Azeez | takbirat + «أشهد أن لا إله إلا الله» ×2 | 0.4 → 26.9 | 26.5 s |
| Aaqib Azeez | closing takbir + tahlil | 71.5 → 84.0 | 12.5 s |
| Malmö (Fajr) | four takbirat | 4.9 → 26.3 | 21.4 s |
| Malmö (Fajr) | «الصلاة خير من النوم» ×2 | 188.0 → 206.8 | 18.8 s |
| Beautiful adhan | first «الله أكبر الله أكبر» (the full four take 30.7 s, too long) | 0.9 → 16.2 | 15.3 s |
| Beautiful adhan | closing takbir + tahlil | 123.2 → 152.3 | 29.1 s |
| ICR Asim Javed | takbirat | 0.0 → 24.6 | 24.6 s |

For **user imports**, `AdhanSounds.importFile` currently hard-cuts at 29 s, often mid-word. A simple improvement: find the last pause of at least 300 ms before 29 s (an RMS threshold on the PCM buffers already being read), cut there, and apply a short fade.

### Size (measured with ffmpeg on a real 29 s / 154 s adhan)

| Format | 29 s clip | Full adhan, about 154 s |
|---|---|---|
| CAF Linear PCM 16-bit 44.1 kHz stereo (what `importFile` writes today for stereo input) | 4.9 MB | n/a |
| CAF Linear PCM 16-bit 44.1 kHz mono | 2.4 MB | n/a |
| **CAF IMA4 44.1 kHz mono** | **0.65 MB** | n/a |
| CAF IMA4 22.05 kHz mono | 0.32 MB | n/a |
| M4A AAC 64 kbps mono (in-app playback only) | n/a | 1.2 MB |
| M4A AAC 128 kbps stereo | n/a | 2.4 MB |

- **3 voices:** about 5.5 MB. **5 voices:** about 9.5 MB (each a full m4a plus an IMA4 clip). If clips are cut at first launch from the bundled m4a into `Library/Sounds`, the bundle shrinks to about 1.2 MB per voice.
- Switch `importFile` to write **IMA4 mono** (`kAudioFormatAppleIMA4`, `AVNumberOfChannelsKey: 1`). It is about 4–8× smaller than today's PCM and allowed for notification sounds. Verify on device that `AVAudioFile` writes it.
- Do not use AAC-in-CAF for notification sounds: it is not in Apple's list.
