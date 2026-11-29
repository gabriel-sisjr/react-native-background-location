---
sidebar_position: 2
title: Installation
description: Install @gabriel-sisjr/react-native-background-location and configure Android and iOS for background location tracking.
keywords:
  - react-native
  - installation
  - setup
  - android
  - ios
  - background-location
  - turbomodule
  - permissions
  - expo
---

# Installation

## Install the Package

```bash
# Using npm
npm install @gabriel-sisjr/react-native-background-location

# Using yarn
yarn add @gabriel-sisjr/react-native-background-location
```

The library uses React Native autolinking, so no manual linking is required.

## Peer Dependencies

Ensure your project satisfies these peer dependencies:

| Package | Required Version |
|---|---|
| `react` | >= 18.2.0 |
| `react-native` | >= 0.77.0 (since 1.2.0; earlier releases declared >= 0.73.0) |
| `expo` (optional) | `*` -- only needed for the [Expo config plugin](../guides/expo-config-plugin.md), which requires Expo SDK 54 or later |

The New Architecture (TurboModules) must be enabled in your project. This is the default for React Native >= 0.76 and for Expo SDK 54 and later.

## Compatibility

The Android build uses the app's Android Gradle plugin (AGP) and Kotlin Gradle plugin: the library adds neither to the build. It needs Kotlin 2.0 or newer (Room 2.8), which is why React Native 0.77 is the minimum.

| React Native | Kotlin | AGP | Expo SDK | KSP the library selects | Verified |
|---|---|---|---|---|---|
| 0.77–0.79 | 2.0.21 | 8.7.2–8.8.2 | — | `2.0.21-1.0.28` | CI: `android compat (rn077)` builds the library and runs its unit tests with the React Native 0.77.3 toolchain |
| 0.80–0.86 | 2.1.20 | 8.9.2–8.12.0 | 54 (0.81), 55 (0.83), 56 (0.85), 57 (0.86) | `2.1.20-2.0.1` (Expo SDK 54 and 57 set the same value as `kspVersion`, which the library uses) | CI: the example app (React Native 0.81) and `example-expo` (Expo SDK 54) Android builds, and the Kotlin unit tests. The React Native 0.84 and 0.86 toolchains and an Expo SDK 57 style root were built by hand before the release |
| 0.87–0.88 | 2.2.0 declared, 2.2.10 loaded (AGP 9.2.1 depends on it) | 9.2.1 | 58 (0.88) | `2.3.14` with built-in Kotlin off or on; Expo SDK 58 with the template's `android.builtInKotlin=false`: Expo's `2.2.10-2.0.2` | CI: `android compat (rn088-builtin-off)`, `(rn088-builtin-on)` (with unit tests) and `(expo058-builtin-on)`. The Expo SDK 58 default (built-in Kotlin off, KSP `2.2.10-2.0.2`) was built by hand before the release |
| 0.76 and older | 1.9 or older | — | — | none: the build stops | Not supported |

The `android compat` jobs build the library's Android module inside a minimal consumer root with each toolchain (`ci/android-compat`); they do not build a full app. Expo SDK 55 and 56 are not covered by an Android build.

### How the KSP version is selected

KSP runs Room's annotation processor, and each KSP release only works with certain Kotlin Gradle plugin and AGP versions. The library picks the first match:

1. **A KSP plugin the root build already loads**, for example through the root `buildscript` classpath. It is used as is and the library adds none; the next steps do not apply.
2. **The Gradle property `BackgroundLocation_kspVersion`**, for example in `android/gradle.properties`. It applies only to this library. With AGP 9 built-in Kotlin on, a value older than KSP 2.3.0 stops the build.
3. **`rootProject.ext.kspVersion`**. Expo sets it (SDK 54 and 57: `2.1.20-2.0.1`, SDK 58: `2.2.10-2.0.2`), and other libraries read it too. With AGP 9 built-in Kotlin on, a value older than KSP 2.3.0 is skipped and the table decides.
4. **The built-in table**, keyed by the Kotlin Gradle plugin version that the root build loaded:

