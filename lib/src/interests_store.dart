import 'package:shared_preferences/shared_preferences.dart';

/// On-device personalisation preferences for the For you picks:
/// explicit interest categories + the personalised-picks toggle.
/// Nothing is inferred silently — picks derive only from these
/// choices and the categories of offers the user saved.

const String kInterestsKey = 'nz.interests';
const String kPersonalisedPicksKey = 'nz.personalised_picks';

Future<Set<String>> loadInterests() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(kInterestsKey) ?? <String>[]).toSet();
  } catch (_) {
    return <String>{};
  }
}

Future<void> saveInterests(Set<String> interests) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(kInterestsKey, interests.toList());
  } catch (_) {}
}

Future<bool> loadPersonalisedPicks() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kPersonalisedPicksKey) ?? true;
  } catch (_) {
    return true;
  }
}

Future<void> savePersonalisedPicks(bool enabled) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPersonalisedPicksKey, enabled);
  } catch (_) {}
}
