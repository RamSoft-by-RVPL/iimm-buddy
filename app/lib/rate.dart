// Asking for a rating on Google Play: one line on Today, for three days,
// once a student has used the app on a week of days. Only in the Play build;
// the website's build has no Play page to rate.

import 'package:cookie_bridge/cookie_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update.dart';

/// Days of use before the line shows, and how many days it stays.
const rateAfterDays = 7;
const rateForDays = 3;

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Notes that the app was used today. Counts each day once.
void noteDayUsed(SharedPreferences prefs, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  if (prefs.getString('rate_day') == today) return;
  prefs.setString('rate_day', today);
  prefs.setInt('rate_days', (prefs.getInt('rate_days') ?? 0) + 1);
}

/// Whether to show the line asking for a rating.
bool askForRating(SharedPreferences prefs, {bool play = playStore}) {
  if (!play || (prefs.getBool('rate_done') ?? false)) return false;
  final days = prefs.getInt('rate_days') ?? 0;
  return days >= rateAfterDays && days < rateAfterDays + rateForDays;
}

/// The student tapped Rate, or closed the line: never ask again.
Future<void> ratingDone(SharedPreferences prefs) =>
    prefs.setBool('rate_done', true);

/// Crony's package on Google Play. The website's copy has another one.
const playPackage = 'in.ramyaventures.crony';

/// Opens the app's page in the Play Store app, or in the browser when the
/// phone has no Play Store.
Future<void> openPlayPage() async {
  const id = playPackage;
  try {
    await openLink('market://details?id=$id');
  } catch (_) {
    await openLink('https://play.google.com/store/apps/details?id=$id');
  }
}
