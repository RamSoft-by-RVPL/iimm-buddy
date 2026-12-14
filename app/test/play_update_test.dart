import 'package:attendance_planner/play_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Play update sheet: once a day per version, at once for a newer one',
      () async {
    final now = DateTime(2026, 12, 14, 10);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(shouldOfferPlayUpdate(prefs, 40, now), isTrue);
    await prefs.setString('play_upd_asked', '40|${now.toIso8601String()}');
    expect(shouldOfferPlayUpdate(prefs, 40, now.add(const Duration(hours: 3))),
        isFalse);
    expect(shouldOfferPlayUpdate(prefs, 40, now.add(const Duration(hours: 25))),
        isTrue);
    expect(shouldOfferPlayUpdate(prefs, 41, now.add(const Duration(hours: 1))),
        isTrue);
  });

  test('the website and iPhone builds never ask Play', () async {
    expect(playUpdates, isFalse); // tests run without PLAY_STORE
    expect(await playUpdateInfo(), isNull);
  });
}
