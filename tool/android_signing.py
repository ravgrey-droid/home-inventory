"""Після `flutter create`: підпис release постійним ключем і назва застосунку.

Ключ береться з секретів ANDROID_KEYSTORE_BASE64 / ANDROID_KEYSTORE_PASSWORD
(в репозиторії його немає). Без секретів збірка падає, щоб не вийшов APK
з іншим підписом, який не ставиться поверх попередньої версії.
"""
import base64
import os
import pathlib
import re
import sys

b64 = os.environ.get('ANDROID_KEYSTORE_BASE64', '').strip()
pw = os.environ.get('ANDROID_KEYSTORE_PASSWORD', '')
if not b64 or not pw:
    sys.exit('Немає секретів ANDROID_KEYSTORE_BASE64 / ANDROID_KEYSTORE_PASSWORD — '
             'APK без постійного ключа не ставиться поверх попередньої версії.')

ks = pathlib.Path(os.environ.get('RUNNER_TEMP', '/tmp')) / 'upload.jks'
ks.write_bytes(base64.b64decode(b64))

gradle = pathlib.Path('android/app/build.gradle.kts')
if not gradle.exists():
    sys.exit('Не знайдено android/app/build.gradle.kts — змінився шаблон flutter create.')
s = gradle.read_text(encoding='utf-8')
block = f'''    signingConfigs {{
        create("release") {{
            storeFile = file("{ks.as_posix()}")
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = "homeinventory"
            keyPassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
        }}
    }}

    buildTypes {{'''
if '    buildTypes {' not in s:
    sys.exit('У build.gradle.kts немає блоку buildTypes.')
s = s.replace('    buildTypes {', block, 1)
s, n = re.subn(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
               'signingConfig = signingConfigs.getByName("release")', s)
if n == 0:
    sys.exit('Не вдалося замінити підпис debug на release у build.gradle.kts.')
gradle.write_text(s, encoding='utf-8')

manifest = pathlib.Path('android/app/src/main/AndroidManifest.xml')
m = manifest.read_text(encoding='utf-8')
manifest.write_text(re.sub(r'android:label="[^"]*"', 'android:label="HomeInventory"', m, count=1), encoding='utf-8')
print('Підпис release: постійний ключ; назва: HomeInventory')
