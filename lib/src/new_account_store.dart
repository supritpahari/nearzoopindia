import 'package:shared_preferences/shared_preferences.dart';

/// On-device guard for the one-time new-account setup wizard
/// (name/email → profile picture → interests). Shown once after a
/// brand-new phone-auth sign-up; afterwards skipped on every launch.
const String kNewAccountSetupDoneKey = 'nz.new_account_setup_done';

Future<bool> hasSeenNewAccountSetup() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kNewAccountSetupDoneKey) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> markNewAccountSetupSeen() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kNewAccountSetupDoneKey, true);
  } catch (_) {}
}
