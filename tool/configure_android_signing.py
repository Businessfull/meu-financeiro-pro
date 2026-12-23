import os
from pathlib import Path
import base64

required = [
    "ANDROID_KEYSTORE_BASE64",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS",
    "ANDROID_KEY_PASSWORD",
]
values = {name: os.environ.get(name, "") for name in required}
present = [bool(value) for value in values.values()]
if not any(present):
    print("Production signing secrets are not configured; this build remains test-only.")
    raise SystemExit(0)
if not all(present):
    raise SystemExit("Incomplete Android signing secrets. Configure all four secrets.")

keystore = Path("android/app/upload-keystore.jks")
encoded_keystore = "".join(values["ANDROID_KEYSTORE_BASE64"].split())
try:
    keystore.write_bytes(base64.b64decode(encoded_keystore, validate=True))
except Exception as exc:
    raise SystemExit("ANDROID_KEYSTORE_BASE64 is not valid Base64. Re-copy the complete keystore contents.") from exc

gradle_kts = Path("android/app/build.gradle.kts")
gradle_groovy = Path("android/app/build.gradle")
target = gradle_kts if gradle_kts.exists() else gradle_groovy
if not target.exists():
    raise SystemExit("Android app Gradle file was not generated.")

source = target.read_text()
if target.suffix == ".kts":
    signing = """
    signingConfigs {
        create("production") {
            storeFile = file("upload-keystore.jks")
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
"""
    if 'create("production")' not in source:
        source = source.replace("android {", "android {\n" + signing, 1)
    release = 'release {\n            signingConfig = signingConfigs.getByName("production")\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
    source = source.replace("release {", release, 1)
else:
    signing = """
    signingConfigs {
        production {
            storeFile file("upload-keystore.jks")
            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias System.getenv("ANDROID_KEY_ALIAS")
            keyPassword System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
"""
    source = source.replace("android {", "android {\n" + signing, 1)
    release = "release { signingConfig signingConfigs.production; proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'"
    source = source.replace("release {", release, 1)

target.write_text(source)
print("Permanent production signing configured from GitHub Actions secrets.")
