# Breaking Changes

## 1.2.0 (2026-11-29) - React Native 0.77 floor, Android toolchain, Expo config plugin, motion activity

> **Upgrade path:** v1.0.x --> v1.2.0
>
> `1.1.0` was only published as the `1.1.0-rc` pre-release (`beta` dist-tag) and never as a final release. Its content, the Expo config plugin, ships in `1.2.0` and is additive (see [Expo config plugin (additive)](#expo-config-plugin-additive) below).

Three changes can break a build. The TurboModule Codegen spec, the native event names and the existing runtime behaviour are unchanged, and motion activity is off by default.

### 1. `react-native` peer range is now `>=0.77.0`

The range was `>=0.73.0`. Projects on React Native 0.76 or older get a peer-dependency warning or error on install, and their Android build stops at configuration:

```text
[BackgroundLocation] No known KSP release for Kotlin Gradle plugin 1.9.24 (AGP 8.7.2). Set `kspVersion` in the root build.gradle (...) or `BackgroundLocation_kspVersion=<version>` in gradle.properties.
```

**Why:** in practice the range catches up with what already did not build. The old floor has not built on Android since `0.6.0` because of the library's KSP pin, and the Android sources need React Native 0.76 or newer (`BaseReactPackage`, and `Service.onTimeout(Int, Int)`, which needs `compileSdk` 35). Room 2.8 needs Kotlin 2.0 (next item), and React Native 0.77 is the first release whose template uses Kotlin 2.0 (2.0.21). Setting `kspVersion` does not help below Kotlin 2.0.

**Migration:** upgrade React Native to 0.77 or newer, or stay on `1.0.x`.

### 2. (Android) Room 2.8 requires Kotlin 2.0

The library moves from Room 2.6.1 to 2.8.5 (Room 2.6.1 cannot run under KSP2, which Kotlin 2.1.21 and newer require) and no longer pins AGP, the Kotlin Gradle plugin or KSP: it uses the app's AGP and Kotlin and selects a KSP version for the loaded Kotlin Gradle plugin. Kotlin 2.0.0 or newer is required, and Kotlin 2.3 or newer needs AGP 8.12 or newer (KSP 2.3). The database moves from schema version 1 to 2 through an additive migration (`MIGRATION_1_2`), so stored data is kept (see [Not breaking, but visible](#not-breaking-but-visible)); the destructive fallback (`fallbackToDestructiveMigration(dropAllTables = false)`) now applies only to downgrades and unknown versions.

**Migration:** apps on the React Native or Expo templates need no change. Remove any workaround added for `1.0.x` that forced a KSP or Room version for this library (a `resolutionStrategy`, a patched `android/build.gradle`). When the build stops with a `[BackgroundLocation]` KSP message, because your Kotlin Gradle plugin is newer than the library's table, set the KSP release built for it in `android/gradle.properties`:

```properties
# android/gradle.properties: read only by this library.
# The KSP release for your Kotlin Gradle plugin (2.3.x for Kotlin 2.2+ with AGP 8.12+).
BackgroundLocation_kspVersion=2.3.14
```

or, for every library that reads it (Expo modules do), in the root `android/build.gradle`:

```groovy
buildscript {
  ext {
    kspVersion = "2.3.14"
  }
}
```

With AGP 9 built-in Kotlin only KSP 2.3.0 or newer works. When the root build already loads a KSP plugin, the library uses that one and ignores both settings. See [Compatibility](https://gabriel-sisjr.github.io/react-native-background-location/docs/getting-started/installation#compatibility) and [Troubleshooting](https://gabriel-sisjr.github.io/react-native-background-location/docs/troubleshooting#android-build-fails-with-a-backgroundlocation-ksp-error).

### 3. `LocationWarningType` widened from 3 to 11 members

The union gains the four warnings iOS already emitted (`LOCATION_UPDATES_PAUSED`, `LOCATION_UPDATES_RESUMED`, `PERMISSION_REVOKED`, `PERMISSION_DOWNGRADED`) and the four motion warnings (`MOTION_LOCATION_REDUCED`, `MOTION_LOCATION_RESTORED`, `MOTION_ACTIVITY_UNAVAILABLE`, `MOTION_PERMISSION_NOT_GRANTED`). Runtime behaviour of the existing warnings is unchanged, but code that switches exhaustively over the union (for example with a `never` check) stops compiling.

**Migration:** handle the new members or add a `default` branch. More members may be added in minor releases.

```typescript
// Before: fails to compile with 1.2.0
switch (warning.type) {
  case 'SERVICE_TIMEOUT':
  case 'TASK_REMOVED':
  case 'LOCATION_UNAVAILABLE':
    report(warning);
    break;
  default: {
    const unreachable: never = warning.type;
    throw new Error(unreachable);
  }
}

// After
switch (warning.type) {
  case 'SERVICE_TIMEOUT':
  case 'TASK_REMOVED':
  case 'LOCATION_UNAVAILABLE':
    report(warning);
    break;
  default:
    console.log(`[${warning.type}] ${warning.message}`);
}
```

### Not breaking, but visible

- **(Android) Room schema export.** App builds no longer write Room schema JSON into `node_modules/@gabriel-sisjr/react-native-background-location/android/schemas`; KSP writes it into the library module's build directory. Only the library's own development builds (`BackgroundLocation_exportRoomSchemas=true`) export into `android/schemas`.
- **(Android) Room database version 2.** The upgrade from version 1 is an additive migration that keeps every row; it runs the first time the database opens after the upgrade.
- **Motion activity** is opt-in (`TrackingOptions.motionActivity`). Without it the library behaves as `1.0.x`. On iOS the pod gains the motion source files in every build, with CoreMotion compiled in only behind the Podfile flag.

### Expo config plugin (additive)

First published in `1.1.0-rc`. The public TypeScript API, the TurboModule Codegen spec, the native event names and the Android/iOS runtime code did not change for it, so **bare React Native apps need no code changes**. Expo projects get a config plugin (minimum Expo SDK 54) and do not need to change any JavaScript import.

What changed in the package metadata, and when it could matter for a bare project:

- **New optional peer dependency `expo`** (range `*`, marked optional in `peerDependenciesMeta`). It has no install-time effect: projects without the `expo` package are not affected, and a bare project that already has an `expo` release installed (for example through Expo Modules) gets no peer-dependency conflict or warning, whichever Expo SDK it is on. The peer exists so that the Expo config plugin, which imports its helpers from `expo/config-plugins`, resolves against the Expo SDK of the app. No earlier release declared an `expo` or `@expo/config-plugins` peer.
- **New `exports` entries.** `./app.plugin` (with types) and `./app.plugin.js` were added next to the existing `.` and `./package.json`. Nothing that resolved before resolves differently now. `app.plugin.js` and `plugin/build/` are loaded by Expo's tooling when it evaluates your app config (prebuild, `expo config`, EAS); Metro and your app bundle never import them.
- **`react-native.config.js` is still not shipped.** The `files` list in `package.json` has always named `react-native.config.js`, but no release of this package has ever contained that file, and this release does not add it either. Autolinking works from the package layout exactly as before.
- **iOS privacy manifest.** `ios/PrivacyInfo.xcprivacy` now declares `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` (the library stores its stop token, recovery counters and geofence notification settings in `UserDefaults`). The previous manifest listed no accessed API types. If you maintain a hand-written aggregate privacy manifest or an App Store privacy report that mirrors the library's manifest, add the new entry.
- **Package contents.** New files: `app.plugin.js`, `app.plugin.d.ts` (types for the `./app.plugin` entry) and `plugin/build/**`. The `files` list in `package.json` names `plugin/build` only, so the Expo plugin sources, tests, tsconfig files and `plugin/README.md` are not published. `lib/typescript/` no longer contains the declaration files generated from `website/` that every release since `0.14.0`, `1.0.0` included, shipped by mistake.

Expo users: add the plugin to `plugins` and run `expo prebuild --clean`. The plugin raises the iOS deployment target to 16.0 when it is lower, wherever `expo-build-properties` sits in `plugins` (you can drop an `expo-build-properties` entry that only existed for this), and stops the prebuild with a `PluginError` (`NEW_ARCHITECTURE_DISABLED`) if the New Architecture is explicitly disabled, which Expo SDK 55 and later no longer allow. Expo SDK 50-53 are not supported: the plugin prints a warning there and does not block the prebuild. See the [Expo Config Plugin guide](https://gabriel-sisjr.github.io/react-native-background-location/docs/guides/expo-config-plugin).

## 0.14.0 (2026-04-15) - Public API Surface Cleanup

> **Upgrade path:** v0.13.x --> v0.14.0
>
> **Full migration guide:** [`docs/migration/v0.14.0.md`](https://github.com/gabriel-sisjr/react-native-background-location/blob/b977adbdafa58a10ae4d6d21a5267cf8abdb6e39/website/docs/migration/v0-14-0.md) -- includes a 2-minute sed/Node codemod, step-by-step instructions, common pitfalls, and the full affected-symbols table. The summary below is for the changelog; the migration guide is the authoritative reference.

One breaking change to the public TypeScript API surface. **Compile-time error only** -- your build will fail until migrated, but there are zero silent runtime regressions and no native (Android/iOS) code changed.

### Default export removed

The library's legacy `BackgroundLocation` default export has been removed. The 6 tracking methods (`startTracking`, `stopTracking`, `isTracking`, `getLocations`, `clearTrip`, `updateNotification`) are now published exclusively as top-level **named exports** from `src/index.tsx`. Geofencing methods, hooks, enums, and `GeofenceError` were already named exports and are unaffected.

```typescript
// Before
import BackgroundLocation from '@gabriel-sisjr/react-native-background-location';
await BackgroundLocation.startTracking('trip-123');

// After
import { startTracking } from '@gabriel-sisjr/react-native-background-location';
await startTracking('trip-123');
```

**Why:** tree-shaking, IDE auto-import consistency, and alignment with the rest of the API (geofencing + hooks were already named exports). See the [migration guide](https://github.com/gabriel-sisjr/react-native-background-location/blob/b977adbdafa58a10ae4d6d21a5267cf8abdb6e39/website/docs/migration/v0-14-0.md#why-this-changed) for the full rationale.

**Migration:** see [`docs/migration/v0.14.0.md`](https://github.com/gabriel-sisjr/react-native-background-location/blob/b977adbdafa58a10ae4d6d21a5267cf8abdb6e39/website/docs/migration/v0-14-0.md) for a codemod, step-by-step, and pitfalls.

# Breaking Changes - v0.12.0

> **Upgrade path:** v0.10.x --> v0.12.0 (v0.11 was internal only, never published to npm)

This release contains 3 breaking changes to the TypeScript types layer. All are compile-time errors -- your existing code will fail to build until migrated, but there are no silent behavioral regressions.

## 1. `PermissionState` -- Granular Structure

The flat `PermissionState` interface is now a nested structure that separates location and notification permission states.

### Before (v0.10.x)

```typescript
interface PermissionState {
  hasPermission: boolean;
  status: LocationPermissionStatus;
  canRequestAgain: boolean;
}
```

### After (v0.12.0)

```typescript
interface PermissionState {
  hasAllPermissions: boolean;
  location: LocationPermissionState;
  notification: NotificationPermissionState;
}

interface LocationPermissionState {
  hasPermission: boolean;
  status: LocationPermissionStatus;
  canRequestAgain: boolean;
}

interface NotificationPermissionState {
  hasPermission: boolean;
  status: NotificationPermissionStatus;
  canRequestAgain: boolean;
}
```

### Migration

| v0.10.x                            | v0.12.0                                     |
| ---------------------------------- | ------------------------------------------- |
| `permissionStatus.hasPermission`   | `permissionStatus.hasAllPermissions`        |
| `permissionStatus.status`          | `permissionStatus.location.status`          |
| `permissionStatus.canRequestAgain` | `permissionStatus.location.canRequestAgain` |

### Example

```typescript
// Before
const { permissionStatus } = useLocationPermissions();
if (permissionStatus.hasPermission) {
  console.log(permissionStatus.status); // 'granted'
}

// After
const { permissionStatus } = useLocationPermissions();
if (permissionStatus.hasAllPermissions) {
  console.log(permissionStatus.location.status); // 'granted'
  console.log(permissionStatus.notification.status); // 'granted' | 'denied' | 'undetermined'
}
```

### New imports

```typescript
import type {
  LocationPermissionState,
  NotificationPermissionState,
} from '@gabriel-sisjr/react-native-background-location';
```

## 2. `NotificationOptions` -- Unified Object

The 11 flat `notification*` fields in `TrackingOptions` are replaced by a single `notificationOptions` object. This aligns tracking notifications with geofencing notifications under one shared `NotificationOptions` interface.

### Before (v0.10.x)

```typescript
startTracking({
  updateInterval: 5000,
  notificationTitle: 'Location Tracking',
  notificationText: 'Tracking in background',
  notificationChannelName: 'Background Location',
  notificationChannelId: 'location_channel',
  notificationPriority: NotificationPriority.LOW,
  notificationSmallIcon: 'ic_notification',
  notificationLargeIcon: 'ic_notification_large',
  notificationColor: '#4CAF50',
  notificationShowTimestamp: true,
  notificationSubtext: 'Example',
  notificationActions: [{ id: 'stop', label: 'Stop' }],
});
```

### After (v0.12.0)

```typescript
startTracking({
  updateInterval: 5000,
  notificationOptions: {
    title: 'Location Tracking',
    text: 'Tracking in background',
    channelName: 'Background Location',
    channelId: 'location_channel',
    priority: NotificationPriority.LOW,
    smallIcon: 'ic_notification',
    largeIcon: 'ic_notification_large',
    color: '#4CAF50',
    showTimestamp: true,
    subtext: 'Example',
    actions: [{ id: 'stop', label: 'Stop' }],
  },
});
```

### Migration

| v0.10.x                     | v0.12.0                             |
| --------------------------- | ----------------------------------- |
| `notificationTitle`         | `notificationOptions.title`         |
| `notificationText`          | `notificationOptions.text`          |
| `notificationChannelName`   | `notificationOptions.channelName`   |
| `notificationChannelId`     | `notificationOptions.channelId`     |
| `notificationPriority`      | `notificationOptions.priority`      |
| `notificationSmallIcon`     | `notificationOptions.smallIcon`     |
| `notificationLargeIcon`     | `notificationOptions.largeIcon`     |
| `notificationColor`         | `notificationOptions.color`         |
| `notificationShowTimestamp` | `notificationOptions.showTimestamp` |
| `notificationSubtext`       | `notificationOptions.subtext`       |
| `notificationActions`       | `notificationOptions.actions`       |

### New capability

The `NotificationOptions` interface adds an `enabled` field that was not previously available:

```typescript
startTracking({
  updateInterval: 5000,
  notificationOptions: {
    enabled: false, // Explicitly suppress the notification
  },
});
```

### New import

```typescript
import type { NotificationOptions } from '@gabriel-sisjr/react-native-background-location';
```

## 3. `NotificationPermissionStatus` Enum & iOS Notification Permission

A new enum for notification permission states, paired with native iOS notification permission support in `useLocationPermissions`.

### New enum

```typescript
enum NotificationPermissionStatus {
  GRANTED = 'granted',
  DENIED = 'denied',
  UNDETERMINED = 'undetermined',
}
```

### Where it appears

- `NotificationPermissionState.status` uses this enum
- `PermissionState.notification.status` exposes it through the permission hook

### Import

```typescript
import { NotificationPermissionStatus } from '@gabriel-sisjr/react-native-background-location';
```

### iOS Permission Flow

`useLocationPermissions().requestPermissions()` now includes a third step on iOS:

1. Request location permission (existing behavior)
2. Request background location permission if `foregroundOnly` is false (existing behavior)
3. **Request notification permission on iOS** via `UNUserNotificationCenter` (new in v0.12.0)

Notification permission is optional -- `requestPermissions()` will return `true` when location is granted, even if notification permission is denied. The notification status is exposed reactively through `permissionStatus.notification` so consumers can build their own UI to guide users.

## Quick Migration Checklist

- [ ] Replace `permissionStatus.hasPermission` with `permissionStatus.hasAllPermissions`
- [ ] Replace `permissionStatus.status` with `permissionStatus.location.status`
- [ ] Replace `permissionStatus.canRequestAgain` with `permissionStatus.location.canRequestAgain`
- [ ] Move all `notification*` fields into the `notificationOptions` object
- [ ] Strip the `notification` prefix from field names inside `notificationOptions`
- [ ] Update TypeScript imports if you explicitly import `PermissionState`
- [ ] Add `LocationPermissionState` and `NotificationPermissionState` imports if needed

## Files Changed (types layer)

| File                         | Change                                                                                         |
| ---------------------------- | ---------------------------------------------------------------------------------------------- |
| `src/types/enums.ts`         | Added `NotificationPermissionStatus` enum                                                      |
| `src/types/permissions.ts`   | Added `LocationPermissionState`, `NotificationPermissionState`; restructured `PermissionState` |
| `src/types/tracking.ts`      | Removed 11 flat `notification*` fields; added `notificationOptions?: NotificationOptions`      |
| `src/types/notifications.ts` | New file -- `NotificationOptions` interface (shared with geofencing)                           |
| `src/types/index.ts`         | Updated exports for all new types and enums                                                    |
