# How FivePrayer's "Check in" works, and what a Screen Time shield can do

Research for issue #4. Checked 2026-12-22. Public sources only: App Store listing and screenshots, App Store reviews, the developer's website, Apple documentation and Apple Developer Forums. The app binary was not examined.

## Short answer

- **FivePrayer's "Check in" does not log the prayer on the shield.** The shield text sends you to the FivePrayer app: *"It's time to Pray. Check in your phone on the FivePrayer App to Unlock the Phone."* Pressing the button takes you into FivePrayer, and you mark the prayer as prayed there. How it gets you into the app is not public (see 1.3).
- **A shield button can't open an app on its own before iOS 26.5.** A `ShieldActionDelegate` can only return `.none`, `.close` or `.defer`. Apple engineers have said several times that there is "not a supported way" to open the host app. The supported workaround is a local notification that the user taps.
- **iOS 26.5 adds a documented way: `ShieldActionResponse.openParentalControlsApp`.** It opens "your parental controls app that is responsible for shielding". Nobody has publicly confirmed that it works with `.individual` authorization, which is the kind صلاتي uses. Test it on a device.
- **Cancel = `.close`.** It closes the blocked app, which leaves the user on the Home Screen. صلاتي's secondary button already does this.

---

## 1. What FivePrayer's "Check in" does

### Confirmed (from public sources)

| Fact | Source |
|---|---|
| On iPhone the lock uses Screen Time (Family Controls) and needs iOS 16 or later. | fiveprayer.app FAQ [S3] |
| The first App Store screenshot shows the shield. Its title is the blocked app ("YouTube") plus "Blocked by FivePrayer". Its subtitle is "It's time to Pray / **Check in your phone on the FivePrayer App to Unlock the Phone.**" A teal primary button appears, but its label is cut off. | App Store screenshot 1 [S1] |
| "When a prayer time starts, the lock comes on. Pray, mark the prayer as prayed in FivePrayer, and your apps open again. If you don't, the lock lifts when that prayer's time ends." | FAQ [S3] |
| "**On iPhone, tap Check In on a blocked app to open it.**" | FAQ [S3] (the FAQPage JSON-LD on fiveprayer.app/faq) |
| "Pray, then mark in the app that you have prayed." The lock screen also offers "Remind Me Later" (a 5/10/15-minute snooze), "log the prayer as missed" and an "emergency skip". Strict Mode hides the snooze and the skip. | salah-lock page and FAQ [S3][S4] |
| Reviews describe marking the prayer **inside the app**. One says "when I mark as prayed and I get off the app it blocks all the apps again and when I get back on it I have to mark as prayed again" (GB, 2026-04-09). Another says "when i prayed i have to tap the button like 10 times" (GB, 2026-08-09). | App Store reviews, RSS feed of 200 reviews across 16 storefronts [S2] |

None of the public sources mention "Cancel". The owner says Cancel returns to the Home Screen, which matches `ShieldActionResponse.close` (section 2).

### Inferred (not confirmed)

- **"Check in" takes you to FivePrayer, and the prayer is logged there.** Three things point this way: the shield copy ("Check in … on the FivePrayer App"), the FAQ ("mark the prayer as prayed in FivePrayer") and the reviews about tapping in the app. In the FAQ sentence "tap Check In on a blocked app to open it", "it" most likely means FivePrayer, not the blocked app.
- **The mechanism is not public.** There are three possibilities:
  1. A **local notification** posted from the ShieldAction extension, which the user taps (the only supported route before iOS 26.5).
  2. **`.openParentalControlsApp`** on iOS 26.5 and later.
  3. A **private API**. Apple says App Review should reject this [S8][S9].

  The public material does not show which one FivePrayer uses. Only installing the app on a device would settle it.
- **Showing the blocked app's name is possible.** `ShieldConfigurationDataSource` receives the shielded `Application`, including its display name [S6]. Showing the blocked app's **icon** (the YouTube icon in the screenshot) is a different matter. `ShieldConfiguration.icon` is a `UIImage` that the extension has to supply [S6], and no public API turns an `ApplicationToken` into a `UIImage`. The screenshot is a marketing composite, so it is not proof that the real shield shows the app's icon.

## 2. What a ShieldActionDelegate can do

