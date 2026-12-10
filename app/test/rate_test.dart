import 'package:attendance_planner/rate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final day1 = DateTime(2026, 12, 10, 9);

  test('a day is counted once however often the app is opened', () async {
    final prefs = await SharedPreferences.getInstance();
    noteDayUsed(prefs, now: day1);
    noteDayUsed(prefs, now: day1.add(const Duration(hours: 5)));
    expect(prefs.getInt('rate_days'), 1);
    noteDayUsed(prefs, now: day1.add(const Duration(days: 1)));
    expect(prefs.getInt('rate_days'), 2);
  });

  test('the line shows on the 7th, 8th and 9th day of use, then stops',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final shown = <int>[];
    for (var d = 1; d <= 14; d++) {
      // Days of use, not days since install: a gap changes nothing.
      noteDayUsed(prefs, now: day1.add(Duration(days: d * 3)));
      if (askForRating(prefs, play: true)) shown.add(d);
    }
    expect(shown, [7, 8, 9]);
  });

  test('never in the build from the website', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('rate_days', 7);
    expect(askForRating(prefs, play: true), isTrue);
    expect(askForRating(prefs, play: false), isFalse);
    expect(askForRating(prefs), isFalse, reason: 'tests are not a Play build');
  });

  test('once rated or opened from Settings it is not asked again', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('rate_days', 8);
    expect(askForRating(prefs, play: true), isTrue);
    await ratingDone(prefs);
    expect(askForRating(prefs, play: true), isFalse);
  });
}
