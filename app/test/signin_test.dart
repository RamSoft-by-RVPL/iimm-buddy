import 'dart:convert';

import 'package:attendance_planner/backend.dart';
import 'package:attendance_planner/background.dart';
import 'package:attendance_planner/net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => apiStandIn = null);

  test('the place a silent sign-in stopped carries no query', () {
    final at = stopOf(
        Uri.parse('https://login.microsoftonline.com/common/oauth2/v2.0/'
            'authorize?client_id=abc&state=secret'),
        200);
    expect(at, 'login.microsoftonline.com/common/oauth2/v2.0/authorize 200');
    expect(at.contains('secret'), isFalse);
    expect(stopOf(Uri.parse('https://x.example/${'a' * 200}'), 200).length, 90);
  });

  test('the student is told on the third check in a row, and only then', () {
    expect([for (var n = 0; n < 6; n++) tellSignedOut(n)],
        [false, false, true, false, false, false]);
  });

  test('a phone that never signed in is not checked in the background',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var calls = 0;
    apiStandIn = (method, url, body) async {
      calls++;
      return (200, '{}');
    };
    expect(everSignedIn(prefs), isFalse);
    await runChecks(prefs);
    final kinds = [
      for (final e in prefs.getStringList('log_q') ?? const <String>[])
        (jsonDecode(e) as Map)['k']
    ];
    expect(kinds, isEmpty, reason: 'no check, so nothing to log');
    expect(calls, 0);
    expect(prefs.getString('bg_last'), isNotNull);

    await prefs.setString('summary', '{"success":true}');
    expect(everSignedIn(prefs), isTrue);
  });
}
