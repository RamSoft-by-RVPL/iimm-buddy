// How often each screen is opened, so we know what is used and what is not.
//
// The phone keeps one number per screen per day and sends a finished day's
// numbers on their own: no name, no roll number and no install id go with
// them, and the server only adds them to that day's totals (api/usage.js).
// Switched off together with "Send diagnostics" in Settings.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'log.dart';

/// The screens that are counted. The server ignores any other name.
const countedScreens = [
  'today',
  'register',
  'timetable',
  'leave',
  'moodle',
  'menu',
  'exams',
  'friends',
  'inbox',
  'absences',
  'moodle_course',
  'post',
  'settings',
  'look',
];

/// The five tabs, in the order of the bar at the bottom.
const tabScreens = ['today', 'register', 'timetable', 'leave', 'moodle'];

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Opens per screen per day, not yet sent: {'2026-12-10': {'today': 4}}.
Map<String, Map<String, int>> usageOf(SharedPreferences prefs) {
  try {
    final raw = jsonDecode(prefs.getString('usage') ?? '{}') as Map;
    return {
      for (final e in raw.entries)
        '${e.key}': {
          for (final s in (e.value as Map).entries)
            '${s.key}': (s.value as num).toInt()
        }
    };
  } catch (_) {
    return {};
  }
}

/// Notes that [screen] was opened.
void countScreen(SharedPreferences prefs, String screen, {DateTime? now}) {
  if (!diagnosticsOn(prefs) || !countedScreens.contains(screen)) return;
  final all = usageOf(prefs);
  final day = all[_day(now ?? DateTime.now())] ??= {};
  day[screen] = (day[screen] ?? 0) + 1;
  prefs.setString('usage', jsonEncode(all));
}

/// Sends the days that are over, each once, and forgets them. A day that
/// could not be sent is tried again later; after a week it is dropped.
/// Never throws.
Future<void> sendUsage(SharedPreferences prefs, {DateTime? now}) async {
  try {
    if (!diagnosticsOn(prefs)) {
      await prefs.remove('usage');
      return;
    }
    final all = usageOf(prefs);
    if (all.isEmpty) return;
    final at = now ?? DateTime.now();
    final today = _day(at);
    final oldest = _day(at.subtract(const Duration(days: 7)));
    var changed = false;
    for (final d in all.keys.toList()..sort()) {
      if (d.compareTo(today) >= 0) continue;
      if (d.compareTo(oldest) < 0) {
        all.remove(d);
        changed = true;
        continue;
      }
      final (status, _) = await apiSend('POST', Uri.parse('$apiBase/api/usage'),
          body: jsonEncode({'d': d, 'screens': all[d]}));
      if (status != 200) break;
      all.remove(d);
      changed = true;
    }
    if (changed) await prefs.setString('usage', jsonEncode(all));
  } catch (_) {}
}
