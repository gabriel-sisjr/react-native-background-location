# Changelog

## [1.2.0] - 2026-11-29

> **Expo support, opt-in motion activity and an Android toolchain fix.** `1.1.0` was only published as the `1.1.0-rc` pre-release (`beta` dist-tag) and never as a final release, so `1.2.0` is the first stable release with its content: the Expo config plugin and the `1.0.1` Android fix for AGP 9 (see the `1.1.0` and `1.0.1` entries below). It also changes how the Android build picks its toolchain: the library no longer pins the Android Gradle plugin (AGP) or the Kotlin Gradle plugin, selects a KSP version that matches the app's Kotlin and AGP, and moves to Room 2.8.5, so it builds with the React Native 0.77 to 0.88 toolchains (Kotlin 2.0.21 to 2.2.10, AGP 8.7 to 9.2), including AGP 9 with built-in Kotlin and the Expo SDK 58 toolchain. **The `react-native` peer range rises to `>=0.77.0`** (see Changed).
>
> **Opt-in motion activity.** A tracking session can now report the device's motion activity (stationary, walking, running, cycling, in a vehicle) and, when the app asks for it, reduce location updates while the device is stationary. **Everything is off by default:** without the new `motionActivity` tracking option the library behaves as in `1.0.x`. It creates no activity recognition client (on Android, except to remove a registration left by an earlier session), makes no CoreMotion call, never checks or requests the motion permission, and emits no `onMotionActivity` event or `MOTION_*` warning. On iOS the CoreMotion code is compiled only when the app opts in through its Podfile (or the Expo plugin prop), so apps that do not use the feature need no `NSMotionUsageDescription`. The release also types the four warnings iOS already emitted, always sends the warning `timestamp`, and fixes tracking options that crash recovery lost on both platforms.

### Added

