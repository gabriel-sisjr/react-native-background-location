# Android toolchain compatibility fixture

A minimal consumer root that builds the library's real `android/` module (as
Gradle project `:lib`) with the toolchain of a React Native or Expo app. CI runs
it as the `android compat (<case>)` jobs in `.github/workflows/ci.yml`. It is
not shipped: the npm `files` allow-list does not include `ci/`.

The library's `android/build.gradle` adds no AGP or KGP classpath entries and
picks a KSP version from what the root build loads. Each case checks that
choice and compiles the library with it.

## Cases

One file per case in `cases/`. Every `key=value` line is passed to Gradle as
`-P<key>=<value>` (that is also how `android.builtInKotlin` and `android.newDsl`
reach AGP and the library's buildscript).

| Case | Gradle | AGP | KGP (declared → loaded) | React Native | compileSdk | Other | Expected KSP | Tasks |
|---|---|---|---|---|---|---|---|---|
| `rn077` | 8.14.3 | 8.7.2 | 2.0.21 | 0.77.3 | 35 | | 2.0.21-1.0.28 (lookup table) | assemble + unit tests |
| `rn088-builtin-off` | 9.4.1 | 9.2.1 | 2.2.0 → 2.2.10 | 0.88.1 | 37 | `android.builtInKotlin=false`, `android.newDsl=false` | 2.3.14 (lookup table) | assemble |
| `rn088-builtin-on` | 9.4.1 | 9.2.1 | 2.2.0 → 2.2.10 | 0.88.1 | 37 | AGP 9 defaults (built-in Kotlin and new DSL on) | 2.3.14 (lookup table) | assemble + unit tests |
| `expo058-builtin-on` | 9.4.1 | 9.2.1 | 2.2.0 → 2.2.10 | 0.88.1 | 37 | `ext.kspVersion = "2.2.10-2.0.2"`, `ext.kotlinVersion = "2.2.10"`, `android.builtInKotlin=true`, `android.newDsl=false` | 2.3.14 (`ext.kspVersion` overridden) | assemble |

To add a case, add a file to `cases/` and its name to the `android-compat`
matrix in `ci.yml`.

## What the fixture emulates

- `build.gradle`: the React Native template root. SDK levels and
  `kotlinVersion` (optionally `kspVersion`, as Expo sets it) in `ext`, AGP and
  KGP on the buildscript classpath. For every project it also does what React
  Native's Gradle plugin does in an app: Java 17 and Kotlin `jvmToolchain(17)`
  (JdkConfiguratorUtils) and a fixed version for the versionless
  `com.facebook.react:react-android`.
- `buildSrc`: an empty stand-in plugin with the id `com.facebook.react`, which
  the library applies. It depends on `gradleApi()` only. AGP, KGP or KSP added
  there would load parent-first and replace the versions under test.
- Codegen: `scripts/run-android-compat.sh` generates
  `NativeBackgroundLocationSpec.java` with the repository's
  `@react-native/codegen` (settings from `codegenConfig` in `package.json`)
  into `build/<case>/codegen`, and the root adds it to the library's sources.
  Nothing is written into `android/`.
- The library's build directory is moved to `build/<case>/lib`, so fixture
  runs never mix outputs or KSP caches with `android/build` of the example app.

Consumer builds must not export Room schemas into `android/schemas`. Only
`BackgroundLocation_exportRoomSchemas=true` (set in
`example/android/gradle.properties`) does that. Without it, the library points
`room.schemaLocation` into its own build directory. The fixture fails when
`room.schemaLocation` resolves inside the library's `schemas` directory or
outside its build directory. `-Pcompat.allowSchemaExport=true` turns this
check off, for testing the export itself. The runner also fails when anything
under `android/schemas` changes.

## Running a case locally

Requirements: JDK 17, `ANDROID_HOME`, `node`, and `yarn` run once in the
repository root (for codegen). The fixture has no Gradle wrapper, so point
`GRADLE` at a Gradle of the case's version:

```sh
GRADLE=/path/to/gradle-9.4.1/bin/gradle \
  ./scripts/run-android-compat.sh rn088-builtin-on
```

- Arguments after the case name go to Gradle after the case's flags, and a
  later `-P` wins. For example, `-Pcompat.compileSdk=36` when platform 37 is
  not installed and AGP must not download it.
- `COMPAT_LIB_DIR=<dir>` builds another copy of the library module.
- On a network volume where Gradle file locks fail, add
  `--project-cache-dir ~/.gradle/<name>`.

The log is in `build/<case>/gradle.log`. When the case runs unit tests, the
results are in `build/<case>/lib/test-results/testDebugUnitTest`.
