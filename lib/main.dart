
name: Build QAREEB Android APK

on:
  workflow_dispatch:
  push:
    branches: [ main ]

jobs:
  build:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Set up Java
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'

      - name: Set up Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.22.0'
          cache: true

      - name: Generate project
        run: flutter create --platforms=android,ios --org com.qareeb.app --project-name qareeb build_project

      - name: Copy source
        run: |
          cp pubspec.yaml build_project/pubspec.yaml
          cp -r lib/. build_project/lib/

      - name: Configure Android permissions
        run: |
          python3 - <<'PY'
          from pathlib import Path

          p = Path("build_project/android/app/src/main/AndroidManifest.xml")
          s = p.read_text()

          permissions = '''
              <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
              <uses-permission android:name="android.permission.CHANGE_WIFI_STATE"/>
              <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
              <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
              <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>
              <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
              <uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE"/>
              <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
              <uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES" android:usesPermissionFlags="neverForLocation"/>
          '''

          s = s.replace("<application", permissions + "\n    <application", 1)
          p.write_text(s)
          PY

      - name: Get dependencies
        working-directory: build_project
        run: flutter pub get

      - name: Fix nearby plugin Gradle
        run: |
          python3 - <<'PY'
          from pathlib import Path

          p = Path.home() / ".pub-cache/hosted/pub.dev/flutter_nearby_connections_plus-1.2.2/android/build.gradle"

          content = """group 'com.nankai.flutter_nearby_connections'
          version '1.0-SNAPSHOT'

          apply plugin: 'com.android.library'
          apply plugin: 'kotlin-android'

          android {
              compileSdkVersion 34

              sourceSets {
                  main.java.srcDirs += 'src/main/kotlin'
              }

              defaultConfig {
                  minSdkVersion 16
                  targetSdkVersion 34
              }

              lintOptions {
                  disable 'InvalidPackage'
              }
          }

          repositories {
              google()
              mavenCentral()
          }

          dependencies {
              api 'com.google.android.gms:play-services-nearby:18.5.0'
              implementation 'com.google.code.gson:gson:2.10.1'
              implementation 'com.google.android.gms:play-services-location:17.1.0'
              implementation 'androidx.core:core-ktx:1.9.0'
              implementation 'org.jetbrains.kotlin:kotlin-stdlib-jdk7:1.7.10'
          }
          """

          if not p.exists():
              raise SystemExit("Nearby plugin Gradle file was not found")

          p.write_text(content)
          print("Nearby plugin Gradle configuration replaced")
          PY

      - name: Build APK
        working-directory: build_project
        run: flutter build apk --release

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: qareeb-android-apk
          path: build_project/build/app/outputs/flutter-apk/app-release.apk