- **Motion activity detection** — `TrackingOptions.motionActivity` (`true` or a `MotionActivityOptions` object) starts motion activity detection together with tracking. Android uses the Activity Recognition API of Google Play services (a sample every `sampleInterval`, default 30 s, clamped to 10 s–5 min, plus activity transitions); iOS uses `CMMotionActivityManager`, which reports changes as they happen. Each session emits `onMotionActivity` events `{ tripId, activity, confidence, timestamp }`, with the activity normalized to `MotionActivityType` (`STATIONARY`, `WALKING`, `RUNNING`, `CYCLING`, `AUTOMOTIVE`, `UNKNOWN`) and the confidence to `MotionConfidence` (`LOW`, `MEDIUM`, `HIGH`). Consecutive events of a session never repeat the same activity and confidence. On iOS the automotive flag wins over stationary, so a car waiting at a red light is reported as `AUTOMOTIVE`.
- **Reduction of location updates while stationary** — `motionActivity.reduceWhenStationary` (`true` or a `MotionReductionOptions` object) degrades location updates once the device has been stationary with high confidence for `stationaryDelay` (default 5 min) and no vehicle has been detected for `automotiveCooldown` (default 10 min, also counted from the start of every session). It never stops tracking:
  - **(Android)** the location request switches to `PRIORITY_LOW_POWER` (60 s interval, 30 s fastest interval) and the foreground service keeps running. The notification shows `notificationText` (default `'Location updates reduced while stationary'`) while updates are reduced;
  - **(iOS)** `CLLocationManager` switches to `kCLLocationAccuracyThreeKilometers` with a 500 m distance filter; updates keep running, so the app is not suspended and CoreMotion keeps delivering;
  - buffered locations are written to storage before the switch, and the coarse keep-alive fixes received while reduced are never stored or emitted. `LOCATION_UNAVAILABLE` is not reported for the keep-alive request; during the periodic full-accuracy probe it is reported normally;
  - full accuracy returns on the first movement or vehicle evidence, on a displacement beyond the error circles of the fixes (a full-accuracy fix counts with its accuracy plus the trip's distance filter), when detection stops, and when the Android foreground service restarts (for example after the Android 15+ timeout). Every session, including a recovered one, starts at full accuracy. Every `maxReducedDuration` (default 30 min) one full-accuracy fix is forced and recorded, and the reduction continues if the device has not moved;
  - it does not apply to `foregroundOnly` trips or to `PASSIVE`/`NO_POWER` accuracy. Out-of-range option values are clamped; malformed values turn the affected part off with a `__DEV__`-only warning.
- **Motion API** — `addMotionActivityListener(listener)`, `checkMotionPermission()`, `requestMotionPermission()` (Android 10+: the `ACTIVITY_RECOGNITION` runtime dialog; iOS: the Motion & Fitness prompt, resolving `UNDETERMINED` when the user has not answered, for example when called while the app is not active; `startTracking` itself never prompts), `getMotionActivityState()` (`{ tripId, detection, reduction, lastActivity }`) and the `useMotionActivity({ tripId?, onMotionActivity? })` hook. The hook reads the session state on mount, when the app returns to the foreground, on every `MOTION_*` warning and on the first event of a new session; a stop emits nothing, so call its `refresh()` after `stopTracking()`. With a native build that predates motion activity (for example after an over-the-air JavaScript update), it skips these reads and logs one message per JavaScript session. New enums `MotionActivityType`, `MotionConfidence`, `MotionPermissionStatus`, `MotionDetectionStatus` and `MotionReductionStatus`, and types `MotionActivityOptions`, `MotionReductionOptions`, `MotionActivityEvent`, `MotionActivityState`, `MotionActivityListener`, `MotionActivitySubscription`, `UseMotionActivityOptions` and `UseMotionActivityResult`. Without the native module every function warns and resolves a safe fallback, like the existing functions.
- **Motion warnings** on `onLocationWarning`: `MOTION_LOCATION_REDUCED` and `MOTION_LOCATION_RESTORED` (one per visible transition; the message states why updates were restored), and `MOTION_ACTIVITY_UNAVAILABLE` and `MOTION_PERMISSION_NOT_GRANTED` (at most one per session). When detection cannot run (no Google Play services, a missing or revoked permission, CoreMotion not compiled in, no `NSMotionUsageDescription`, no motion hardware), `startTracking` still resolves and tracking continues at full accuracy. On Android, a reduction timer that cannot be scheduled ends detection for the session in the same way, with `Motion activity could not start (AlarmManager). Location tracking continues at full accuracy.`
- **(iOS) Compile-time opt-in for CoreMotion** — `BackgroundLocation.podspec` links `CoreMotion` and compiles the motion code (Swift flag `-DBACKGROUND_LOCATION_MOTION`) only when the app's Podfile sets `$BackgroundLocationMotionActivity = true` before its first `target`, followed by `pod install`. Without the flag the library references no CoreMotion API, and enabling `motionActivity` in JavaScript emits `MOTION_ACTIVITY_UNAVAILABLE` while the permission functions resolve `unavailable`.
- **(Android) Permissions stay in the app** — the library manifest declares no activity recognition permission; it only adds the non-exported `com.backgroundlocation.motion.MotionActivityReceiver`. Apps that enable the feature declare `android.permission.ACTIVITY_RECOGNITION` (runtime permission on Android 10, API 29, and later) and `com.google.android.gms.permission.ACTIVITY_RECOGNITION` with `android:maxSdkVersion="28"` (granted at install time on Android 9 and earlier).
- **Expo plugin prop `motionActivity`** (`{}` or `{ usageDescription }`, type `MotionActivityPluginProps`) — adds both activity recognition permissions (the Play services entry with `android:maxSdkVersion="28"`) without duplicating or changing entries the app already declares, writes `NSMotionUsageDescription` (the prop, then a value already in `Info.plist`, then a default) and inserts `$BackgroundLocationMotionActivity = true` into the Podfile before the first target. Without the prop the prebuild output is unchanged. A value that is not a plain object throws `PluginError` `INVALID_MOTION_ACTIVITY`, and an unknown nested key throws `UNKNOWN_PROP` naming `motionActivity.<key>`. Removing the prop later requires `npx expo prebuild --clean`, because an incremental prebuild does not remove the Podfile line.
- New [Motion Activity guide](https://gabriel-sisjr.github.io/react-native-background-location/docs/guides/motion-activity) (setup per platform, permission flow, how the reduction works, warnings, risk profile and recommended settings) and [`useMotionActivity` reference](https://gabriel-sisjr.github.io/react-native-background-location/docs/api-reference/hooks/useMotionActivity); motion sections in the API reference, Getting Started, Expo, Production, Architecture and Troubleshooting pages; a manual device test plan in the Testing page.
- Example app: a motion activity toggle (off by default), a reduction toggle, permission check/request buttons and an event and warning log. `example-expo` enables the plugin prop, so CI builds an app with CoreMotion compiled in.

### Changed

- **`LocationWarningType` widened from 3 to 11 members:** the four warnings iOS already emitted (`LOCATION_UPDATES_PAUSED`, `LOCATION_UPDATES_RESUMED`, `PERMISSION_REVOKED`, `PERMISSION_DOWNGRADED`) and the four `MOTION_*` warnings. The runtime behaviour of the existing warnings is unchanged, but **code that switches exhaustively over the union (for example with a `never` check) stops compiling** until it handles the new members or adds a `default` branch. New members may be added in minor releases.
- **(Android) Room database version 2.** The upgrade from version 1 is an additive migration: `tracking_state` gains two nullable columns, `distanceFilter` (REAL) and `motionOptionsJson` (TEXT), and every stored location, tracking state, geofence and geofence transition is preserved. The destructive fallback now applies only to paths without a registered migration (a downgrade or an unknown version); before, every schema change would have cleared the database. The exported schema is `android/schemas/com.backgroundlocation.database.LocationDatabase/2.json`.
- **Breaking: `react-native` peer range raised from `>=0.73.0` to `>=0.77.0`.** Projects pinned to React Native 0.76 or older get a peer-dependency warning or error on install, and their Android build stops with `[BackgroundLocation] No known KSP release for Kotlin Gradle plugin …` (Kotlin 1.9.24 on React Native 0.76, for example). In practice the range only catches up with what already did not build: the old floor has not built on Android since `0.6.0` because of the library's KSP pin, and the sources need React Native 0.76 or newer anyway (`BaseReactPackage`, and `Service.onTimeout(Int, Int)`, which needs `compileSdk` 35). Room 2.8 needs Kotlin 2.0, and React Native 0.77 is the first release whose template uses Kotlin 2.0 (2.0.21). iOS is unchanged.
- **(Android) The library no longer pins AGP or the Kotlin Gradle plugin.** `android/build.gradle` adds no `com.android.tools.build:gradle` or `kotlin-gradle-plugin` classpath entry: the app's root build provides both, as the React Native and Expo templates already do. The previous pins (AGP `8.7.2`, KGP from `kotlinVersion`) never took effect in apps, because the root build's classloader wins. A root build without AGP, or an AGP 8 root without KGP, now fails at configuration with a `[BackgroundLocation]` message that says what to add. AGP 9 with built-in Kotlin works without an explicit KGP.
- **(Android) KSP is selected from the app's toolchain** instead of the fixed `2.1.20-1.0.32`. In order:
  1. a KSP plugin that the root build already loads is used as is, and the library adds none;
  2. the Gradle property `BackgroundLocation_kspVersion` (for example in `android/gradle.properties`);
  3. `rootProject.ext.kspVersion`, which Expo sets (SDK 54 and 57: `2.1.20-2.0.1`, SDK 58: `2.2.10-2.0.2`), except when AGP 9 built-in Kotlin is on and the value is not KSP 2.3 or newer;
  4. a built-in table keyed by the loaded Kotlin Gradle plugin version: Kotlin 2.0.x and 2.1.x map to the KSP release built for that exact version (for example `2.0.21` → `2.0.21-1.0.28`, `2.1.20` → `2.1.20-2.0.1`), and Kotlin 2.2 or newer with AGP 8.12 or newer maps to KSP `2.3.14`, the only KSP line that supports AGP 9 built-in Kotlin.

  Gradle prints the choice once per build, for example `[BackgroundLocation] SELECT agp=9.2.1 kgp=2.2.10 (loaded KGP) builtInKotlin=true ksp=2.3.14 via lookup table`. A combination the table does not know (Kotlin below 2.0, a Kotlin patch release without a known KSP, Kotlin 2.3 with AGP below 8.12) fails with a message that explains how to set `kspVersion`, and a `BackgroundLocation_kspVersion` below 2.3 fails under built-in Kotlin. Tested: Kotlin 2.0.21 (React Native 0.77, KSP `2.0.21-1.0.28`), 2.1.20 (React Native 0.80 to 0.86 and the example app, KSP `2.1.20-2.0.1`) and 2.2.10 on AGP 9.2.1 with built-in Kotlin off and on (React Native 0.87 and 0.88, Expo SDK 58, KSP `2.3.14`). The other table rows come from Maven Central metadata. See [Compatibility](https://gabriel-sisjr.github.io/react-native-background-location/docs/getting-started/installation#compatibility).
- **(Android) Room 2.6.1 → 2.8.5.** `room-ktx` is no longer a dependency: it has been empty since Room 2.7, which moved the coroutine and Flow APIs into `room-runtime`. The database schema is unchanged (version 2, same identity hash, committed schema files byte-identical), and so is the migration policy: the deprecated `fallbackToDestructiveMigration()` is replaced with `fallbackToDestructiveMigration(dropAllTables = false)`, which, like the old call on Room 2.6, drops and recreates only the library's four tables, and only when no migration path exists. Room 2.6.1 cannot run under KSP2, which every Kotlin Gradle plugin from 2.1.21 on requires.
- **(Android) Room schemas are exported only in the library's own development builds.** With the Gradle property `BackgroundLocation_exportRoomSchemas=true` (set in `example/android/gradle.properties`) KSP writes `android/schemas`; every other build, including every app build, points `room.schemaLocation` at the library module's build directory (`<library build dir>/roomSchemas`). App builds no longer write into `node_modules/@gabriel-sisjr/react-native-background-location/android/schemas`, and Room does not warn about a missing schema export directory.

### Fixed

- **(Android) Builds with Kotlin 2.2 and AGP 9 (React Native 0.87 and 0.88, Expo SDK 58).** With `1.0.0` the KSP pin `2.1.20-1.0.32` failed at task creation (`Could not create task ':gabriel-sisjr_react-native-background-location:kspDebugKotlin'` … `property 'classpathSnapshotProperties.useClasspathSnapshot' because it has no value available`), and Room 2.6.1 fails under any KSP2 release (`unexpected jvm signature V`). Expo's `rootProject.ext.kspVersion` was ignored. The KSP selection and Room 2.8.5 above fix both. With built-in Kotlin, Expo SDK 58's `kspVersion` (`2.2.10-2.0.2`) would fail with `Using kotlin.sourceSets DSL to add Kotlin sources is not allowed with built-in Kotlin.`, so the library uses KSP `2.3.14` there instead.

- **Warning `timestamp`** — `LocationWarningEvent.timestamp` was declared as required but never sent. Every warning, old and new, now carries `timestamp` (milliseconds since epoch, taken when the native layer emits the warning) on both platforms.
- **(iOS)** `LOCATION_UPDATES_PAUSED`, `LOCATION_UPDATES_RESUMED`, `PERMISSION_REVOKED` and `PERMISSION_DOWNGRADED` were emitted but missing from `LocationWarningType`; they are now typed and documented.
- **(iOS)** Crash recovery restores `activityType`, which a recovered session used to reset to the default `OTHER`, and keeps `waitForAccurateLocation`. Options that have no Core Data attribute are kept in `UserDefaults` (`bg_location_tracking_options_ext`), so the Core Data model is unchanged, and recovered options go through the same validation as `startTracking`.
- **(Android)** Crash recovery restores `distanceFilter`. It was not persisted, so a recovered session delivered every update regardless of the distance filter.
- **(Docs)** The README quick start passed `tripId` inside the options object, where it is ignored and a new trip ID is generated; it now calls `startTracking('trip-1', { distanceFilter: 10 })`. `distanceFilter` and `foregroundOnly` are no longer marked as Android-only in the JSDoc and in the Types reference: both platforms apply them. The Battery Optimization guide said that no warning is emitted when iOS pauses location updates; the library emits `LOCATION_UPDATES_PAUSED` and `LOCATION_UPDATES_RESUMED`, and resumes the updates of trips that are not `foregroundOnly`.

### Internal

- CI: new `android-unit-tests` job that runs the library's Kotlin unit tests with `yarn test:android` (JDK 17; Robolectric for the Room migration test) and fails when no test ran, a test failed or a required test class is missing (`scripts/assert-junit-results.sh`). The same job checks that the library manifest declares no `ACTIVITY_RECOGNITION` and that the Room schema export is committed.
- CI: `build-ios` runs `yarn test:ios` (`scripts/run-ios-unit-tests.sh` compiles the Foundation-only motion sources with the cases in `ios-tests/motion-gate/` using `swiftc` for macOS, with no simulator) and asserts that the bare example compiles motion out, in the pod configuration and in the library binary. `expo ios build` asserts the opposite for `example-expo` (`scripts/assert-ios-motion-compile.sh`).
- CI: the Expo prebuild and tarball assertions follow the `motionActivity` prop: both permissions and the `maxSdkVersion` cap, the `NSMotionUsageDescription` precedence and exactly one Podfile flag line with the prop, none of them without it; the merged library manifest has no `ACTIVITY_RECOGNITION` and a non-exported receiver.
- **(Packaging)** The npm package no longer ships the Kotlin test sources: `files` now excludes `android/src/test` and `android/src/androidTest`. The iOS test runner (`ios-tests/`) is not published either.
- CI: new `android-compat` job (shown as `android compat (<case>)`) that builds the library's real `android/` module inside a minimal consumer root (`ci/android-compat`: React Native template-style root build, codegen from `node_modules`, a stand-in for the React Native Gradle plugin) for four toolchains: `rn077` (React Native 0.77.3, AGP 8.7.2, Kotlin 2.0.21, Gradle 8.14.3), `rn088-builtin-off` and `rn088-builtin-on` (React Native 0.88.1, AGP 9.2.1, Kotlin 2.2.0 declared and 2.2.10 loaded, Gradle 9.4.1, built-in Kotlin off and on) and `expo058-builtin-on` (an Expo SDK 58 style root with `ext.kspVersion = "2.2.10-2.0.2"` and built-in Kotlin on). `scripts/run-android-compat.sh <case>` runs a case (locally too) and asserts the selected KSP with `scripts/assert-ksp-selection.sh`, the KSP plugin that actually loaded, that `android/schemas` is untouched and, for `rn077` and `rn088-builtin-on`, the unit test results (Room migration test included). The fixture is not published (`ci/` is not in `files`).
- CI: `android-unit-tests` also asserts that `example/android/gradle.properties` sets `BackgroundLocation_exportRoomSchemas=true`, without which its committed-schema check would pass without exporting anything. `scripts/verify-expo-tarball.sh` expects the new `react-native` peer range.
- New root scripts `test:android` and `test:ios`; new Jest suites for the motion API, the `useMotionActivity` hook, the warning type union (its members must match the native sources) and the Podfile mod of the plugin.

### Notes

- **Off by default.** Apps that do not set `motionActivity` see no new runtime behaviour beyond the fixes above (warning `timestamp`, recovered `distanceFilter`, `activityType` and `waitForAccurateLocation`) and the automatic Room migration.
- **Upgrading.** The library needs React Native 0.77 or newer. Apps on the React Native or Expo templates need no Gradle change: remove any workaround that forced a KSP or Room version for this library (a `resolutionStrategy`, a patched `android/build.gradle`), and check the `[BackgroundLocation] SELECT` line in the Gradle output. If the build stops with a `[BackgroundLocation]` KSP message, set `BackgroundLocation_kspVersion` as described in [Troubleshooting](https://gabriel-sisjr.github.io/react-native-background-location/docs/troubleshooting#android-build-fails-with-a-backgroundlocation-ksp-error). No code change is needed unless you switch exhaustively over `LocationWarningType`: handle the new members or add a `default` branch. See `BREAKING_CHANGES.md`. The Room migration runs the first time the database opens after the upgrade. On iOS, the pod gains the motion activity source files in every build; if your Podfile has a `post_install` hook that adds objects to the Pods project (for example MapLibre's Swift package hook) and Xcode then reports the Pods project as damaged, see [Troubleshooting](https://gabriel-sisjr.github.io/react-native-background-location/docs/troubleshooting#xcode-reports-that-the-pods-project-is-damaged-after-upgrading): React Native turns CocoaPods' deterministic UUIDs off, and the new files may make the generated identifiers collide.
- **Google Play.** Google Play lists `ACTIVITY_RECOGNITION` among the permissions in scope of health-related sensitive data. Apps that enable motion activity on Android need to show a prominent in-app disclosure and get the user's affirmative consent before `requestMotionPermission()`, complete the Health apps declaration in Play Console, and declare motion-derived data that leaves the device in the Data safety form under Health and fitness > Fitness info. See the [Google Play compliance guide](https://gabriel-sisjr.github.io/react-native-background-location/docs/production/google-play-compliance#motion-activity-optional).
- **iOS purpose string and privacy.** `NSMotionUsageDescription` is required only when the CoreMotion code is compiled in (Podfile flag or Expo prop). The library's `PrivacyInfo.xcprivacy` is unchanged: CoreMotion has no required-reason API category, and the library never sends motion data anywhere. If your app uploads or shares motion-derived data, declare it yourself (Fitness in the App Store privacy details and your app's privacy manifest).
- **Battery versus fixes.** The reduction saves battery only while the device is stationary. While reduced, no fixes are recorded except one forced fix per `maxReducedDuration`, and the displacement check is coarse (keep-alive fixes can be off by kilometres), so the motion classifier is the main way back to full accuracy. No reduction happens during the first `automotiveCooldown` of a session or while a vehicle was detected within that time. On Android the reduction timers are inexact allow-while-idle alarms (no exact-alarm permission is needed): outside Doze they can fire up to about 75% later than configured (with the defaults, up to about 8.75 minutes for the stationary delay, 17.5 for the cooldown, 52.5 for the maximum reduced duration and 3.5 for the probe), and later still in Doze. On iOS the maximum-duration and probe timers follow wall-clock time, so time the device spends asleep counts toward them. The defaults are the recommended settings for fleets. See the guide's risk profile.
- **Android notification text.** The reduced-state text defaults to English; apps in other languages set `motionActivity.reduceWhenStationary.notificationText`.
- Not included in this release: a fallback for Android devices without Google Play services; starting detection in the middle of a session after the permission is granted (it starts with the next `startTracking`); an XCTest target for the iOS motion code (the decision logic is covered by the `swiftc` runner, and a manual device test plan covers the rest); a Fitness entry in the library's privacy manifest; applying `waitForAccurateLocation` and `maxWaitTime` on Android, which are accepted and persisted for recovery but not passed to the location request.

## [1.1.0]

> **Expo support.** The package now ships an Expo config plugin, so projects on Expo SDK 54 or later (`expo prebuild` / EAS Build) get the Android permissions, iOS usage strings, `UIBackgroundModes` and the iOS 16.0 deployment target configured automatically. **Bare React Native apps are unaffected:** the public TypeScript API, the TurboModule Codegen spec, the native event names and the Android/iOS runtime code are unchanged. Compared with `1.0.1`, the only change to the native sources and resources is the iOS privacy manifest, which now declares its `UserDefaults` usage. This release also contains the `1.0.1` changes (Android build fix for AGP 9), which were only published as a beta. `1.1.0` was only published as the `1.1.0-rc` pre-release (`beta` dist-tag); `latest` stayed on `1.0.0`. These changes ship in `1.2.0`.

### Added

- **Expo config plugin** — list `@gabriel-sisjr/react-native-background-location` in the `plugins` array of `app.json` / `app.config.ts` (entry point `app.plugin.js`, compiled sources in `plugin/build/`). On every `expo prebuild` it:
  - injects the seven Android permissions declared by the library (`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`) into `AndroidManifest.xml`, each exactly once, also when the app already declares some of them;
  - writes `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription` and `NSLocationAlwaysUsageDescription` into `Info.plist` (plugin option, then a value already in `ios.infoPlist` or set by a plugin listed after this one, then a generic default; a plugin listed before this one that sets the same key itself, such as `expo-location`, runs later and wins) and adds `location` to `UIBackgroundModes` exactly once;
  - raises the iOS deployment target to 16.0 when the project is set lower (`ios.deploymentTarget` in `Podfile.properties.json` and every `IPHONEOS_DEPLOYMENT_TARGET` of the Xcode project), so `expo-build-properties` is no longer needed for that. Whether `ios.deploymentTarget` has to be written at all is decided from the template default in the generated `ios/Podfile` (the fallback after `||` in the `platform :ios` line); the Expo SDK number is only the fallback when that line cannot be parsed. A project that keeps the default of Expo SDK 56 and later (16.4) is left untouched. The result does not depend on where `expo-build-properties` (or any other plugin that uses regular mods) sits in `plugins`, a higher value is never lowered, and an `ios.deploymentTarget` below 16.0 that the project set explicitly is overridden with a warning;
  - stops the prebuild with a `PluginError` (`NEW_ARCHITECTURE_DISABLED`) when the New Architecture is explicitly disabled (`newArchEnabled: false`, in the app config or through `expo-build-properties`) on Expo SDK 54 or earlier; Expo SDK 55 and later cannot disable it. The library only supports the New Architecture: on iOS with the legacy architecture the native build still succeeds, but the app throws as soon as the package is imported;
  - prints a non-fatal warning, and still applies its changes, when the project uses an Expo SDK older than 54. It stays silent when the SDK version is unknown.
- **Plugin options** — `locationWhenInUseUsageDescription`, `locationAlwaysAndWhenInUseUsageDescription`, `locationAlwaysUsageDescription` and `temporaryUsageDescriptions` (merged into `NSLocationTemporaryUsageDescriptionDictionary`; the library has no runtime API that consumes it). Props are validated before any file is touched: invalid values throw a `PluginError`, and so do unknown or misspelled options (`UNKNOWN_PROP`, which lists the supported ones). `BackgroundLocationPluginProps` and `PluginError` are exported from `@gabriel-sisjr/react-native-background-location/app.plugin`.
- New [Expo Config Plugin guide](https://gabriel-sisjr.github.io/react-native-background-location/docs/guides/expo-config-plugin) (prerequisites, supported SDK versions, options, troubleshooting, bare-to-Expo migration), Expo notes in the README and in the Installation, iOS Setup and Permissions pages, and an "Expo config plugin bug" issue template.
- `example-expo/` Yarn workspace on Expo SDK 54, used by CI to run `expo prebuild` against the plugin end to end.
- Jest `plugin` project (snapshot, idempotency and modifier tests) next to the existing `lib` project; `yarn test` runs both.

### Changed

- **Minimum supported Expo SDK is 54** (React Native 0.81, React 19.1). SDK 50-53 are not supported: the plugin prints a warning there and does not block the prebuild. The `react-native` peer range was unchanged in `1.1.0-rc` (`>=0.73.0`); `1.2.0` raises it to `>=0.77.0`.
- **New optional peer dependency `expo`** (range `*`, `peerDependenciesMeta.expo.optional`). It is only needed for the Expo config plugin, which imports its helpers from `expo/config-plugins` and therefore always runs against the Expo SDK of the app. The range is `*` on purpose, so it does not conflict with the `expo` release a project already has. No earlier release declared an `expo` or `@expo/config-plugins` peer.
- `package.json` `exports` now also exposes `./app.plugin` (with types) and `./app.plugin.js`; the existing `.` and `./package.json` entries are unchanged. `files` now lists `app.plugin.js`, `app.plugin.d.ts` (types for the `./app.plugin` import, so it also resolves under `moduleResolution: node`) and `plugin/build`. It is an allow-list: plugin sources, tests, tsconfig files and `plugin/README.md` are not listed, so they are not published.
- `yarn prepare` builds the plugin and then the library (`tsc --project plugin/tsconfig.json && bob build`). It does not call Yarn, so it also runs where Yarn is not available, such as an install from a Git URL or a fork. A new `prepublishOnly` script makes `npm publish` run `yarn typecheck`, `yarn typecheck:plugin:tests`, `yarn lint` and `yarn test`, then rebuild the plugin and the library, so a publish (locally, and from the Publish and Pre-release workflows) stops before anything is uploaded when one of those checks fails.
- Documentation now states iOS 16.0 as the minimum (Introduction, Geofencing, Production Checklist, both Contributing pages, `llms.txt` and `llms-full.txt`). `BackgroundLocation.podspec` has required iOS 16.0 since `0.10.0`; the earlier "iOS 13+" statements were wrong.

### Fixed

- **(iOS)** `PrivacyInfo.xcprivacy` now declares the `UserDefaults` required-reason API (`NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1`). The library keeps its stop token, recovery counters and geofence notification settings in `UserDefaults` (`ios/LocationStorage.swift`, `ios/GeofenceNotificationConfigStore.swift`), but the bundled manifest listed no accessed API types.
- **(Docs)** The Notification Customization guide documented `<meta-data>` keys (`com.backgroundlocation.notification.*`) and a convention drawable (`ic_notification`) that the Android code never reads, and called `updateNotification` with an object. It now documents `com.backgroundlocation.default_notification_icon`, `default_notification_large_icon` and `default_notification_color`, the `bg_location_notification_icon` / `bg_location_notification_large_icon` drawables, and `updateNotification(title, text)`.
- **(Packaging)** The npm package no longer ships `lib/typescript/website/`: three declaration files generated from the documentation site, with their source maps, that every release since `0.14.0` included by mistake. `tsconfig.build.json` now excludes `website`, `example-expo` and `plugin`, so `lib/typescript/` holds only the library's own typings.

### Internal

- CI: `expo prebuild (android)` and `expo prebuild (ios)` (quick gate, both on Ubuntu) run `expo prebuild` on `example-expo/` and assert the generated native projects; `expo android build` runs Gradle `assembleDebug` on the prebuilt project and checks the merged manifest; `expo ios build` runs `pod install` and `xcodebuild` for the iOS Simulator; `expo tarball (sdk-54)` to `expo tarball (sdk-58)` install the packed npm tarball with plain `npm install` into fresh Expo SDK 54 to 58 apps, then run `expo prebuild` and value-level assertions. The native builds cover Expo SDK 54 only; SDK 55 to 58 are checked up to the prebuild.
- CI: `scripts/assert-expo-prebuild-output.sh` asserts values (permissions, usage strings and their precedence, background modes, deployment target, New Architecture) of the generated native projects, and `scripts/verify-expo-tarball.sh` reproduces the tarball checks locally. `build-library` packs the npm tarball once, checks its contents and uploads it for the `expo tarball` jobs; `lint` also type-checks the plugin sources and tests; `test` fails when the plugin Jest project is not collected. The Publish and Pre-release workflows type-check the plugin and run the same tarball content check before publishing.
- Tooling for the plugin: `build:plugin` Turborepo task, Lefthook type-check hooks for `plugin/**` and for the plugin tests, ESLint overrides for `plugin/**` and `app.plugin.js`, `plugin/build/` in `.gitignore`, and lychee excludes for `example-expo/` and `plugin/build/`.

### Notes

- **Bare React Native apps need no action.** See `BREAKING_CHANGES.md` for the precise list of what changed in the package metadata.
- **Expo and `compileSdk`.** The library's Android code needs `compileSdk` 35 or newer (Expo SDK 54 defaults to 36). If your project pins `compileSdkVersion` to 34 or lower through `expo-build-properties`, remove or raise it.
- Not included in this release: plugin options for the notification icon and color, and options to opt out of background location.

## [1.0.1] - 2026-09-15

> **Patch release (Android build fix).** Fixes Android Gradle configuration on projects that use Android Gradle Plugin (AGP) 9. No public API, TurboModule spec or runtime behavior changed. `1.0.1` was only published to npm as the `1.0.1-beta.20260915172131.fae04bd` pre-release (`beta` dist-tag); `latest` stayed on `1.0.0`. These changes ship in `1.2.0` (they were also part of the `1.1.0-rc` pre-release).

### Fixed

- **(Android)** Gradle configuration no longer fails with `Cannot add extension with name 'kotlin'` on AGP 9 ([#50](https://github.com/gabriel-sisjr/react-native-background-location/pull/50)). AGP 9 ships built-in Kotlin support and registers the `kotlin` extension itself, so applying `kotlin-android` again failed the build. `android/build.gradle` now applies `kotlin-android` only when no `kotlin` extension has been registered yet. The check looks for the extension directly, so it needs no AGP version table and also covers AGP 10, where the `android.builtInKotlin` opt-out is removed.

### Internal

- CI: the `build-ios` job resolves Xcode with `latest-stable` instead of the exact `16.4` pin, which stopped resolving after `macos-latest` moved from macOS 15 to macOS 26, and logs the selected toolchain ([#51](https://github.com/gabriel-sisjr/react-native-background-location/pull/51)).
- Example app: the `build:ios` script passes `SWIFT_ENABLE_EXPLICIT_MODULES=NO`, because Xcode 26 enables Swift explicit modules by default, which breaks the prebuilt React Native core (`RCT_USE_PREBUILT_RNCORE`) on React Native 0.81.

Thanks to [@gabrieldonadel](https://github.com/gabrieldonadel) for the AGP 9 fix.

## [1.0.0] - 2026-06-10

> **First stable release of the 1.x line.** Promotes `1.0.0-rc1` to stable ([#48](https://github.com/gabriel-sisjr/react-native-background-location/pull/48)). From `1.0.0` forward the library follows strict semver; the public TypeScript surface, the TurboModule Codegen spec and the native event names are frozen for the 1.x line (see the `1.0.0-rc` entry below). No public API, native or behavior changes since `1.0.0-rc` or `0.17.0`.

### Changed

- README: removed the "Expo" installation section, which described an Expo config plugin that was not part of the package.
- `package.json` version bumped from `1.0.0-rc` to `1.0.0`.

### Internal

- `yarn.lock` fixed after the release-candidate pipeline run: the `example` workspace resolves the local package instead of the `0.17.0` registry copy.

### Notes

- **No public API or native behavior changed since `1.0.0-rc` / `0.17.0`.** Consumers on `0.17.0` or `1.0.0-rc1` can upgrade with zero code changes.
- The README published with `1.0.0` still lists an "Expo config plugin for managed workflows" feature bullet and links to an Expo guide. The plugin was not part of the `1.0.0` package (no `app.plugin.js`) and the guide was not published; both arrive with `1.2.0` (first published in the `1.1.0-rc` pre-release).

## [1.0.0-rc] - 2026-05-27

> **First release candidate for the 1.x line.** From `1.0.0` forward, the library follows strict semver: breaking changes ship only on a major version bump. Three surfaces are explicitly frozen for the 1.x line: (1) the public TypeScript surface (named exports from `src/index.tsx`), (2) the TurboModule Codegen spec (`src/NativeBackgroundLocation.ts`), and (3) the native event names emitted via `NativeEventEmitter` (`onLocationUpdate`, `onLocationError`, `onLocationWarning`, `onNotificationAction`, `onGeofenceTransition`). No native (Android/iOS) code changes and no public TypeScript API changes since `0.17.0` this release candidate exists to declare API stability, not to introduce behavior.

### Changed

- README rewritten for the 1.0 launch: leaner top-level navigation, clearer install/setup path, and consolidated examples. No content was removed in a way that affects behavior; the deep-dive material remains addressable via [documentation](https://gabriel-sisjr.github.io/react-native-background-location) referenced from the README.
- `package.json` version bumped from `0.17.0` to `1.0.0-rc`. No dependency, peer-dependency, or build-config changes.

### Notes

- **No public API or native behavior changed since `0.17.0`.** This RC is a stability declaration only -- consumers on `0.17.0` can upgrade with zero code changes.
- For migration context from earlier pre-1.0 versions, see the breaking-change history already documented in this file: `0.17.0` (iOS default `LocationActivityType` changed from `.automotiveNavigation` to `.other`; auto-resume in `didPauseLocationUpdates`), `0.14.0` (default export removed from `src/index.tsx`; named exports only), and `0.12.0` (`PermissionState` restructured to the granular shape; flat `notification*` fields on `TrackingOptions` consolidated into `notificationOptions`).
- The 1.x line will continue to maintain backward compatibility within the major; any breaking change requires a `2.0.0` bump.

## [0.17.0] - 2026-05-24

> ⚠️ **Behavioral change (iOS default activity type):** apps relying on the previous `.automotiveNavigation` default may observe pause/auto-resume timing differences. See the [Migrating from v0.16.0 to v0.17.0](https://github.com/gabriel-sisjr/react-native-background-location/blob/b977adbdafa58a10ae4d6d21a5267cf8abdb6e39/website/docs/migration/v0-17-0.md) section in the DOCS. No API or type changes.

### Added

- **`LocationActivityType` enum** exposed on the public API with five values: `OTHER`, `AUTOMOTIVE_NAVIGATION`, `FITNESS`, `OTHER_NAVIGATION`, `AIRBORNE`. Maps to iOS `CLLocationManager.activityType`. Has no effect on Android — the option crosses the bridge as a string and is silently ignored by the Android native layer.
- **`TrackingOptions.activityType`** optional field that controls iOS motion classification. Defaults to `LocationActivityType.OTHER`.
- **iOS auto-resume on `didPauseLocationUpdates`** — when the system pauses location updates during an active trip (non-`foregroundOnly`), the library now immediately resumes them while still emitting the existing `LOCATION_UPDATES_PAUSED` warning for observability.
- Example app: new activity-type chip selector reusing the existing preset UX (no new dependencies).
- `ios/LocationActivityType.swift` — new mapping helper between the wire-string enum values and `CLActivityType`. Unknown strings funnel through `guardLogger` and fall back to `.other`.

### Changed

- **Default iOS activity type changed from `.automotiveNavigation` to `.other`.** This fixes [#44](https://github.com/gabriel-sisjr/react-native-background-location/issues/44), where iOS would stop emitting location updates 2–3 minutes after the device became stationary because `.automotiveNavigation` made the motion classifier aggressively pause the stream once the user appeared to stop driving. Consumers building turn-by-turn navigation apps should opt back in explicitly with `{ activityType: LocationActivityType.AUTOMOTIVE_NAVIGATION }`.
- `TrackingOptions.updateInterval`, `fastestInterval`, `maxWaitTime`, and `waitForAccurateLocation` are now annotated `@platform Android` in JSDoc. Their iOS behavior is unchanged (still accepted by the bridge, still ignored at the native layer — iOS does not expose comparable knobs and uses `distanceFilter` + `accuracy` only).
- Internal: `src/hooks/useBackgroundLocation.ts` now consumes the canonical `toTrackingOptionsSpec` mapper instead of duplicating the conversion inline. Prevents future option fields from silently being dropped by the hook entry point.

### Fixed

- **iOS:** background tracking no longer stops within 2–3 minutes of the device becoming stationary ([#44](https://github.com/gabriel-sisjr/react-native-background-location/issues/44)). Root cause was the hardcoded `.automotiveNavigation` activity type combined with no auto-resume on `didPauseLocationUpdates`. Both halves of the fix ship in this release: the default activity type is now `.other`, and any system-initiated pause is reversed immediately while the trip is still active.

### Notes

- **API-compatible release.** No public TypeScript types were removed and no method signatures changed. Existing call sites that omit `activityType` continue to compile and run, but the runtime default behavior changes from `.automotiveNavigation` to `.other` — see the migration note in `README.md`.
- The auto-resume in `didPauseLocationUpdates` cannot be disabled; the `LOCATION_UPDATES_PAUSED` warning event continues to be emitted for observability.

## [0.16.0] - 2026-05-17

### Added

- **iOS native nil-guard** (Workstream A — defense-in-depth complement to the v0.15.1 fix for issue [#39](https://github.com/gabriel-sisjr/react-native-background-location/issues/39)): `LocationManagerWrapper.swift` exposes a new `startTracking(tripId:rawOptions:)` entry point that funnels untrusted options through a guarded factory `TrackingOptions.from(rawOptions:methodName:)`. Degenerate input (nil, non-dictionary, missing keys, wrong-type values) is silently coerced to safe defaults. Emits one `[BackgroundLocation] <methodName> received <reason>; falling back to defaults` line via the internal `guardLogger` seam (`ios/GuardLogger.swift`). Never throws, never rejects the Promise, never emits a JS event.
- **`ios/GuardLogger.swift`** — internal logger seam (`internal var guardLogger: (String) -> Void`). Default is `NSLog`. Test seam for upcoming Workstream B XCTests.

### Changed

- **`ios/BackgroundLocation.mm`** is now a thin TurboModule pass-through (architectural option A4). All input-validation logic moved into Swift. Helper renamed `optionsDictionaryFrom:` → `transportDictFromCodegenSpec:` to reflect its transport-only role.

### Fixed

- **RR-DX-6** — Removed the phantom `<TestableReference>` block in `example/ios/BackgroundLocationExample.xcodeproj/xcshareddata/xcschemes/BackgroundLocationExample.xcscheme` that pointed to a non-existent `BackgroundLocationExampleTests` target. The scheme now passes `xmllint` and `xcodebuild -list`. (The real XCTest target lands with Workstream B.)

### Notes

- **No public API changes.** TypeScript exports from `src/index.tsx` and the TurboModule Codegen spec (`src/NativeBackgroundLocation.ts`) are byte-stable vs v0.15.1.
- **No Android changes.** The Android Kotlin module is unchanged from v0.15.1.
- The v0.15.1 TS-layer normalization (`src/utils/trackingOptionsMapper.ts`) is preserved as the first line of defense.
- Workstream B (XCTest target), Workstream C (CI matrix), Workstream D (CI quick-wins), and Workstream E (Jest hardening) are tracked separately and remain deferred.

## [0.15.1] - 2026-05-06

> **Hotfix** -- resolves a deterministic iOS crash on `startTracking()` when no `options` argument is provided ([#39](https://github.com/gabriel-sisjr/react-native-background-location/issues/39)). No behavior change for callers who already pass an options object. No native (Android/iOS) source change in this release; the fix is contained in the TypeScript bridge layer.

### Fixed

- **(iOS)** Deterministic `EXC_BAD_ACCESS (code=1, address=0x0)` crash when calling `startTracking()`, `startTracking('trip-id')`, or `startTracking('trip-id', undefined)` ([#39](https://github.com/gabriel-sisjr/react-native-background-location/issues/39)). Root cause: the TurboModule ObjC++ bridge declares `options` as a non-nullable C++ reference (`JS::NativeBackgroundLocation::TrackingOptionsSpec &options`). When the JS caller omits `options`, React Native's `RCTTurboModule.mm` skipped the `RCTCxxConvert` step and passed `nil` directly into the `NSInvocation` slot, leaving the ObjC++ method with a reference whose `this == NULL`. The first method invocation on that reference (`options.accuracy()`) dereferenced `0x0` at `BackgroundLocationSpec.h:155` and triggered a Mach-level signal that cannot be caught by `@try/@catch`. The TypeScript layer now normalizes `undefined`/`null` to `{}` before crossing the bridge, guaranteeing a non-nil `NSDictionary` reaches the ObjC++ entry point and the C++ struct is constructed via the standard `RCTCxxConvert` path. See `docs/analysis/issue-39-ios-crash.md` for the full empirical analysis.

### Changed

- `toTrackingOptionsSpec` (`@internal`, `src/utils/trackingOptionsMapper.ts`): return type tightened from `TrackingOptionsSpec | undefined` to non-optional `TrackingOptionsSpec`; input widened from `options?: TrackingOptions` to `options?: TrackingOptions | null` to also accept explicit `null`. When the input is `null`/`undefined` (or the no-arg form), the helper now returns `{}` instead of `undefined`. **Non-breaking**: the only caller is `src/index.tsx` and the public `startTracking` signature is unchanged.

### Internal

- `src/__tests__/utils/trackingOptionsMapper.test.ts` -- 9 new unit tests covering the issue-#39 contract: `undefined` input returns `{}`, `null` input returns `{}`, no-arg invocation returns `{}`, empty `{}` input still returns `{}` (backward compat), fully populated options round-trip correctly, `LocationAccuracy` enum-to-string conversion, `notificationOptions` JSON-stringification, `notificationOptions` left undefined when omitted, and `distanceFilter: 0` preserved (truthiness-trap guard).
- `src/__tests__/index.test.ts` -- 4 pre-existing assertions updated from `undefined` to `{}` for the second argument passed to `BackgroundLocationModule.startTracking`. Total suite: 482/482 passing across 16 suites.

Thanks to [@qb1ty](https://github.com/qb1ty) for the detailed reproduction snippet and for empirically validating the `startTracking({})` workaround on the affected toolchain.

## [0.15.0] - 2026-04-27

> **Non-breaking change** -- the `requestPermissions` closure returned by `useLocationPermissions` now accepts an optional `RequestPermissionsOptions` argument. Existing zero-arg callers continue to work unchanged.

### Added

- `PermissionRationale` public type -- localized strings (`title`, `message`, `buttonPositive`, `buttonNegative`, `buttonNeutral`) for an Android system permission dialog. Reusable shape designed to be shared by future sibling fields (`foregroundRationale`, `notificationRationale`).
- `RequestPermissionsOptions` public type -- options envelope accepted by `requestPermissions`, currently exposing the optional `backgroundRationale` field.
- `backgroundRationale` parameter on `useLocationPermissions().requestPermissions()` -- threads localized copy into the Android background-location system dialog (`PermissionsAndroid.request(ACCESS_BACKGROUND_LOCATION, ...)`, API 29+). Silently ignored on iOS, on Android < 29, on the foreground-only flow (`requestMultiple`), and on the `POST_NOTIFICATIONS` request.
- `src/utils/resolveRationale.ts` -- `@internal` resolver that merges a partial `PermissionRationale` over the library's English defaults on a per-field basis. Each field is read explicitly (no key iteration); empty strings, whitespace-only strings, `undefined`, and `null` all fall back to the default. Re-exported from `src/utils/index.ts` (the defaults constant and the resolved interface remain module-private).
- `BACKGROUND_RATIONALE_OPTIONS` showcase in `example/src/App.tsx` -- module-scoped `RequestPermissionsOptions` constant with Portuguese strings, wired into the "Grant Permissions" button to demonstrate the localized flow.
- 21 new tests covering the rationale flow: 9 unit tests for `resolveRationale` (MR-1..MR-9, including default fallback, full override, partial override, empty-string fallback, whitespace-only fallback, mixed inputs, and trim-then-truthy semantics) and 12 hook integration tests (RP-1..RP-12, including the zero-arg path, `undefined`/`{}`/`{ backgroundRationale: undefined }`/`{ backgroundRationale: {} }` defaults, full Portuguese override, partial override, empty/whitespace fallback, Android API < 29 skip path, foreground-denial skip path, and iOS skip path).

### Changed

- `useLocationPermissions().requestPermissions` signature widened from `() => Promise<boolean>` to `(options?: RequestPermissionsOptions) => Promise<boolean>`. **Non-breaking**: every existing zero-arg invocation type-checks and behaves identically. The hardcoded English literal block in `src/hooks/useLocationPermissions.ts` is now sourced from `resolveRationale(options?.backgroundRationale)`.
- `useGeofencePermissions` (alias of `useLocationPermissions` at `src/hooks/index.ts`) inherits the new option for free with no extra code.

## [0.14.0] - 2026-04-15

> **Breaking change** -- the public TypeScript API surface was cleaned up. The `BackgroundLocation` default export has been removed. No native (Android/iOS) behavior changed. Consumers must update their imports (see migration guide below and `BREAKING_CHANGES.md`).
>
> **Cross-project notice:** This library is consumed by **GereFrotaApp-Motoristas**. Bumping the library version there requires migrating all `import BackgroundLocation from ...` statements to named imports before the build will pass.

### BREAKING CHANGES

- **Removed default export** from `src/index.tsx`. The 6 tracking methods (`startTracking`, `stopTracking`, `isTracking`, `getLocations`, `clearTrip`, `updateNotification`) are now published exclusively as top-level named exports. Consumers using `import BackgroundLocation from '@gabriel-sisjr/react-native-background-location'` followed by `BackgroundLocation.<method>()` must migrate to `import { <method> } from '@gabriel-sisjr/react-native-background-location'`.

### Changed

- `src/index.tsx` is now a lean public-API facade that composes helpers from `src/utils/` and `src/errors/`. All `@internal` helpers have been extracted (see Added section).
- `example/src/App.tsx`, `src/__tests__/index.test.ts`, and `src/__tests__/integration/ios-tracking.test.ts` updated to use named imports.

### Added

- `src/utils/isNativeModuleAvailable.ts` -- `@internal` non-throwing probe for the TurboModule (returns `false` when running in a simulator without the module linked).
- `src/utils/trackingOptionsMapper.ts` -- `@internal` `toTrackingOptionsSpec()` helper that converts TypeScript enums to Codegen-compatible string values before crossing the TurboModule bridge. Previously inlined in `src/index.tsx`.
- `src/utils/geofenceValidation.ts` -- `@internal` `validateGeofenceRegion()` runtime validation (identifier, radius, coordinates, metadata shape).
- `src/utils/geofenceSerialization.ts` -- `@internal` `prepareGeofenceRegion()` and `serializeGeofenceRegion()` JSON serialization helpers (the TurboModule spec accepts strings because Codegen does not support typed object arrays).
- `src/utils/index.ts` -- barrel re-exporting all utils.
- `src/errors/GeofenceError.ts` -- `GeofenceError` class (moved from `src/index.tsx`). Still re-exported via `src/index.tsx` so `import { GeofenceError } from '@gabriel-sisjr/react-native-background-location'` continues to work.
- `src/errors/index.ts` -- barrel.

### Refactor

- Extracted all `@internal` helpers from `src/index.tsx` into `src/utils/`. `src/index.tsx` no longer contains inline enum-to-string conversion, module probing, geofence validation, or geofence serialization logic.
- Moved `GeofenceError` from `src/index.tsx` into a dedicated `src/errors/` folder. Public re-export preserved to avoid breaking type imports.
- Existing `src/utils/moduleCheck.ts` (`assertNativeModuleAvailable`) and `src/utils/objectUtils.ts` (`extractDefinedProperties`) are unchanged.

### Migration Guide

If upgrading from `0.13.x`:

```typescript
// Before (0.13.x and earlier)
import BackgroundLocation from '@gabriel-sisjr/react-native-background-location';

await BackgroundLocation.startTracking('trip-123');
await BackgroundLocation.updateNotification('Title', 'Text');
const status = await BackgroundLocation.isTracking();
const locations = await BackgroundLocation.getLocations('trip-123');
await BackgroundLocation.clearTrip('trip-123');
await BackgroundLocation.stopTracking();

// After (0.14.0)
import {
  startTracking,
  stopTracking,
  isTracking,
  getLocations,
  clearTrip,
  updateNotification,
} from '@gabriel-sisjr/react-native-background-location';

await startTracking('trip-123');
await updateNotification('Title', 'Text');
const status = await isTracking();
const locations = await getLocations('trip-123');
await clearTrip('trip-123');
await stopTracking();
```

No runtime behavior changed -- the method signatures and return types are identical. This is strictly an import-shape refactor. Run `yarn typecheck` after migration; any remaining default-import site will surface as a TypeScript error.

See `BREAKING_CHANGES.md` for the full migration guide including rationale and a find-and-replace recipe.

## [0.13.0] - 2026-03-30

> **Non-breaking change** -- the public TypeScript API is unchanged. This release is an internal Android refactor and bug fix only.

### Changed

- Migrated all Android event broadcasting from `LocalBroadcastManager` to Kotlin `SharedFlow` singletons. Location updates, geofence transitions, and notification actions now flow through type-safe `SharedFlow` channels instead of `Intent`-based broadcasts.
- `BackgroundLocationModule.kt` collects events from SharedFlow singletons via coroutine Jobs scoped to `moduleScope` (Dispatchers.Main), replacing the former `BroadcastReceiver` registration/unregistration pattern.
- Renamed "Broadcaster" to "Emitter" across the entire codebase (`LocationEventBroadcaster` -> `LocationEventEmitter`, `GeofenceEventBroadcaster` -> `GeofenceEventEmitter`) for consistency with the new SharedFlow-based architecture.
- Clarified documentation references to system `BroadcastReceiver` (`NotificationActionReceiver`, `BootCompletedReceiver`) vs. the removed internal `LocalBroadcastManager` mechanism.
- `LocationEventEmitter.kt` emits location events (update, error, warning) via `LocationEventFlow` instead of `LocalBroadcastManager.sendBroadcast()`.
- `GeofenceEventEmitter.kt` emits geofence transition events via `GeofenceEventFlow` instead of `LocalBroadcastManager.sendBroadcast()`.
- `NotificationActionReceiver.kt` emits directly via `NotificationActionFlow` instead of routing through `LocationEventEmitter`.
- `useLocationUpdates` hook: replaced periodic `setInterval` DB polling with one-time mount hydration and automatic `AppState`-based re-hydration on foreground resume. Exposed `refreshLocations()` method for on-demand DB sync.

### Added

- `LocationEventFlow.kt` -- `sealed interface LocationEvent` (Update, Error, Warning) + `LocationEventFlow` singleton with `MutableSharedFlow<LocationEvent>` (replay=0, buffer=64, DROP_OLDEST). Type-safe replacement for location broadcast intents.
- `GeofenceEventFlow.kt` -- `sealed interface GeofenceEvent` (Transition) + `GeofenceEventFlow` singleton with `MutableSharedFlow<GeofenceEvent>`. Type-safe replacement for geofence broadcast intents.
- `NotificationActionFlow.kt` -- `sealed interface NotificationActionEvent` (ActionClicked) + `NotificationActionFlow` singleton with `MutableSharedFlow<NotificationActionEvent>`. Decouples notification actions from `LocationEventEmitter` routing.
- `LocationExtensions.kt` shared utility extracting `isMockLocation()` extension function, replacing duplicated implementations across provider files.
- Unit tests for all three SharedFlow singletons (`LocationEventFlow`, `GeofenceEventFlow`, `NotificationActionFlow`) with Turbine.
- Unit tests for `RecoveryWorker` verifying the `isRunning` guard behavior.
- Unit tests for `FusedLocationProvider` and `AndroidLocationProvider` verifying duplicate-callback prevention.
- Test dependencies: `kotlinx-coroutines-test`, `turbine`, and `mockk` for SharedFlow and provider testing.

### Removed

- `androidx.localbroadcastmanager:localbroadcastmanager:1.1.0` dependency from `android/build.gradle`.
- `LocationEventEmitter.createIntentFilter()` method and `@Deprecated` annotation.
- `LocationEventEmitter` `ACTION_*` constants: `ACTION_LOCATION_UPDATE`, `ACTION_LOCATION_ERROR`, `ACTION_LOCATION_WARNING`, `ACTION_NOTIFICATION_ACTION`.
- `LocationEventEmitter` `EXTRA_*` constants: `EXTRA_TRIP_ID`, `EXTRA_LOCATION_DATA`, `EXTRA_ERROR_TYPE`, `EXTRA_ERROR_MESSAGE`, `EXTRA_ACTION_ID`.
- `LocationEventEmitter` `import android.content.IntentFilter`.
- `GeofenceEventEmitter.createIntentFilter()` method and `@Deprecated` annotation.
- `GeofenceEventEmitter.intentToWritableMap()` method (dead code, zero callers after SharedFlow migration).
- `GeofenceEventEmitter` `ACTION_GEOFENCE_TRANSITION` constant.
- `GeofenceEventEmitter` all `EXTRA_*` constants (7 total).
- `GeofenceEventEmitter` `isoFormatter` property.
- `GeofenceEventEmitter` 9 orphaned imports (`IntentFilter`, `Intent`, `Bundle`, `WritableNativeMap`, `Arguments`, `SimpleDateFormat`, `Locale`, `TimeZone`, `Date`).
- Deprecated synchronous `getTrackingState()` dead code.
- Stale "broadcast" terminology in `LocationService.kt` (7 locations), `BackgroundLocationModule.kt` (1 location), `GeofenceManager.kt` (1 location) -- updated to "emit"/"event".
- Interval-based DB polling logic and its associated timer cleanup from `useLocationUpdates`.

### Fixed

- **(Android)** Duplicate location events delivered to JavaScript when `LocationService.onStartCommand()` was called multiple times via recovery paths. Each location update now produces exactly one event. This was a pre-existing bug masked by the old polling mechanism, not a regression. iOS is not affected.
- **(Android)** `FusedLocationProvider` and `AndroidLocationProvider` now call `removeLocationUpdates()` before registering new callbacks/listeners in `requestLocationUpdates()`, preventing callback accumulation (provider-level deduplication).
- **(Android)** `BackgroundLocationModule.onHostResume()` and `RecoveryWorker.doWork()` now check `LocationService.isRunning` before triggering recovery, preventing redundant `onStartCommand()` calls (caller-level guards).
- Kotlin compiler deprecation warning for `Location.isFromMockProvider` in `LocationService.kt` and `LocationEventEmitter.kt`. Both files now use `LocationExtensions.isMockLocation()` which calls `Location.isMock` on API 31+ and falls back to the deprecated property on API 24-30.
- Kotlin compiler deprecation warning for synchronous `storage.getTrackingState()` in `LocationService.onStartCommand()`. Replaced with `runBlocking { storage.getTrackingStateAsync() }` -- safe because this code path only executes on system-initiated service restarts (rare recovery scenario).
- Removed dead `JELLY_BEAN_MR2` API level guard in `LocationEventEmitter.locationToBundle()` (library minSdk is 24, making the guard always true).

## [0.12.0] - 2026-03-28

### BREAKING CHANGES

- **Granular PermissionState**: `PermissionState` restructured from flat `{ hasPermission, status, canRequestAgain }` to nested `{ hasAllPermissions, location: { status, canRequestAgain }, notification: { status } }`. All consumers destructuring the old shape must update.
- **Unified NotificationOptions**: 11 flat `notification*` fields on `TrackingOptions` (`notificationTitle`, `notificationText`, `notificationIcon`, etc.) consolidated into a single `notificationOptions: NotificationOptions` object. The flat fields are removed.
- **iOS notification permission**: `useLocationPermissions` now requests `UNUserNotificationCenter` authorization as step 3 on iOS, making notification permission part of the standard permission flow.

### Added

- iOS notification permission request in `useLocationPermissions` hook (step 3 after WhenInUse and Always authorization)
- `NotificationPermissionStatus` enum (`GRANTED`, `DENIED`, `UNDETERMINED`)
- `LocationPermissionState` type with `status` and `canRequestAgain` fields
- `NotificationPermissionState` type with `status` field
- `NotificationOptions` unified interface for both tracking foreground service and geofencing notifications
- Room Database schema reset to v1 with `fallbackToDestructiveMigration()` -- clean schema with no migration chain (all legacy migrations deleted)

### Changed

- `PermissionState` restructured from flat shape to granular `{ hasAllPermissions, location, notification }` shape
- `TrackingOptions` notification fields (`notificationTitle`, `notificationText`, `notificationIcon`, `notificationLargeIcon`, `notificationColor`, `notificationChannelId`, `notificationChannelName`, `notificationPriority`, `notificationActions`, `notificationSubText`, `notificationShowTimestamp`) consolidated into `notificationOptions: NotificationOptions` object
- Android `requestPermissions()` now returns `true` when location permission is granted even if `POST_NOTIFICATIONS` is denied (notification permission is non-blocking)
- `NotificationOptions` interface is now shared between tracking foreground service and geofence notification configuration

### Fixed

- Android 13+ (API 33+) `POST_NOTIFICATIONS` permission dialog never appearing -- the native `requestNotificationPermission()` was a status-check stub that never triggered the system dialog. `useLocationPermissions` now uses `PermissionsAndroid.request(POST_NOTIFICATIONS)` on API 33+ to properly show the permission popup, falling back to the native module on older SDKs where notification permission is auto-granted.
- `GeofenceNotificationConfig` type mismatch warnings in Kotlin (9 occurrences) -- notification config properties now use correct types
- Gradle syntax deprecation warnings (~18 occurrences) -- updated `build.gradle` to use non-deprecated API patterns

## [0.11.0] - 2026-03-25

### Added

- `configureGeofenceNotifications(options)` -- global notification configuration for geofence transitions
- `getGeofenceNotificationConfig()` -- retrieve current notification configuration
- `NotificationOptions` interface -- unified notification configuration type for the library
- `GEOFENCE_TEMPLATE_VARS` constant -- template variable reference for autocomplete
- Template variable support in notification title and text: `{{identifier}}`, `{{transitionType}}`, `{{latitude}}`, `{{longitude}}`, `{{radius}}`, `{{timestamp}}`, `{{metadata.KEY}}`
- iOS geofence transition notifications via `UNUserNotificationCenter` (previously iOS showed no notifications)
- `notificationOptions` on `UseGeofencingOptions` for hook-based configuration
- `notificationOptions` field on `GeofenceRegion` for per-geofence notification overrides
  - Set to a `NotificationOptions` object to customize notification content for a specific geofence
  - Set to `false` as shorthand for `{ enabled: false }` to suppress notifications for a specific geofence
  - Omit (or set to `undefined`) to inherit the global configuration
- `transitionOverrides` field on `NotificationOptions` for per-transition-type notification customization
  - Supports `ENTER`, `EXIT`, and `DWELL` keys, each accepting a partial `NotificationOptions` object
  - Works at both the per-geofence level and the global level (`configureGeofenceNotifications()`)
- Notification resolution chain: per-geofence transition override -> per-geofence config -> global transition override -> global config -> built-in defaults
- Mixed batch support: `addGeofences()` accepts geofences with different notification configurations in a single call
- Example app: notification presets demo in `GeofencingScreen` with 5 selectable presets (Default, Custom Templates, Per-Transition, Silent, High Priority), live JSON config preview, and per-geofence preset badges
- **Android**: Location heartbeat in `GeofenceManager` -- a lightweight `FusedLocationProviderClient` request (`PRIORITY_BALANCED_POWER_ACCURACY`, 15-min interval, 5-min fastest) that keeps the GPS pipeline active when geofences are registered but `LocationService` is not running. Solves the known Android limitation where `GeofencingClient` is passive and misses transitions on devices with few location-requesting apps. Battery impact: ~2-4%/day. Automatically managed:
  - Starts when geofences are added and tracking is not active
  - Stops when `LocationService` starts (redundant with active tracking)
  - Restarts when `LocationService` stops if geofences remain
  - Stops when all geofences are removed
  - Restored after device boot via `BootCompletedReceiver` -> `restoreGeofences`
- **Android**: `setNotificationResponsiveness(5000)` on `Geofence.Builder` for faster geofence transition notifications (reduced from system default ~5 minutes to 5 seconds)

### Improved

- **Hook reference stability**: All hooks (`useGeofencing`, `useGeofenceEvents`, `useLocationUpdates`, `useBackgroundLocation`, `useLocationTracking`, `useLocationPermissions`) now internalize reference stabilization via `useRef` pattern. Consumers no longer need to wrap options or callbacks with `useMemo`/`useCallback` — inline objects and functions work correctly without causing unnecessary effect re-runs or listener re-subscriptions.
- **Memoized hook return values**: All hooks now return `useMemo`-wrapped objects, preventing unnecessary re-renders in consumer components that rely on referential equality.
- **Polling optimization**: `useLocationUpdates` 5-second status polling now skips `setState` calls when values are unchanged, eliminating periodic unnecessary re-renders.
- **Metadata serialization fix**: `GeofenceRegion.metadata` is no longer double-serialized when passed through `addGeofence()`/`addGeofences()`. Previously, Android would crash (`java.lang.String cannot be converted to JSONObject`) and iOS would silently drop the metadata. Template variables like `{{metadata.fieldName}}` now resolve correctly on both platforms.

### Changed

- (Android): Geofence notification text changed from hardcoded English ("Entered geofence" / "Geofence: {id}") to template-based defaults ("{{transitionType}} zone: {{identifier}}" / "Transition detected"). Customize via `configureGeofenceNotifications()`.
- **Android**: Room Database migration v5 -> v6 -- adds `notificationConfig TEXT` column to the geofence table for persisting per-geofence notification configuration
- **iOS**: Core Data model version v3 -- adds optional `notificationConfig` attribute for per-geofence notification persistence

## [0.10.0] - 2026-03-21

### Added

- **Full iOS Support**: Complete native implementation using Swift and CLLocationManager
  - Background location tracking with `CLLocationManager` and `allowsBackgroundLocationUpdates`
  - Core Data persistence with batched async writes (matches Android Room DB behavior)
  - Two-step permission flow: WhenInUse → Always authorization via `requestAlwaysAuthorization()`
  - Significant location monitoring for crash recovery and app wake-up
  - `RecoveryManager` with stop token pattern and 5 recoveries/hour limit
  - `LocationManagerWrapper` orchestrating CLLocationManager lifecycle
  - `LocationManagerDelegate` handling all delegate callbacks
  - `CoreDataStack` for persistent storage setup and management
  - `TrackingOptions.swift` and `LocationAccuracy.swift` mapping TypeScript options to iOS native values
  - `activityType` support for battery optimization (automotive, fitness, other navigation)
  - `pausesLocationUpdatesAutomatically` for system-managed battery savings

- **Cross-Platform Permission Hooks**: `useLocationPermissions` now works on both platforms
  - iOS uses native `checkLocationPermission()` and `requestLocationPermission()` TurboModule methods
  - New `WHEN_IN_USE` permission status for iOS (maps to `hasPermission = true`)
  - Android continues using `PermissionsAndroid` API as before

- **New TurboModule Methods**:
  - `checkLocationPermission()` - Returns current permission status from native layer
  - `requestLocationPermission()` - Requests location permission through native CLLocationManager (iOS)

- **iOS Warning Events**: Platform-specific warnings via `onLocationWarning`
  - `PERMISSION_REVOKED` - User revoked location permission while tracking
  - `PERMISSION_DOWNGRADED` - User downgraded from Always to WhenInUse

### Changed

- `useLocationPermissions` hook is now fully cross-platform (was Android-only)
- `LocationPermissionStatus` enum now includes `WHEN_IN_USE` value
- Documentation updated across all guides to reflect dual-platform support

### iOS-Specific Behavior

- No foreground notification on iOS; the system shows a blue status bar indicator
- Notification-related `TrackingOptions` fields are silently ignored on iOS
- `activityType` in `TrackingOptions` is iOS-only (ignored on Android)
- Crash recovery uses significant location monitoring instead of WorkManager
- Persistence uses Core Data (SQLite) instead of Room Database
- Distance filter uses `CLLocationManager.distanceFilter` property

### Requirements

- React Native 0.70 or higher
- Android API 24+ (Android 7.0 Nougat)
- iOS 13+ (iPhone and iPad)
- Xcode 15+ (for building iOS)
- Google Play Services Location 21.3.0 (Android)

## [0.9.0] - 2026-03-19

### Added

- 🎨 **Notification Visual Customization** (Phase 1): Core appearance options for the foreground service notification
  - `notificationSmallIcon` (string) - Custom drawable resource name for small icon, with fallback to system default
  - `notificationColor` (string) - Hex color for notification accent color (e.g., "#FF5722")
  - `notificationShowTimestamp` (boolean) - Show/hide timestamp on notification

- 🔄 **Dynamic Notification Updates** (Phase 2): Update notification content while tracking is active
  - New `updateNotification(title, text)` method on the public API and TurboModule spec
  - Updates notification content in-place using `NotificationManager.notify()`
  - Dynamic updates are transient (not persisted to DB, won't survive service restart)

- 🔘 **Notification Action Buttons** (Phase 3): Interactive buttons on the tracking notification
  - New `NotificationAction` interface: `{ id: string; label: string }`
  - New `NotificationActionEvent` interface: `{ tripId: string; actionId: string }`
  - `notificationActions` field in `TrackingOptions` (max 3 actions)
  - New `onNotificationAction` callback in `useLocationUpdates` hook
  - Flow: PendingIntent → NotificationActionReceiver → LocalBroadcast → RCTDeviceEventEmitter → JS
  - JSON serialization workaround for Codegen (typed object arrays not supported)
  - New `NotificationActionReceiver` manifest-registered BroadcastReceiver

- 🖼️ **Extended Notification Customization** (Phase 4): Additional appearance options
  - `notificationLargeIcon` (string) - Drawable resource decoded with BitmapFactory for large icon
  - `notificationSubtext` (string) - Subtext below notification content
  - `notificationChannelId` (string) - Custom notification channel ID (default still "background_location_channel")

- 🎯 **Static Notification Defaults**: Configure default icons and colors without runtime options
  - AndroidManifest `<meta-data>` support (same pattern as Firebase)
    - `com.backgroundlocation.default_notification_icon` — default small icon
    - `com.backgroundlocation.default_notification_large_icon` — default large icon
    - `com.backgroundlocation.default_notification_color` — default accent color
  - Convention-based drawable resolution (`bg_location_notification_icon` in `res/drawable/`)
  - Resolution chain: Runtime → Manifest → Convention → System default
  - Applies to all notification contexts including minimal notification (Android 12+ deadline) and crash recovery
  - New `NotificationDefaults.kt` utility with cached resolution

- 🗄️ **Database Migrations**: Room Database schema versioning v1 → v4
  - Migration v1→v2 (Phase 1): Visual customization fields
  - Migration v2→v3 (Phase 3): Notification action fields
  - Migration v3→v4 (Phase 4): Extended customization fields
  - All new fields persisted in `TrackingStateEntity` for crash recovery

### Changed

- 🔧 **TrackingOptions**: Extended with 6 new notification parameters
  - Added `notificationSmallIcon?: string` for custom small icon drawable
  - Added `notificationColor?: string` for notification accent color
  - Added `notificationShowTimestamp?: boolean` for timestamp visibility
  - Added `notificationLargeIcon?: string` for large icon drawable
  - Added `notificationSubtext?: string` for notification subtext
  - Added `notificationChannelId?: string` for custom channel ID
  - Added `notificationActions?: NotificationAction[]` for action buttons (max 3)

- 🔧 **TurboModule Spec**: Extended with new fields and method
  - Added all new notification fields to the spec
  - Added `updateNotification(title: string, text: string)` method

- 🔧 **LocationService**: Enhanced notification creation
  - Large icon support with `BitmapFactory` drawable decoding
  - Subtext support below notification content
  - Custom notification channel ID support
  - Action buttons with `PendingIntent` for each action
  - In-place notification content updates via `updateNotificationContent()`
  - Bundle serialization for notification actions

- 🔧 **LocationEventBroadcaster**: New notification action broadcasting
  - Added `ACTION_NOTIFICATION_ACTION` constant
  - Added `broadcastNotificationAction()` method

- 🔧 **Hooks**: Extended for new notification features
  - `useBackgroundLocation`: TrackingOptions → TrackingOptionsSpec conversion for new fields
  - `useLocationUpdates`: Added `onNotificationAction` event listener

- 🔧 **LocationService**: Notification icon/color resolution now uses `NotificationDefaults` utility
  - `createMinimalNotification()` respects static defaults instead of hardcoded system icon
  - `createNotification()` uses full resolution chain for icon, large icon, and color
- 🔧 **RecoveryWorker**: Recovery notification now uses `NotificationDefaults` for icon resolution

### Technical Details

**File Changes (TypeScript):**

- `src/types/tracking.ts`: Added `NotificationAction`, `NotificationActionEvent` interfaces, 6 new `TrackingOptions` fields
- `src/types/hooks.ts`: Added `onNotificationAction` callback to hook options
- `src/types/index.ts`: New type exports for `NotificationAction` and `NotificationActionEvent`
- `src/NativeBackgroundLocation.ts`: New spec fields + `updateNotification` method
- `src/index.tsx`: Public API: `updateNotification`, JSON serialization of actions, new type exports
- `src/hooks/useBackgroundLocation.ts`: TrackingOptions → TrackingOptionsSpec conversion for new fields
- `src/hooks/useLocationUpdates.ts`: `onNotificationAction` event listener

**File Changes (Kotlin):**

- `android/src/main/java/com/backgroundlocation/TrackingOptions.kt`: 6 new fields
- `android/src/main/java/com/backgroundlocation/BackgroundLocationModule.kt`: Parse new fields, `handleNotificationAction`, `updateNotification` override
- `android/src/main/java/com/backgroundlocation/LocationService.kt`: `createNotification` updates (largeIcon, subtext, channelId, actions with PendingIntent), `updateNotificationContent`, Bundle serialization
- `android/src/main/java/com/backgroundlocation/LocationEventBroadcaster.kt`: `ACTION_NOTIFICATION_ACTION` + `broadcastNotificationAction`
- `android/src/main/java/com/backgroundlocation/NotificationActionReceiver.kt`: New manifest-registered BroadcastReceiver
- `android/src/main/AndroidManifest.xml`: Register `NotificationActionReceiver`
- `android/src/main/java/com/backgroundlocation/LocationStorage.kt`: Save/restore all new fields
- `android/src/main/java/com/backgroundlocation/database/TrackingStateEntity.kt`: 6 new columns
- `android/src/main/java/com/backgroundlocation/database/LocationDatabase.kt`: Version 1→4
- `android/src/main/java/com/backgroundlocation/database/Migrations.kt`: `MIGRATION_1_2`, `MIGRATION_2_3`, `MIGRATION_3_4`
- `NotificationDefaults.kt` - NEW: Singleton utility for resolving notification icon/color from manifest metadata, convention drawables, and system defaults with caching
- `LocationService.kt` - Refactored icon/color resolution to use NotificationDefaults in createMinimalNotification() and createNotification()
- `RecoveryWorker.kt` - Refactored icon resolution to use NotificationDefaults in createRecoveryNotification()

**File Changes (Tests):**

- `src/__tests__/index.test.ts`: 11 new tests (visual options, updateNotification, actions serialization, extended options)

**Architecture:**

- Four-phase implementation for incremental delivery
- JSON serialization workaround for Codegen limitation with typed object arrays
- PendingIntent-based action flow through manifest-registered BroadcastReceiver
- Transient dynamic updates (not persisted) for performance
- All persistent fields stored in Room DB for crash recovery continuity

### Migration Guide

If upgrading from 0.8.0:

**No Breaking Changes** - All existing code continues to work without modifications. All new fields are optional with defaults preserving existing behavior.

**New Features Available:**

```typescript
// Notification visual customization
await BackgroundLocation.startTracking('trip-123', {
  notificationSmallIcon: 'ic_delivery',
  notificationColor: '#FF5722',
  notificationShowTimestamp: true,
  notificationLargeIcon: 'ic_large_logo',
  notificationSubtext: '2.5km remaining',
  notificationChannelId: 'delivery_tracking',
  notificationActions: [
    { id: 'stop', label: 'Stop' },
    { id: 'pause', label: 'Pause' },
  ],
});

// Dynamic notification update
await BackgroundLocation.updateNotification(
  'Delivery #1234',
  'Arriving in 5 minutes'
);

// Listen for action button presses
useLocationUpdates({
  onNotificationAction: (event) => {
    if (event.actionId === 'stop') stopTracking();
  },
});

// Or configure defaults statically in AndroidManifest.xml (no runtime code needed):
// <meta-data android:name="com.backgroundlocation.default_notification_icon"
//            android:resource="@drawable/ic_notification" />
```

### Requirements

- React Native 0.70 or higher
- Android API 24+ (Android 7.0 Nougat)
- Google Play Services Location 21.3.0
- Kotlin 2.0.21
- Room Database v4 schema

## [0.8.0] - 2025-12-22

### Added

- 📏 **Distance Filter**: Minimum distance between location updates (Android)
  - `distanceFilter` option in `TrackingOptions` (in meters)
  - Uses `setMinUpdateDistanceMeters()` for FusedLocationProvider
  - Uses `minDistance` parameter for AndroidLocationProvider
  - Default: 0 (no distance filter - all updates delivered)

- ⏱️ **Callback Throttling**: Control callback execution frequency
  - `onUpdateInterval` option in `TrackingOptions` and `UseLocationUpdatesOptions`
  - Throttles `onLocationUpdate` callback to execute at minimum intervals (e.g., every 30 seconds)
  - Locations are still collected and stored at `updateInterval` rate
  - Callback fires on the first location that arrives after the interval has elapsed
  - Ideal for periodic server sync without overwhelming network requests

- 🔄 **startTracking Overload**: Cleaner API for options-only calls
  - `startTracking(options?: TrackingOptions)` - new signature
  - `startTracking(tripId?: string, options?: TrackingOptions)` - backward compatible
  - Automatically detects if first argument is options object or tripId

### Changed

- 🔧 **LocationProvider Interface**: Added `distanceFilter` parameter
  - Updated `requestLocationUpdates()` signature in all providers
  - Both FusedLocationProvider and AndroidLocationProvider support distance filtering

- 📱 **TrackingOptions**: Extended with new parameters
  - Added `distanceFilter?: number` for Android distance filtering
  - Added `onUpdateInterval?: number` for callback throttling

### Technical Details

**File Changes:**

- `android/src/main/java/com/backgroundlocation/TrackingOptions.kt`: Added distanceFilter
- `android/src/main/java/com/backgroundlocation/provider/LocationProvider.kt`: Updated interface
- `android/src/main/java/com/backgroundlocation/provider/FusedLocationProvider.kt`: Distance filter support
- `android/src/main/java/com/backgroundlocation/provider/AndroidLocationProvider.kt`: Distance filter support
- `android/src/main/java/com/backgroundlocation/LocationService.kt`: Pass distanceFilter to providers
- `android/src/main/java/com/backgroundlocation/BackgroundLocationModule.kt`: Parse distanceFilter option
- `src/types/tracking.ts`: Added distanceFilter and onUpdateInterval types
- `src/types/hooks.ts`: Added onUpdateInterval to UseLocationUpdatesOptions
- `src/hooks/useLocationUpdates.ts`: Implemented callback throttling
- `src/index.tsx`: Added startTracking overload with distanceFilter support
- `src/NativeBackgroundLocation.ts`: Added distanceFilter to TurboModule spec

### Migration Guide

If upgrading from 0.7.0:

**No Breaking Changes** - All existing code continues to work without modifications.

**New Features Available:**

```typescript
// Distance filter - only update if moved 50+ meters
await BackgroundLocation.startTracking('my-trip', {
  distanceFilter: 50,
  updateInterval: 5000,
});

// Cleaner API - no need to pass undefined for tripId
await BackgroundLocation.startTracking({
  distanceFilter: 100,
  notificationTitle: 'Tracking',
});

// Callback throttling - callback executes every ~30 seconds
// Locations are still collected at updateInterval rate, but onLocationUpdate
// fires only when 30+ seconds have passed since the last callback execution
useLocationUpdates({
  onLocationUpdate: (location) => syncToServer(location),
  onUpdateInterval: 30000, // minimum 30 seconds between callback executions
});
```

### Requirements

- React Native 0.70 or higher
- Android API 24+ (Android 7.0 Nougat)
- Google Play Services Location 21.3.0
- Kotlin 2.0.21

## [0.7.0] - 2025-12-20

### Added

- 🤖 **Android 14/15 Compliance**: Full compatibility with latest Android versions
  - `FOREGROUND_SERVICE_TYPE_LOCATION` declaration for Android 14+ (API 34)
  - `onTimeout()` callback handling for Android 15+ (~6 hour service limit)
  - Auto-restart service with saved state when timeout reached
  - `onTaskRemoved()` handling for app swipe from recents

- ⚠️ **Warning Event System**: New event types for service lifecycle
  - `LocationWarningEvent` type for warning notifications
  - `LocationWarningType` enum: `SERVICE_TIMEOUT`, `TASK_REMOVED`, `LOCATION_UNAVAILABLE`
  - `onLocationWarning` callback in `useLocationUpdates` hook
  - `lastWarning` state in hook results

- 🏗️ **Provider Abstraction Layer**: Extensible location provider system
  - `LocationProvider` interface for location updates
  - `FusedLocationProvider` - Google Play Services implementation
  - `AndroidLocationProvider` - Fallback for devices without Play Services
  - `LocationProviderFactory` for automatic provider selection
  - `LocationProcessor` interface for filtering and processing

- 📚 **Production Documentation**: Comprehensive production guides
  - `docs/production/BATTERY_OPTIMIZATION.md` - Battery efficiency guide
  - `docs/production/CRASH_RECOVERY.md` - Recovery mechanisms documentation
  - `docs/production/GOOGLE_PLAY_COMPLIANCE.md` - Play Store requirements

- 🗄️ **Database Migrations**: Room Database schema versioning
  - Version 2 schema with migrations support
  - Automatic migration from version 1 to 2

### Changed

- 🔧 **LocationService**: Major architectural improvements
  - Immediate `startForeground()` call within 5-10 second Android requirement
  - Enhanced restart handling with crash loop protection
  - Improved notification channel management

- 🔧 **BackgroundLocationModule**: Enhanced event broadcasting
  - Uses `LocationEventBroadcaster` for IPC via LocalBroadcastManager
  - Better separation of concerns for event handling

- 📱 **Example App**: Updated for Android 15 compatibility
  - Updated AndroidManifest.xml with proper service declarations
  - Foreground service type declarations

### Requirements

- React Native 0.70 or higher
- Android API 24+ (Android 7.0 Nougat)
- Google Play Services Location 21.3.0
- Kotlin 2.0.21
- Supports Android 15 (API 35, targetSDK 36)

## [0.6.0] - 2025-11-16

### Added

- 🔄 **Crash Recovery & Data Persistence**: Robust recovery system for tracking sessions
  - Automatic tracking session recovery after app crash or restart
  - Persistent storage of `TrackingOptions` for complete state restoration
  - Service auto-recovery using `START_STICKY` for system-initiated restarts
  - Graceful handling of permission revocations during recovery
  - Automatic cleanup of corrupted state to prevent recovery loops
  - Complete recovery documentation and testing guide
  - Recovery works across app crashes, system process termination, and device reboots

- 🗄️ **Room Database Integration**: Modern persistence layer
  - Room Database 2.6.1 with KSP for all data persistence
  - Location data stored with SQLite backend and indexed queries
  - Tracking state stored in single-row table for efficiency
  - Better performance and scalability for large datasets
  - Thread-safe coroutine-based operations
  - No JSON parsing or serialization overhead

- 📚 **Comprehensive Documentation**:
  - Complete crash recovery architecture guide in `docs/development/CRASH_RECOVERY.md`
  - Manual testing guide with 8 detailed scenarios in `docs/development/TEST_RECOVERY.md`
  - Technical implementation documentation in `docs/development/IMPLEMENTATION_RECOVERY.md`
  - Performance metrics and best practices
  - Troubleshooting guide for common recovery scenarios

### Changed

- 🔧 **LocationStorage**: Complete refactoring to use Room Database exclusively
  - Maintains same public API for backward compatibility
  - All data stored in SQLite via Room (locations and tracking state)
  - `saveTrackingState()` now accepts optional `TrackingOptions` parameter
  - `getTrackingState()` returns `TrackingState` with stored options
  - Automatic cleanup of options when tracking stops
  - Asynchronous operations with coroutines for better performance
  - Zero JSON parsing or serialization

- 🔧 **BackgroundLocationModule**: Enhanced initialization with recovery
  - Added `recoverTrackingSession()` called during module init
  - Validates permissions before attempting recovery
  - Restarts LocationService with saved tripId and options
  - Handles recovery failures gracefully with state cleanup

- 🔧 **LocationService**: Improved service restart capability
  - Enhanced `onStartCommand()` to handle null intent (system restart)
  - Automatic recovery of tripId and options from storage
  - Already uses `START_STICKY` for automatic system restart
  - Graceful degradation when recovery data unavailable

### Technical Details

**Architecture Changes:**

- New persistence layer using Room Database exclusively
- Room Database handles all data with SQLite backend and indexed queries
- Locations stored in `locations` table with tripId index
- Tracking state stored in single-row `tracking_state` table
- Thread-safe operations using Kotlin Coroutines
- TrackingState data class now includes `options: TrackingOptions?`
- Module initialization triggers automatic recovery check
- Service can self-recover from storage when restarted by system

**Recovery Flow:**

1. App crashes or is killed by system
2. User reopens app (or system restarts service via START_STICKY)
3. `BackgroundLocationModule.init()` calls `recoverTrackingSession()`
4. Checks for active tracking state in Room Database
5. Validates location permissions still granted
6. Restarts `LocationService` with saved tripId and TrackingOptions
7. Tracking continues seamlessly from previous state

**Error Handling:**

- Permission revocation during recovery clears tracking state
- Corrupted recovery data triggers automatic cleanup
- Best-effort recovery with graceful fallback to clean state

**File Changes:**

- `android/build.gradle`: Added Room 2.6.1 with KSP dependencies
- `android/src/main/java/com/backgroundlocation/database/LocationEntity.kt`: Room entity for locations (new)
- `android/src/main/java/com/backgroundlocation/database/LocationDao.kt`: DAO for location operations (new)
- `android/src/main/java/com/backgroundlocation/database/TrackingStateEntity.kt`: Room entity for tracking state (new)
- `android/src/main/java/com/backgroundlocation/database/TrackingStateDao.kt`: DAO for tracking state operations (new)
- `android/src/main/java/com/backgroundlocation/database/LocationDatabase.kt`: Room database singleton with both tables (new)
- `android/src/main/java/com/backgroundlocation/LocationStorage.kt`: Refactored to use Room exclusively
- `android/src/main/java/com/backgroundlocation/BackgroundLocationModule.kt`: Added recovery logic
- `android/src/main/java/com/backgroundlocation/LocationService.kt`: Improved restart handling
- `docs/development/CRASH_RECOVERY.md`: Complete recovery documentation (new)
- `docs/development/TEST_RECOVERY.md`: Manual testing guide (new)
- `docs/development/IMPLEMENTATION_RECOVERY.md`: Technical implementation details (new)

### Migration Guide

If upgrading from 0.5.0:

**No Breaking Changes** - All existing code continues to work without modifications.

**Important Note:**

- Previous versions stored data in memory only
- After update, any in-progress tracking sessions will need to be restarted
- This is expected behavior and not a bug

**New Features Available:**

```typescript
// Everything continues to work as before
const { startTracking, stopTracking, getLocations } = useBackgroundLocation();

// Crash recovery is now automatic
await startTracking('my-trip', {
  updateInterval: 5000,
  accuracy: LocationAccuracy.HIGH_ACCURACY,
});

// If app crashes and restarts, tracking resumes automatically
// All locations are now persisted to database
```

**Performance Improvements:**

- Better performance with large datasets (1000+ location points)
- Faster queries with indexed Room Database
- Reduced memory usage with coroutine-based operations
- No JSON parsing overhead - direct SQLite storage

**Best Practices:**

- Crash recovery is automatic - no configuration needed
- Data is now persisted to SQLite database
- Use `clearTrip()` to remove old trip data when no longer needed

### Requirements

- React Native 0.70 or higher
- Android API 24+ (Android 7.0 Nougat)
- Google Play Services Location 21.3.0
- Kotlin 2.0.21
- KSP (Kotlin Symbol Processing) for Room code generation

## [0.5.0] - 2025-11-14

### Added

- 📍 **Extended Location Properties**: Full support for all location data from play-services-location:21.3.0
  - `accuracy` - Horizontal accuracy in meters
  - `altitude` - Altitude in meters above sea level
  - `speed` - Speed in meters per second
  - `bearing` - Bearing in degrees (0-360)
  - `verticalAccuracyMeters` - Vertical accuracy in meters (Android API 26+)
  - `speedAccuracyMetersPerSecond` - Speed accuracy in meters per second (Android API 26+)
  - `bearingAccuracyDegrees` - Bearing accuracy in degrees (Android API 26+)
  - `elapsedRealtimeNanos` - Elapsed realtime in nanoseconds since system boot
  - `provider` - Location provider (gps, network, passive, etc.)
  - `isFromMockProvider` - Whether the location is from a mock provider (Android API 18+)
  - All properties are optional and only included when available from the location provider

- 🛠️ **Utility Functions**: New utility module for object manipulation
  - `extractDefinedProperties()` - Generic function to extract all defined properties from objects
  - Located in `src/utils/objectUtils.ts` for reusability across the codebase
  - Automatically handles optional properties without manual field listing

- 📱 **Enhanced Example App**: Updated example app to demonstrate extended location properties
  - Displays all available location properties in real-time
  - Shows formatted values (speed in km/h, elapsed time in ms, etc.)
  - Visual separation between required and optional properties
  - Demonstrates proper usage of extended location data

### Changed

- 🔧 **TypeScript Interfaces**: Extended `Coords` and `LocationUpdateEvent` interfaces
  - Added 10 new optional properties with full JSDoc documentation
  - Maintains backward compatibility (all new fields are optional)
  - Type-safe access to all location data from play-services-location API

- 🔄 **Hook Implementation**: Enhanced `useLocationUpdates` hook
  - Automatically extracts and includes all available location properties
  - Uses generic utility function for property extraction
  - No manual field mapping required for future property additions

- 📦 **Native Android Module**: Extended LocationService and LocationStorage
  - `LocationService.handleLocation()` now extracts all available location data
  - `LocationService.sendLocationUpdateEvent()` includes all properties in events
  - `LocationStorage.saveLocation()` stores all available properties
  - `LocationStorage.getLocations()` returns all stored properties
  - Proper handling of API-level specific properties (Android 18+, 26+)

### Technical Details

**File Changes:**

- `android/src/main/java/com/backgroundlocation/LocationService.kt`: Extended to extract and emit all location properties
- `android/src/main/java/com/backgroundlocation/LocationStorage.kt`: Extended to save and retrieve all location properties
- `src/types/tracking.ts`: Added optional properties to `Coords` and `LocationUpdateEvent` interfaces
- `src/hooks/useLocationUpdates.ts`: Enhanced to map all properties using `extractDefinedProperties`
- `src/utils/objectUtils.ts`: New utility module for generic property extraction
- `example/src/App.tsx`: Updated to display all location properties
- `example/src/styles.ts`: Added styles for additional properties display

**Architecture:**

- Generic property extraction eliminates manual field mapping
- Future-proof design automatically includes new properties
- Type-safe access to all location data
- Backward compatible (existing code continues to work)
- Proper handling of optional and API-level specific properties

### Migration Guide

If upgrading from 0.4.0:

**No Breaking Changes** - All existing code continues to work without modifications.

**New Features Available:**

```typescript
// Existing code still works
const { locations } = useLocationUpdates();
locations.forEach((location) => {
  console.log(location.latitude);
  console.log(location.longitude);
  console.log(location.timestamp);
});

// New properties are now available (when provided by location provider)
locations.forEach((location) => {
  if (location.accuracy !== undefined) {
    console.log(`Accuracy: ${location.accuracy} meters`);
  }
  if (location.speed !== undefined) {
    console.log(`Speed: ${location.speed} m/s`);
  }
  if (location.altitude !== undefined) {
    console.log(`Altitude: ${location.altitude} meters`);
  }
  // ... and more properties
});
```

**Best Practices:**

- Always check for `undefined` before using optional properties
- Properties may not be available on all devices or Android versions
- Some properties require specific Android API levels (18+, 26+)

## [0.4.0] - 2025-11-05

### Added

- ⚙️ **Configurable Tracking Options**: Full customization of location tracking parameters
  - `TrackingOptions` interface for comprehensive configuration
  - Customizable update intervals (`updateInterval`, `fastestInterval`, `maxWaitTime`)
  - Location accuracy levels (`LocationAccuracy` enum)
  - Notification customization (`notificationTitle`, `notificationText`, `notificationChannelName`, `notificationPriority`)
  - `waitForAccurateLocation` option for precise GPS tracking
  - Support for configuration options in `startTracking()` method and `useBackgroundLocation` hook

- 📊 **Location Accuracy Enums**: Type-safe location accuracy levels
  - `LocationAccuracy.HIGH_ACCURACY` - Highest accuracy using GPS and sensors
  - `LocationAccuracy.BALANCED_POWER_ACCURACY` - Balanced accuracy and power consumption
  - `LocationAccuracy.LOW_POWER` - Low power consumption using network-based location
  - `LocationAccuracy.NO_POWER` - No power consumption, passive updates
  - `LocationAccuracy.PASSIVE` - Receives location updates from other apps

- 🔔 **Notification Priority Enums**: Type-safe notification priority levels
  - `NotificationPriority.LOW` - Low priority (default)
  - `NotificationPriority.DEFAULT` - Default priority
  - `NotificationPriority.HIGH` - High priority
  - `NotificationPriority.MAX` - Maximum priority

- 🗑️ **Clear Locations Method**: Added `clearLocations()` method to `useLocationUpdates` hook
  - Allows clearing all locations for the current trip
  - Prevents immediate reloading of data after clear operation
  - Works seamlessly with auto-update functionality

- 📱 **Configuration Presets**: Example app includes predefined configuration presets
  - **High Accuracy**: Optimized for navigation (2s interval, GPS)
  - **Balanced**: Good balance between accuracy and battery (10s interval)
  - **Low Power**: Optimized for battery efficiency (30s interval, network-based)
  - **Default**: Standard configuration (5s interval)

- 🔋 **Battery Optimization**: Built-in battery efficiency features
  - Configurable accuracy levels (`LOW_POWER`, `BALANCED_POWER_ACCURACY`) for reduced battery consumption
  - Adjustable update intervals (`updateInterval`, `fastestInterval`, `maxWaitTime`) to minimize location requests
  - Smart location updates that only request when necessary
  - Foreground service optimization for efficient background operation
  - Configuration presets for common battery-conscious use cases

### Changed

- 🔧 **API Enhancement**: `startTracking()` now accepts optional `TrackingOptions` parameter
  - `startTracking(tripId?: string, options?: TrackingOptions): Promise<string>`
  - Backwards compatible with existing code (options are optional)
  - Default values applied when options not provided

- 📚 **Documentation Updates**: Comprehensive documentation for new features
  - Updated README.md with configuration examples and enums documentation
  - Enhanced hooks.md with TrackingOptions examples
  - Updated QUICKSTART.md with configuration examples
  - Added configuration presets documentation

### Fixed

- 🐛 Fixed inline styles warnings in RouteMap component
- 🐛 Fixed enum export/import issues for proper TypeScript support
- 🐛 Improved type safety for TrackingOptions across the codebase

## [0.3.0] - 2025-01-26

### Added

- 🎯 **Real-time Location Updates**: New `useLocationUpdates` hook for automatic location watching
  - Real-time event-driven location updates via native events
  - Automatic subscription to `onLocationUpdate` events from Android background service
  - Access to last location received in real-time
  - Optional filtering by specific tripId
  - Callback support for each new location
  - Automatic loading of existing locations on mount
  - Complete TypeScript support with full type definitions
  - Automatic cleanup of event listeners on unmount
  - Graceful handling when native module unavailable

- 📡 **Android Event System**: Native event emission infrastructure
  - LocationService emits `onLocationUpdate` events via DeviceEventManagerModule
  - Events sent whenever new GPS location is collected
  - Non-blocking async event emission
  - Context-aware event system with React Native bridge

- 📚 **Enhanced Documentation**:
  - Complete real-time updates guide in `docs/getting-started/REAL_TIME_UPDATES.md`
  - Usage examples demonstrating manual vs automatic modes
  - Best practices for combining hooks
  - FAQ section with common questions
  - Updated example app with toggle for manual/automatic modes

- 🎨 **Improved Example App**:
  - Added toggle switch to demonstrate manual vs automatic update modes
  - Real-time visualization of last location
  - Visual indicators for active mode
  - Conditional UI elements based on update mode

### Changed

- 📦 **Version Bump**: Updated to 0.3.0 following semantic versioning (minor release for new features)
- 🔄 **Event System**: Android LocationService now emits native events for real-time updates
- 📱 **Module Integration**: BackgroundLocationModule now provides ReactContext to LocationService

### Technical Details

**File Changes:**

- `android/src/main/java/com/backgroundlocation/LocationService.kt`: Added event emission
- `android/src/main/java/com/backgroundlocation/BackgroundLocationModule.kt`: Added context setup
- `src/hooks/useLocationUpdates.ts`: New hook for real-time updates
- `src/types.ts`: Added `LocationUpdateEvent`, `UseLocationUpdatesOptions`, `UseLocationUpdatesResult`
- `src/hooks/index.ts`: Exported new hook and types
- `src/index.tsx`: Exported new hook and types
- `example/src/App.tsx`: Enhanced with toggle demonstration

**Architecture:**

- Event-driven updates (no polling required)
- Non-blocking event emission
- Automatic subscription/unsubscription
- Memory efficient with minimal overhead
- Compatible with existing imperative API

### Migration Guide

If upgrading from 0.2.0:

**No Breaking Changes** - All existing APIs remain fully supported.

**New Feature - Real-time Updates:**

```typescript
// Option 1: Manual refresh (existing)
import { useBackgroundLocation } from '@gabriel-sisjr/react-native-background-location';
const { locations, refreshLocations } = useBackgroundLocation();
// ... call refreshLocations() periodically

// Option 2: Automatic updates (NEW)
import { useLocationUpdates } from '@gabriel-sisjr/react-native-background-location';
const { locations } = useLocationUpdates();
// ... locations update automatically in real-time

// Option 3: Combine both (recommended)
const control = useBackgroundLocation(); // For start/stop
const updates = useLocationUpdates(); // For real-time data
```

### Requirements

- React Native 0.70 or higher
- Android API 21+ (Android 5.0 Lollipop)
- Google Play Services Location 21.3.0

### Known Limitations

- iOS event emitters not yet implemented (iOS support planned)
- Events only processed when app is in foreground
- Real-time updates currently Android-only

## [0.2.0] - 2025-10-26

### Added

- ⚛️ **React Hooks API**: Production-ready hooks for easier integration and better DX
  - `useBackgroundLocation`: Full-featured hook for managing background location tracking with auto-start, callbacks, and comprehensive error handling
  - `useLocationTracking`: Lightweight hook for monitoring tracking status with real-time updates
  - `useLocationPermissions`: Complete permission management hook for Android (including Android 10+ background location permissions)
  - Full TypeScript support with detailed type definitions
  - Automatic cleanup on unmount
  - React best practices with proper dependency management

- 🤖 **Automated CI/CD Pipeline**: Complete GitHub Actions workflow automation
  - **CI Workflow**: Validates code quality on every PR (lint, typecheck, unit tests, Android/iOS builds)
  - **Publish Workflow**: Automated production releases from `main` branch to npm
  - **Pre-release Workflow**: Automated beta releases from `develop` branch (tagged as `@beta`)
  - Semantic versioning support with automatic version detection
  - Supply chain security with npm provenance
  - Automated GitHub Releases with generated release notes
  - Branch protection and required status checks

- 🧪 **Comprehensive Test Suite**: Achieved 98.91% code coverage
  - 62 tests for `useBackgroundLocation` hook covering all scenarios
  - 25 tests for `useLocationTracking` hook with edge cases
  - 9 tests for `useLocationPermissions` hook
  - Integration tests for main module exports
  - Total: 96 passing tests across 4 test suites
  - Platform-specific behavior tests (Android/iOS)

- 📚 **Enhanced Documentation**:
  - Complete React Hooks guide in `docs/getting-started/hooks.md`
  - Comprehensive CI/CD guide in `docs/development/CICD.md`
  - Testing guide in `docs/development/TESTING.md`
  - Updated documentation structure with clear navigation
  - Consolidated documentation following project conventions

### Changed

- 📦 **Version Bump**: Updated to 0.2.0 following semantic versioning (minor release for new features)
- 🔧 **Test Infrastructure**:
  - Fixed TypeScript errors with `Platform.Version` mocks using `Object.defineProperty`
  - Improved test setup with minimal mocks for better reliability
  - Enhanced error handling tests for all hooks
- 📝 **Documentation Structure**: Reorganized CI/CD docs into `docs/development/` for consistency
- 🌍 **Documentation Language**: Consolidated to English-only for multilingual team

### Fixed

- 🐛 TypeScript read-only property errors in test files
- 🐛 ESLint warnings in test configurations
- 🐛 Test coverage configuration for proper threshold handling

### Migration Guide

If upgrading from 0.1.0:

**No Breaking Changes** - All existing imperative APIs remain unchanged and fully supported.

**New Recommended Approach** - Use hooks for new code:

```typescript
// Old (imperative) -- NOTE: the default-export form shown in the original
// 0.2.0 release notes was later removed in the 0.14.0 entry above.
// Use named imports instead.
import { startTracking } from '@gabriel-sisjr/react-native-background-location';
await startTracking('trip-123');

// New (recommended)
import { useBackgroundLocation } from '@gabriel-sisjr/react-native-background-location';
const { startTracking } = useBackgroundLocation({
  onLocationUpdate: (location) => console.log(location),
});
```

### Branch Strategy

Starting with 0.2.0, the project follows a two-branch strategy:

- **`main`**: Production-ready releases (stable versions)
- **`develop`**: Latest development code (beta releases available via `npm install @gabriel-sisjr/react-native-background-location@beta`)

## [0.1.0] - 2025-10-26

### Added

- ✨ Initial release of @gabriel-sisjr/react-native-background-location
- 🚀 Background location tracking using TurboModules (New Architecture)
- 📱 Full Android support with Kotlin implementation
- 🔐 Session-based tracking with trip IDs
- 💾 Persistent location storage using SharedPreferences
- 🔔 Foreground service with notification for reliable background tracking
- 📍 High-accuracy location updates (configurable intervals)
- 🎯 Complete TypeScript API with full type definitions
- 📚 Comprehensive documentation and usage examples
- 🧪 Functional example app demonstrating all features
- 🛡️ Permission checking and error handling
- 🔄 Idempotent API operations

### API Methods

- `startTracking(tripId?: string): Promise<string>` - Start location tracking
- `stopTracking(): Promise<void>` - Stop location tracking
- `isTracking(): Promise<TrackingStatus>` - Check tracking status
- `getLocations(tripId: string): Promise<Coords[]>` - Retrieve locations
- `clearTrip(tripId: string): Promise<void>` - Clear trip data

### Features

- **Background Tracking**: Continues collecting location when app is minimized
- **Foreground Service**: Uses Android foreground service for reliability
- **Auto Trip ID**: Generates UUID if trip ID not provided
- **Persistent Storage**: Locations survive app restarts
- **Permission Management**: Checks for all required permissions
- **Graceful Fallbacks**: Safe behavior when native module unavailable
- **TypeScript First**: Full type safety and IntelliSense support

### Requirements

- React Native 0.70 or higher
- Android API 21+ (Android 5.0 Lollipop)
- Google Play Services Location 21.3.0

### Known Limitations

- iOS support not yet implemented (Android only)
- Location update intervals are not yet configurable
- No event emitters for real-time location updates
- Storage limited to SharedPreferences (consider SQLite for large datasets)

[0.15.1]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.15.1
[0.15.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.15.0
[0.14.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.14.0
[0.13.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.13.0
[0.12.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.12.0
[0.11.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.11.0
[0.10.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.10.0
[0.9.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.9.0
[0.8.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.8.0
[0.7.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.7.0
[0.6.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.6.0
[0.5.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.5.0
[0.4.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.4.0
[0.3.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.3.0
[0.2.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.2.0
[0.1.0]: https://github.com/gabriel-sisjr/react-native-background-location/releases/tag/v0.1.0
