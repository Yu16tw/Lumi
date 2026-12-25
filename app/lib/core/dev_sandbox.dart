import 'package:flutter/foundation.dart';

/// Tester tools: only in debug builds, or in an APK built with
/// `--dart-define=LUMI_DEV=true`. In a normal release all of it is off.
const bool kDevSandboxEnabled = kDebugMode || bool.fromEnvironment('LUMI_DEV');

/// Switches of the tester panel. They live in memory only: nothing here is
/// written to the database, and closing the app turns them off.
class DevSandbox {
  /// Shows every square without its clouds. A view only: what may be built on
  /// still follows the squares that were really opened.
  static final unlockAllClouds = ValueNotifier(false);

  /// Any building may be set down, as often as wanted, for nothing.
  static final unlimitedBuild = ValueNotifier(false);

  static bool get cloudsOpen => kDevSandboxEnabled && unlockAllClouds.value;
  static bool get freeBuild => kDevSandboxEnabled && unlimitedBuild.value;
}
