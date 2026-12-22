# Why iOS shows its default shield instead of صلاتي's shield

Research for [#2](https://github.com/mohmmadsbeeh/MyPrayer/issues/2). Written 2026-12-22 against `main` @ `c3cf487`.

**Symptom.** Opening a locked app shows the system shield ("Eingeschränkt — Du kannst „Muse" nicht verwenden, weil die App eingeschränkt ist." with a single **OK** button). It should show the custom shield from `Extensions/ShieldConfig/ShieldConfigurationExtension.swift`: the icon, an Arabic title, and two buttons. Locking itself works.

## Answer

The cause is almost certainly a typo in `project.yml`. Both shield extensions declare an **extension point that does not exist**:

| Target | `project.yml` today | Correct value |
|---|---|---|
| ShieldConfig | `com.apple.ManagedConfiguration.shield-configuration-service` | **`com.apple.ManagedSettingsUI.shield-configuration-service`** |
| ShieldAction | `com.apple.ManagedConfiguration.shield-action-service` | **`com.apple.ManagedSettings.shield-action-service`** |
| ActivityMonitor | `com.apple.deviceactivity.monitor-extension` | already correct, which is why locking works |

- **Sources for the correct values:**
  - For ShieldConfig, an Apple Frameworks Engineer gave the value `com.apple.ManagedSettingsUI.shield-configuration-service` as the accepted answer to "What is the NSExtensionPointIdentifier for ShieldConfigurationProvider". ([forum 683110](https://developer.apple.com/forums/thread/683110))
  - For ShieldAction, `com.apple.ManagedSettings.shield-action-service` is the value Xcode's Shield Action template writes. App Store Connect rejected a build that used the `ManagedSettingsUI` spelling instead. ([forum 814945](https://developer.apple.com/forums/thread/814945))
  - Apple's [`NSExtensionPointIdentifier`](https://developer.apple.com/documentation/bundleresources/information-property-list/nsextension/nsextensionpointidentifier) page does not list the values. Xcode's templates and the forum answers above are the only references.
- **Corroboration.** A GitHub code search on 2026-12-22 found:
  - 99 of 100 public files using `com.apple.ManagedSettingsUI.shield-configuration-service`;
  - 95 of 100 using `com.apple.ManagedSettings.shield-action-service`;
  - `com.apple.ManagedConfiguration.shield-*` in only 2 files: this repo and one other XcodeGen project.
- **Why this explains every symptom:**
  - iOS finds extensions by their extension point. If no extension in the app is registered for the shield-configuration point, nothing provides a configuration, so the system shows its default shield.
  - The system shield has a single OK button and nothing that calls ShieldAction. That matches the screenshot exactly. ShieldAction is broken by the same typo but nobody can see it, because its buttons are never shown.
  - Xcode and `xcodebuild` do not check this key, so CI stays green. Only App Store Connect validates it, as forum 814945 shows. Nothing ever validates it for builds you sign and install yourself.

**Recommended fix (for #3):** correct the two `NSExtensionPointIdentifier` values in `project.yml`. Then delete the app from the phone, install the new build (registration happens at install time), pick the apps again, and run a test lock. Add a CI assertion (checklist A below) so this cannot happen again.

## Other known causes, ranked for this project

Fix #1 first. If the default shield still appears afterwards, work down this list.

1. **Wrong `NSExtensionPointIdentifier`.** Explained above. **Confirmed from the repo**, near-certain.

2. **The re-signing step drops or mismatches the extensions' entitlements.** Medium likelihood, since the owner's signing tool is unknown.
   - **What each extension needs:** a provisioning profile for its own bundle ID (`com.myprayer.app.shieldconfig`, `…shieldaction`). That profile must contain `com.apple.developer.family-controls` and the App Group.
   - **The CI signature doesn't carry over.** CI signs with ad-hoc `-s -` and embeds entitlements, but a real re-sign replaces that signature. The entitlements that count are the ones the tool writes, and they are limited to what the profile allows.
   - **Tools can get this wrong.** Some re-signers apply the main app's profile to every `.appex`, or remove entitlements the profile doesn't grant.
   - **Profile type matters.** A Development profile grants Family Controls (Development) automatically. Ad Hoc and App Store profiles need Apple's Family Controls (Distribution) approval for each bundle ID, extensions included. Owners report the shield extension showing only "(Development)" until it gets its own approval. Sources: [entitlement docs](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.family-controls), [request form](https://developer.apple.com/contact/request/family-controls-distribution), forums [824192](https://developer.apple.com/forums/thread/824192), [825312](https://developer.apple.com/forums/thread/825312), [824726](https://developer.apple.com/forums/thread/824726), [781828](https://developer.apple.com/forums/thread/781828).
   - **Diagnose:** checklist B.

3. **Extension bundle IDs no longer match the app.** Low to medium likelihood.
   - Each extension's bundle ID must start with the main app's bundle ID followed by a dot.
   - Re-signers that rename the main app (for example to `com.<you>.myprayer`) without renaming the `.appex` files either fail to install or silently leave the extensions out.
   - If the IDs in `project.yml` were changed, also check that `APP_GROUP_ID` matches the group in each profile.
   - **Diagnose:** checklist B, by comparing `CFBundleIdentifier` with each profile's `application-identifier`.

4. **The extension crashes or is too slow.** Low likelihood for this code.
   - Apple says the system uses the default appearance "if it takes too long to return a configuration". The extension runs in a sandbox and must return "as quickly as possible". ([ShieldConfigurationDataSource](https://developer.apple.com/documentation/managedsettingsui/shieldconfigurationdatasource))
   - Developers report falling back to the default after Core Data fetches in the extension ([forum 762431](https://developer.apple.com/forums/thread/762431)).
   - **What `make()` does here:** one small App Group `UserDefaults` decode, `String(localized:)`, and `UIImage(named: "ShieldIcon")`. Both resources ship in the extension:
     - `Resources/` (the `.xcstrings` file and `Shield.xcassets`) is a source of the ShieldConfig target.
     - A missing image would only give `icon: nil`, which falls back to the default *icon*, not the default shield.
   - **Fonts are not a factor.** `ShieldConfiguration.Label` takes only text and colour, so no custom fonts are loaded.
   - **Memory:** Apple documents no memory limit for this extension type, and this one is tiny.
   - **Diagnose:** checklist C (crash logs, breadcrumb).

5. **iOS reuses a stale shield.** Matters only *after* the fix.
   - The system can reuse a shield that is already shown without asking the extension again. Examples: the shielded app was in the foreground, or a token moved between stores. Sources: forums [716340](https://developer.apple.com/forums/thread/716340), [717269](https://developer.apple.com/forums/thread/717269), [766643](https://developer.apple.com/forums/thread/766643).
   - So test with a fresh install and a newly applied lock, with the target app closed.

6. **Not causes here:**
   - **The named store** `ManagedSettingsStore(named: .salah)`. Named stores only separate settings ([docs](https://developer.apple.com/documentation/managedsettings/managedsettingsstore/name)). The shield extension belongs to the app, not to a store.
   - **Category shields.** These need the `configuration(shielding:in:)` overrides ([forum 794372](https://developer.apple.com/forums/thread/794372)), and all four overrides are already implemented.
   - **`NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).ShieldConfigurationExtension`.** This is the standard template form.
   - **iOS version quirks.** None known for iOS 17+ that produce this symptom.

## Diagnosis checklist (no Mac needed)

### A. CI (GitHub macOS runner): add to `ipa.yml` after the build

```bash
APP=build/Build/Products/Release-iphoneos/MyPrayer.app
check() { v=$(plutil -extract NSExtension.NSExtensionPointIdentifier raw "$APP/PlugIns/$1.appex/Info.plist"); echo "$1: $v"; [ "$v" = "$2" ] || { echo "::error::$1 has wrong extension point"; exit 1; }; }
check ShieldConfig    com.apple.ManagedSettingsUI.shield-configuration-service
check ShieldAction    com.apple.ManagedSettings.shield-action-service
check ActivityMonitor com.apple.deviceactivity.monitor-extension
for n in ActivityMonitor ShieldConfig ShieldAction PrayerWidget; do
  codesign -d --entitlements - "$APP/PlugIns/$n.appex"   # each must show family-controls and the App Group
done
```

Today the workflow prints the entitlements of the main app only, not the `.appex` files.

### B. Inspect any IPA on Linux (the unsigned CI IPA, or better, the one the owner re-signed)

- **Unpack:** `unzip -q X.ipa -d x`. The extensions are in `x/Payload/MyPrayer.app/PlugIns/*.appex`.
- **Info.plist** (binary plists are fine): `python3 -c 'import plistlib,sys;p=plistlib.load(open(sys.argv[1],"rb"));print(p["CFBundleIdentifier"],p["NSExtension"])' …/ShieldConfig.appex/Info.plist`
- **Signed entitlements:** `rcodesign print-signature-info …/ShieldConfig.appex` from [apple-codesign](https://github.com/indygreg/apple-platform-rs), or `ldid -e …/ShieldConfig.appex/ShieldConfig`.
  - Expect `com.apple.developer.family-controls = true`.
  - Expect `com.apple.security.application-groups` to contain the same group as the main app.
  - Expect `application-identifier = <TEAMID>.<extension bundle id>`.
- **Profile:** `openssl smime -inform der -verify -noverify -in …/ShieldConfig.appex/embedded.mobileprovision`.
  - Every `.appex` must contain its *own* profile.
  - That profile's `Entitlements` must include family-controls and the group.
  - Its `application-identifier` must match the extension's bundle ID, not the main app's.

### C. On the iPhone

1. **Breadcrumb (most useful).**
   - In `ShieldConfigurationExtension.make()`, write a timestamp to App Group defaults (for example, reuse `SharedStore.recordError`). The app already lists these in Settings.
   - No entry after opening a locked app means the extension never launched. That points to the extension point, signing or the bundle ID (causes 1 to 3).
   - An entry *with* the default shield means it launched but crashed or timed out (cause 4).
2. **Crash logs.** Go to Settings › Privacy & Security › Analytics & Improvements › Analytics Data and look for entries starting with `ShieldConfig`, or `JetsamEvent` around the time you opened the app ([Apple: acquiring crash reports](https://developer.apple.com/documentation/xcode/acquiring-crash-reports-and-diagnostic-logs)).
3. **Live logs from Linux over USB.**
   - Run `idevicesyslog` from [libimobiledevice](https://libimobiledevice.org/) while you open a locked app.
   - Filter on `ShieldConfig|ManagedSettings|shield-configuration|extension`.
   - You will see either the extension process launching or a lookup failure.
4. **After any fix:** delete the app, reinstall, select the apps again, start a "test lock", then open a locked app that was *not* already running.