| Loaded Kotlin Gradle plugin | AGP | KSP | Status |
|---|---|---|---|
| 2.0.0, 2.0.10, 2.0.20 | any | `2.0.0-1.0.24`, `2.0.10-1.0.24`, `2.0.20-1.0.25` | From Maven Central metadata |
| 2.0.21 | any | `2.0.21-1.0.28` | Tested |
| 2.1.0, 2.1.10 | any | `2.1.0-1.0.29`, `2.1.10-1.0.31` | From Maven Central metadata |
| 2.1.20 | any | `2.1.20-2.0.1` | Tested |
| 2.1.21 | any | `2.1.21-2.0.2` | From Maven Central metadata |
| 2.2.0 or newer | 8.12.0 or newer | `2.3.14` | Tested with Kotlin 2.2.10 on AGP 9.2.1, built-in Kotlin off and on |
| 2.2.0, 2.2.10, 2.2.20, 2.2.21 | older than 8.12.0 | `2.2.0-2.0.2`, `2.2.10-2.0.2`, `2.2.20-2.0.4`, `2.2.21-2.0.5` | From Maven Central metadata |
| 2.3.0 or newer | older than 8.12.0 | — | The build stops: KSP 2.3.14 needs AGP 8.12.0 |
| older than 2.0, or a version not listed | — | — | The build stops with a message that names `kspVersion` |

KSP releases named `<kotlin>-<ksp>` are built for exactly one Kotlin version; the `2.3.x` line is not tied to a Kotlin version, needs Kotlin 2.2 or newer (2.3.12 and later, 2.3.14 included, also need AGP 8.12 or newer), and is the only line that supports AGP 9 built-in Kotlin.

Gradle prints the result once per build, while it configures the library:

```text
[BackgroundLocation] SELECT agp=9.2.1 kgp=2.2.10 (loaded KGP) builtInKotlin=true ksp=2.3.14 via lookup table
```

### Overriding the KSP version

Set an override only when the build stops with a `[BackgroundLocation]` KSP message, or when you need a different KSP release. Use the KSP release built for your Kotlin Gradle plugin (KSP 2.3.x for Kotlin 2.2 or newer with AGP 8.12 or newer):

```properties title="android/gradle.properties"
# Read only by this library
BackgroundLocation_kspVersion=2.3.14
```

`rootProject.ext.kspVersion` works too, but every library that reads it (Expo modules included) then uses that value:

```groovy title="android/build.gradle"
buildscript {
  ext {
    kspVersion = "2.3.14"
  }
}
```

