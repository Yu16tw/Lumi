/// Must match `version:` in pubspec.yaml (checked by test/version_test.dart).
/// The build number is the Android versionCode: it must go up with every
/// release, or Android refuses to install the update over the old app.
const kAppVersion = '1.4.0';
const kBuildNumber = 5;

/// Fixed forever: changing it would make Android treat LUMI as a new app.
const kApplicationId = 'com.lumi.academy.lumi';
