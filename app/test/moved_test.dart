import 'package:attendance_planner/moved_ui.dart';
import 'package:attendance_planner/rate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('only the website copy on Android is sent to Play', () {
    expect(websiteCopy(play: false, android: true), true);
    expect(websiteCopy(play: true, android: true), false);
    // The iPhone build is not from Play either, and goes on as before.
    expect(websiteCopy(play: false, android: false), false);
  });

  testWidgets('the screen opens Crony on Play, whatever this copy is called',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final opened = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('cookie_bridge'), (call) async {
      if (call.method == 'open') opened.add('${call.arguments}');
      if (call.method == 'package') return 'in.bharadia.attendance_planner';
      return null;
    });
    await t.pumpWidget(MaterialApp(home: MovedToPlayScreen(prefs: prefs)));
    await t.pump();
    expect(find.text('Crony has moved to Google Play.'), findsOneWidget);
    await t.tap(find.text('Get Crony on Google Play'));
    await t.pump();
    expect(opened, ['market://details?id=$playPackage']);
    expect(playPackage, 'in.ramyaventures.crony');
  });
}
