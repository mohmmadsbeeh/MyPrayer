#!/bin/bash
# يتحقق من NSExtensionPointIdentifier لكل إضافة.
# قيمة خاطئة لا يكتشفها البناء، لكن iOS يتجاهل الإضافة على الجهاز
# (مثلاً تظهر شاشة القفل الافتراضية بدل شاشة صلاتي).
#
# الاستخدام: scripts/check-extensions.sh <مجلد>
#   المجلد يحوي <Name>/Info.plist (بعد xcodegen generate، أي Extensions)
#   أو <Name>.appex/Info.plist (مجلد PlugIns داخل التطبيق المبني).
set -uo pipefail
root="$1"
fail=0

check() {
  local name="$1" expected="$2" plist=""
  for p in "$root/$name/Info.plist" "$root/$name.appex/Info.plist"; do
    if [ -f "$p" ]; then plist="$p"; break; fi
  done
  if [ -z "$plist" ]; then
    echo "::error::$name: no Info.plist under $root"
    fail=1
    return
  fi
  local actual
  actual=$(plutil -extract NSExtension.NSExtensionPointIdentifier raw -o - "$plist" 2>/dev/null)
  if [ "$actual" = "$expected" ]; then
    echo "ok  $name: $actual"
  else
    echo "::error::$name extension point is '$actual', expected '$expected'"
    fail=1
  fi
}

check ActivityMonitor com.apple.deviceactivity.monitor-extension
check ShieldConfig    com.apple.ManagedSettingsUI.shield-configuration-service
check ShieldAction    com.apple.ManagedSettings.shield-action-service
check PrayerWidget    com.apple.widgetkit-extension
exit $fail
