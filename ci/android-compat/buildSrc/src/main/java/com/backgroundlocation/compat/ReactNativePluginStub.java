package com.backgroundlocation.compat;

import org.gradle.api.Plugin;
import org.gradle.api.Project;

/**
 * Stand-in for React Native's {@code com.facebook.react} Gradle plugin, which the
 * library's build.gradle applies. In an app that plugin runs codegen and pins the
 * {@code react-android} version; here the root build.gradle of the fixture does
 * both (codegen output from scripts/run-android-compat.sh, the version from the
 * case file), so applying the id only has to succeed.
 */
public class ReactNativePluginStub implements Plugin<Project> {
  @Override
  public void apply(Project project) {
    // Intentionally empty, see the class comment.
  }
}
