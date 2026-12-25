"""Prepares the Android project that `flutter create` made for Vires:
   - app name and icon
   - the 5 switchable launcher icons (activity aliases)
   - the Kotlin code in android_overlay/kotlin (icon switch, files, timer alarms)
   - the permissions and receiver that the timer alarms need
   - assets entry in pubspec.yaml
Usage: python3 android_setup.py <flutter project folder>"""
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
proj = pathlib.Path(sys.argv[1])
ICONS = ["Shield", "David", "Michael", "Crusader", "Lion"]

# the app's package name
gradle = ""
for g in ("android/app/build.gradle.kts", "android/app/build.gradle"):
    p = proj / g
    if p.exists():
        gradle = p.read_text()
        break
m = re.search(r'namespace\s*=?\s*["\']([\w.]+)["\']', gradle)
ns = m.group(1) if m else "com.constantinopole.vires"
print("package:", ns)

# ---- manifest ----
mp = proj / "android/app/src/main/AndroidManifest.xml"
t = mp.read_text()
t = re.sub(r'android:label="[^"]*"', 'android:label="Vires"', t, count=1)
assert 'android:icon="@mipmap/ic_launcher"' in t, "app icon line not found"
t = t.replace('android:icon="@mipmap/ic_launcher"', 'android:icon="@mipmap/ic_shield"')
launcher = re.compile(
    r'<intent-filter>\s*<action android:name="android.intent.action.MAIN"\s*/>\s*'
    r'<category android:name="android.intent.category.LAUNCHER"\s*/>\s*</intent-filter>')
t, n = launcher.subn("", t, count=1)
assert n == 1, "launcher intent-filter not found"
aliases = ""
for name in ICONS:
    on = "true" if name == "Shield" else "false"
    aliases += f"""
        <activity-alias
            android:name="{ns}.Icon{name}"
            android:enabled="{on}"
            android:exported="true"
            android:icon="@mipmap/ic_{name.lower()}"
            android:label="Vires"
            android:targetActivity="{ns}.MainActivity">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>"""
assert "</activity>" in t
alarm = f"""
        <receiver
            android:name="{ns}.TimerAlarm"
            android:exported="false"/>"""
t = t.replace("</activity>", "</activity>" + aliases + alarm, 1)

# lets a timer ring on time when the phone is locked
permissions = """
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
"""
t, n = re.subn(r"(<manifest[^>]*>)", lambda m: m.group(1) + permissions, t, count=1)
assert n == 1, "manifest tag not found"
mp.write_text(t)

# ---- Kotlin: app icon, files and timer alarms ----
srcdir = proj / "android/app/src/main"
for f in list(srcdir.rglob("MainActivity.*")):
    f.unlink()
kotlin = srcdir / "kotlin" / pathlib.Path(*ns.split("."))
kotlin.mkdir(parents=True, exist_ok=True)
for f in sorted((HERE.parent / "android_overlay/kotlin").glob("*.kt")):
    (kotlin / f.name).write_text(f.read_text().replace("__NS__", ns))
    print("added", f.name)

# ---- pubspec: register the pictures and sounds ----
pp = proj / "pubspec.yaml"
y = pp.read_text()
y, n = re.subn(r'^(\s*)uses-material-design:\s*true\s*$',
               r'\1uses-material-design: true\n\1assets:\n\1  - assets/icon/\n\1  - assets/sounds/',
               y, count=1, flags=re.M)
assert n == 1, "uses-material-design line not found in pubspec.yaml"
pp.write_text(y)
print("android setup done")
