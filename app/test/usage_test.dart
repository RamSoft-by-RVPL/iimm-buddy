import 'dart:convert';

import 'package:attendance_planner/backend.dart';
import 'package:attendance_planner/usage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => apiStandIn = null);

  final mon = DateTime(2026, 12, 7, 9);
  final tue = DateTime(2026, 12, 8, 9);
  final wed = DateTime(2026, 12, 9, 9);

  Future<SharedPreferences> fresh([Map<String, Object> v = const {}]) async {
    SharedPreferences.setMockInitialValues(v);
    return SharedPreferences.getInstance();
  }

  test('opens are counted per screen and per day', () async {
    final prefs = await fresh();
    countScreen(prefs, 'today', now: mon);
    countScreen(prefs, 'today', now: mon);
    countScreen(prefs, 'menu', now: mon);
    countScreen(prefs, 'today', now: tue);
    countScreen(prefs, 'not a screen', now: tue);
    expect(usageOf(prefs), {
      '2026-12-07': {'today': 2, 'menu': 1},
      '2026-12-08': {'today': 1},
    });
  });

  test('a finished day is sent once, with nothing that names the phone',
      () async {
    final prefs = await fresh({'install_id': 'abcdef0123456789'});
    countScreen(prefs, 'today', now: mon);
    countScreen(prefs, 'register', now: mon);
    countScreen(prefs, 'today', now: tue);
    final sent = <String>[];
    apiStandIn = (method, url, body) async {
      expect(method, 'POST');
      expect(url.path, '/api/usage');
      expect(url.query, isEmpty);
      sent.add(body!);
      return (200, '{"ok":true}');
    };
    await sendUsage(prefs, now: tue);
    expect(sent.map(jsonDecode), [
      {
        'd': '2026-12-07',
        'screens': {'today': 1, 'register': 1}
      }
    ]);
    expect(sent.single.contains('abcdef0123456789'), isFalse);
    // Today is still being counted; Monday is gone.
    expect(usageOf(prefs).keys, ['2026-12-08']);
    await sendUsage(prefs, now: tue);
    expect(sent.length, 1);
    await sendUsage(prefs, now: wed);
    expect(sent.length, 2);
    expect(usageOf(prefs), isEmpty);
  });

  test('a day that could not be sent is kept, and dropped after a week',
      () async {
    final prefs = await fresh();
    countScreen(prefs, 'today', now: mon);
    apiStandIn = (method, url, body) async => (500, '');
    await sendUsage(prefs, now: tue);
    expect(usageOf(prefs).keys, ['2026-12-07']);
    var calls = 0;
    apiStandIn = (method, url, body) async {
      calls++;
      return (200, '');
    };
    await sendUsage(prefs, now: DateTime(2026, 12, 20));
    expect(calls, 0);
    expect(usageOf(prefs), isEmpty);
  });

  test('nothing is counted or sent with diagnostics off', () async {
    final prefs = await fresh({'diag': false});
    countScreen(prefs, 'today', now: mon);
    expect(usageOf(prefs), isEmpty);
    await prefs.setString(
        'usage',
        jsonEncode({
          '2026-12-07': {'today': 3}
        }));
    var calls = 0;
    apiStandIn = (method, url, body) async {
      calls++;
      return (200, '');
    };
    await sendUsage(prefs, now: tue);
    expect(calls, 0);
    expect(prefs.getString('usage'), isNull);
  });
}
