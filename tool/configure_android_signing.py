import os
import re
import base64
from pathlib import Path

required = [
    "ANDROID_KEYSTORE_BASE64",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS",
    "ANDROID_KEY_PASSWORD",
]
values = {name: os.environ.get(name, "") for name in required}
present = [bool(value) for value in values.values()]
if not any(present):
    raise SystemExit("Production signing secrets are missing; refusing to label this as a production build.")
if not all(present):
    raise SystemExit("Incomplete Android signing secrets. All four secrets are required.")

keystore = Path("android/app/upload-keystore.jks")
encoded = "".join(values["ANDROID_KEYSTORE_BASE64"].split())
try:
    decoded = base64.b64decode(encoded, validate=True)
    if not decoded:
        raise ValueError("empty keystore")
    keystore.write_bytes(decoded)
except Exception as exc:
    raise SystemExit("ANDROID_KEYSTORE_BASE64 is invalid.") from exc

kts = Path("android/app/build.gradle.kts")
groovy = Path("android/app/build.gradle")
target = kts if kts.exists() else groovy
if not target.exists():
    raise SystemExit("Android app Gradle file was not generated.")

source = target.read_text()
if target == kts:
    signing = '''
    signingConfigs {
        create("production") {
            storeFile = file("upload-keystore.jks")
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
'''
    if 'create("production")' not in source:
        source = source.replace("android {", "android {\n" + signing, 1)
    if 'create("production")' not in source:
        raise SystemExit("Could not add production signing config.")
    source = re.sub(
        r'signingConfig\\s*=\\s*signingConfigs\\.getByName\\("debug"\\)',
        'signingConfig = signingConfigs.getByName("production")',
        source,
    )
    # Explicitly set the release build type, replacing the generated debug signing assignment.
    release_start = source.find("release {", source.find("buildTypes"))
    if release_start < 0:
        raise SystemExit("Could not find Android release build type.")
    brace = source.find("{", release_start)
    depth = 0
    end = -1
    for i in range(brace, len(source)):
        if source[i] == "{":
            depth += 1
        elif source[i] == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
    if end < 0:
        raise SystemExit("Could not parse Android release build type.")
    block = source[release_start:end + 1]
    if 'signingConfigs.getByName("production")' not in block:
        block = block.replace("release {", 'release {\\n            signingConfig = signingConfigs.getByName("production")', 1)
    block = re.sub(r'signingConfig\\s*=\\s*signingConfigs\\.getByName\\("debug"\\)', 'signingConfig = signingConfigs.getByName("production")', block)
    source = source[:release_start] + block + source[end + 1:]
    if 'signingConfig = signingConfigs.getByName("production")' not in block:
        raise SystemExit("Production signing was not applied to release.")
else:
    signing = '''
    signingConfigs {
        production {
            storeFile file("upload-keystore.jks")
            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias System.getenv("ANDROID_KEY_ALIAS")
            keyPassword System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
'''
    if "signingConfigs {" not in source:
        source = source.replace("android {", "android {\\n" + signing, 1)
    source = re.sub(r'signingConfig\\s+signingConfigs\\.debug', 'signingConfig signingConfigs.production', source)
    release_start = source.find("release {", source.find("buildTypes"))
    if release_start < 0:
        raise SystemExit("Could not find Android release build type.")
    brace = source.find("{", release_start)
    depth = 0
    end = -1
    for i in range(brace, len(source)):
        if source[i] == "{":
            depth += 1
        elif source[i] == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
    if end < 0:
        raise SystemExit("Could not parse Android release build type.")
    block = source[release_start:end + 1]
    if "signingConfig signingConfigs.production" not in block:
        block = block.replace("release {", "release {\\n            signingConfig signingConfigs.production", 1)
    source = source[:release_start] + block + source[end + 1:]
    if "signingConfig signingConfigs.production" not in block:
        raise SystemExit("Production signing was not applied to release.")

target.write_text(source)
print("Production signing config applied to the Android release build type.")