In Expo apps, `expo prebuild --clean` regenerates both files, so set the value from a config plugin (for example a small plugin that uses `withGradleProperties` from `expo/config-plugins`) rather than by hand. No override helps below Kotlin 2.0: upgrade React Native to 0.77 or newer. See [Troubleshooting](../troubleshooting.md#android-build-fails-with-a-backgroundlocation-ksp-error) for the error messages.

### Room schema files

The library exports its Room schema JSON into its own build directory (`build/roomSchemas` of the library module) in app builds, so the package's shipped `android/schemas` is never modified. Only the library's own development builds, with `BackgroundLocation_exportRoomSchemas=true`, export into the committed `android/schemas`.

## Android Setup (bare React Native)

### Add Permissions to AndroidManifest.xml

Edit `android/app/src/main/AndroidManifest.xml` and add the required permissions inside the `<manifest>` tag:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

  <!-- Location permissions -->
  <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
  <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

  <!-- Background location (Android 10+) -->
  <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />

  <!-- Foreground service permissions -->
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION" />

  <application>
    <!-- Your existing app configuration -->
  </application>
</manifest>
```

> **Important:** These are manifest declarations only. Runtime permission requests are still required on Android 6.0+ and must follow the correct sequencing. See the [Permissions guide](./permissions.md) for the full runtime flow.

### Optional: Notification Icon and Color

You can configure default notification appearance for the foreground service using AndroidManifest metadata:

```xml
<!-- Inside <application> -->
<meta-data android:name="com.backgroundlocation.default_notification_icon"
           android:resource="@drawable/ic_notification" />
<meta-data android:name="com.backgroundlocation.default_notification_color"
           android:resource="@color/notification_accent" />
```

Alternatively, place a drawable named `bg_location_notification_icon` in `res/drawable/` for automatic detection.

### Rebuild

```bash
cd android && ./gradlew clean && cd ..
yarn start --reset-cache
yarn android
```

## iOS Setup (bare React Native)

iOS requires additional configuration beyond installing the package. See the dedicated [iOS Setup](./ios-setup.md) page for complete instructions, including:

- Info.plist usage description entries
- Background Modes capability
- CocoaPods installation
- Privacy manifest details
- Troubleshooting build errors

Quick summary for minimal setup:

```bash
# 1. Add Info.plist entries (see iOS Setup page)
# 2. Enable Background Modes > Location updates in Xcode
# 3. Install pods
cd ios && pod install && cd ..
```

## Expo

This library contains native Kotlin (Android) and Swift (iOS) code, so it **does not run in Expo Go**. Use Expo SDK 54 or later with a [development build](https://docs.expo.dev/develop/development-builds/introduction/) or EAS Build.

With the config plugin you do **not** follow the Android and iOS setup sections above -- they are for bare React Native projects. Instead:

1. Install the library: `npx expo install @gabriel-sisjr/react-native-background-location`
2. Add `"@gabriel-sisjr/react-native-background-location"` to the `plugins` array of your `app.json` (or `app.config.ts`)
3. Run `npx expo prebuild --clean` to generate the native projects. The plugin adds the Android permissions, the iOS usage strings and `UIBackgroundModes`, and raises the iOS deployment target to 16.0
4. Build with `npx expo run:android` or `npx expo run:ios` (or EAS Build)

See the [Expo config plugin guide](../guides/expo-config-plugin.md) for the options, the supported SDK versions and troubleshooting.

## Motion Activity (Optional)

Motion activity detection (the `motionActivity` tracking option) is opt-in and off by default. If you do not use it, skip this section: nothing below is needed. The library's own Android manifest declares no activity-recognition permission, and on iOS no CoreMotion code is compiled into your app unless you turn it on.

To use it, add the setup for your platform, then request the runtime permission with `requestMotionPermission()` before `startTracking()` (see [Permissions](./permissions.md#motion-activity-permission-optional)).

**Android (bare React Native).** Declare both activity-recognition permissions in your app's `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.ACTIVITY_RECOGNITION" />
<uses-permission
    android:name="com.google.android.gms.permission.ACTIVITY_RECOGNITION"
    android:maxSdkVersion="28" />
```

**iOS (bare React Native).** Set `$BackgroundLocationMotionActivity = true` in `ios/Podfile` before the first `target`, run `pod install`, and add `NSMotionUsageDescription` to `Info.plist`. See [iOS Setup](./ios-setup.md#optional-motion-activity-coremotion).

**Expo.** Add the `motionActivity` prop to the plugin entry (`{}` keeps the default usage string) and run `npx expo prebuild --clean`. See [`motionActivity`](../guides/expo-config-plugin.md#motionactivity) in the Expo config plugin guide.

The [Motion Activity guide](../guides/motion-activity.md#setup) covers the complete setup and how detection behaves.

## Verifying the Installation

After installation and setup, verify the library is linked correctly:

```typescript
import { isTracking } from '@gabriel-sisjr/react-native-background-location';

// This should resolve without errors
const status = await isTracking();
console.log('Library loaded, tracking active:', status.active);
```

If the app crashes at launch (a red screen in development) with `TurboModuleRegistry.getEnforcing(...): 'BackgroundLocation' could not be found`, the native module is not linked -- on Expo, see [the startup crash](../guides/expo-config-plugin.md#the-app-crashes-at-startup-with-backgroundlocation-could-not-be-found). Common causes:

- New Architecture is not enabled (on Expo, remove `newArchEnabled: false` from your config and run `npx expo prebuild --clean`; the config plugin stops the prebuild, and any other Expo command that loads your config, while the New Architecture is disabled)
- Native project was not rebuilt after installation
- CocoaPods not installed (iOS)

## Next Steps

- [Quick Start](./quick-start.md) -- Build a working tracking screen in 5 minutes
- [iOS Setup](./ios-setup.md) -- Complete iOS-specific configuration
- [Permissions](./permissions.md) -- Understand the permission flow on both platforms