**API surface.** These come from Apple's documentation [S5]:

- `ShieldAction`:
  - `.primaryButtonPressed` and `.secondaryButtonPressed`, both iOS 15.
  - `.firstSecondarySubmenuItemPressed`, `.secondSecondarySubmenuItemPressed` and `.thirdSecondarySubmenuItemPressed`, all **iOS 26.4**.
- `ShieldActionResponse`:
  - `.none` (iOS 15): "the system doesn't need to take any additional action". The shield stays up unless the extension has removed the restriction in `ManagedSettingsStore` (صلاتي's primary button does exactly that).
  - `.close` (iOS 15): "close the current application or web browser". The user lands on the Home Screen.
  - `.defer` (iOS 15): delays the response. "The shield redraws its UI, which gives your extension … an opportunity to reconfigure the shield's appearance." Apple's example is waiting for a parent's approval.
  - **`.openParentalControlsApp` (iOS 26.5)**: "open your parental controls app that is responsible for shielding the application or web browser". The page has no discussion section and doesn't say which authorization modes it works with.
- The system never gives the extension the name of the shielded app. It passes only opaque tokens (`ApplicationToken`, `WebDomainToken`, `ActivityCategoryToken`) [S5].

**Opening the host app from a shield button**

- **iOS 15 to 26.4: not supported.** Apple Frameworks Engineers:
  - "Launching your parent app from your Shield Action extension is not currently supported." (forum thread 719905, Nov 2022) [S8]
  - "There's no supported way for you to your extension to open your main app with the APIs currently available." (accepted answer, 719905) [S8]
  - "There is not a supported way to do this. Some apps may have figured out ways to call up private API that should be rejected in App Review." (accepted answer, thread 766644, Oct 2024) [S9]

  Developers report several dead ends [S8]:
  - `UIApplication.shared.open` is unavailable in extensions.
  - `extensionContext.open` fails silently.
  - The responder-chain trick is broken on iOS 18 and later.
  - One app was rejected under guideline 2.5.1 for using `LSApplicationWorkspace` (May 2026).
- **Workaround that passes review: a local notification.** The extension posts a `UNNotificationRequest` and returns `.close` or `.defer`. The user taps the banner, which opens the app, optionally through a deep link. Developers report that it works but "adds ~1 second and an extra tap" [S8]. Apple doesn't document this pattern, but it uses only public API. It needs notification permission, and the user can ignore the banner.
- **iOS 26.5 and later: `.openParentalControlsApp`.** This is the first documented response that opens the app [S5]. Field reports are thin. Third-party code returns it on iOS 26.5 or later and falls back to a notification on older versions, and some of that code was not tested on hardware when it was merged [S10]. Two things are still open: whether it works with **`.individual`** authorization (self-control apps such as صلاتي) as well as `.child` (parental control), and whether the shield dismisses before the app opens. Treat it as "try first on 26.5 and later, keep the notification fallback".
- No WWDC session from 2023 to 2026 announced any other way to do this. Apple's Screen Time sessions are WWDC21 10123 and WWDC22 110336 [S7].

## 3. Limits on ShieldConfiguration's look

All fields are optional, and `nil` means the system default. The fields come from `ShieldConfiguration` [S6]:

| Element | What you control | Limits |
|---|---|---|
| Background | `backgroundBlurStyle: UIBlurEffect.Style?` and `backgroundColor: UIColor?` | `backgroundColor` is "a color … to use in the background blur effect". There is no image or gradient background and no custom view. |
| Icon | `icon: UIImage?`, "displayed in the center of the shield" | Any image bundled with the extension or read from the App Group. There is no public way to get the blocked app's own icon. |
| Title | `title: Label?`, shown below the icon | `Label(text: String, color: UIColor)`: plain text and a colour only. |
| Subtitle | `subtitle: Label?`, shown below the title | Same as the title. Apple suggests using it for "the reason for shielding the content". `\n` line breaks work, and صلاتي already uses them. |
| Primary button | `primaryButtonLabel: Label?` and `primaryButtonBackgroundColor: UIColor?` | A rounded-rectangle button. You set the label text, the label colour and the fill colour. |
| Secondary button | `secondaryButtonLabel: Label?` | Borderless, with no background. If it is `nil`, there is no secondary button. |
| Secondary submenu (iOS 26.4) | `secondaryButtonSubmenuItems: [String]?` | Up to 3 items. Each tap calls `first/second/thirdSecondarySubmenuItemPressed`. The system adds the Cancel item itself. |
| Fonts, layout, extra buttons | None | There is no font, size, weight, alignment or attributed-string API, no layout control, and no more than two buttons (plus the submenu on 26.4). |
| Localisation | Standard bundle localisation (`String(localized:)`) in the extension | Inferred: the extension is an ordinary bundle, and Apple does not document anything special. Strings come from the extension's own bundle. |

Runtime limits on the data source [S6]:

- It runs in a sandbox with **no network access**.
- It must return "as quickly as possible". If it is too slow, the system shows the **default** shield.
- It receives the display name, bundle ID or domain of what it is shielding.

## What this means for صلاتي (feeds #5)

1. **Keep "تسجيل الصلاة" logging directly on the shield** with `.none` (the current code). It is a better experience than FivePrayer's flow, needs no notification permission, and is fully supported.
2. If the owner wants the FivePrayer flow (button → app opens → log there):
   - On iOS 26.5 and later, return `.openParentalControlsApp`. Check first, on a device, that it works with `.individual` authorization.
   - On older iOS, post a local notification ("اضغط لتسجيل الصلاة") and return `.close`, or `.defer` to keep the shield up.
   - Wrap the new case in `if #available(iOS 26.5, *)`. It also needs the iOS 26.5 SDK (Xcode 26.5) or later to compile.
3. "Cancel" → `.close` is already correct.
4. Shield copy can follow FivePrayer's layout within the limits above:
   - title: "مقفل بواسطة صلاتي"
   - subtitle: the reason, e.g. "حان وقت صلاة العصر", plus a hint
   - two buttons

   Showing the blocked app's real icon is not possible. Its name is possible, through `application.localizedDisplayName`.

## Sources

- [S1] App Store listing and screenshots, *FivePrayer – Pray on Time* (id6755536905, Fiveprayer LLC, v2.48.2): https://apps.apple.com/us/app/fiveprayer-pray-on-time/id6755536905. Screenshot URLs came from `https://itunes.apple.com/lookup?id=6755536905`.
- [S2] App Store customer-review RSS feed: `https://itunes.apple.com/{cc}/rss/customerreviews/page={n}/id=6755536905/sortby=mostrecent/json`
- [S3] FivePrayer FAQ: https://fiveprayer.app/faq. Home page: https://fiveprayer.app/
- [S4] FivePrayer salah-lock guide: https://fiveprayer.app/salah-lock
- [S5] Apple, ManagedSettings:
  - `ShieldActionResponse` (including `.none`, `.close`, `.defer` and `.openParentalControlsApp`): https://developer.apple.com/documentation/managedsettings/shieldactionresponse
  - `ShieldActionDelegate`: https://developer.apple.com/documentation/managedsettings/shieldactiondelegate
  - `ShieldAction`: https://developer.apple.com/documentation/managedsettings/shieldaction
- [S6] Apple, ManagedSettingsUI:
  - `ShieldConfiguration` and its properties: https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration
  - `secondaryButtonSubmenuItems`: https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration/secondarybuttonsubmenuitems
  - `ShieldConfigurationDataSource`: https://developer.apple.com/documentation/managedsettingsui/shieldconfigurationdatasource
- [S7] WWDC22 *What's new in Screen Time API*: https://developer.apple.com/videos/play/wwdc2022/110336/. WWDC21 *Meet the Screen Time API*: https://developer.apple.com/videos/play/wwdc2021/10123/
- [S8] Apple Developer Forums 719905, "Open parent app from ShieldAction extension in iOS" (2022–2026, Frameworks Engineer answers): https://developer.apple.com/forums/thread/719905
- [S9] Apple Developer Forums 766644, "How to open parent app from `ShieldActionDelegate`" (accepted Frameworks Engineer answer, Oct 2024): https://developer.apple.com/forums/thread/766644
- [S10] A third-party example of `.openParentalControlsApp` with a notification fallback (secondary source, not tested on hardware): https://github.com/AdvayMonga/crashcards/pull/22
