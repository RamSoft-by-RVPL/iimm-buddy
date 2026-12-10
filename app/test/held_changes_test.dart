import 'dart:convert';

import 'package:attendance_planner/changes.dart';
import 'package:attendance_planner/site.dart';
import 'package:flutter_test/flutter_test.dart';

Seen c(int day, String start, String course) =>
    Seen(DateTime(2026, 12, day), start, '', course, '201', false);

String summary(List<Map<String, dynamic>> sessions) => jsonEncode({
      'success': true,
      'data': {
        'student': {'name': 'Asha', 'roll_number': '260001'},
        'modules': [
          {
            'end_date': '2027-01-30',
            'courses': [
              {
                'course_id': '7',
                'course_name': 'Linear Algebra and Calculus',
                'hours': 45,
                'counts': {
                  'total_sessions': 10,
                  'attended': 9,
                  'not_marked': 0
                },
                'sessions': sessions,
              }
            ]
          }
        ]
      }
    });

Map<String, dynamic> s(String date, String status, bool upcoming) => {
      'schedule_id': date.hashCode,
      'date': date,
      'start_time': '09:30:00',
      'end_time': '11:00:00',
      'room_number': '404',
      'status': status,
      'is_upcoming': upcoming,
    };

void main() {
  // Wed 9 Dec 2026, 06:00: before the day's classes.
  final now = DateTime(2026, 12, 9, 6);
  final week = [
    c(9, '09:30', 'Linear Algebra and Calculus'),
    c(10, '09:30', 'Linear Algebra and Calculus'),
    c(11, '14:00', 'Statistics'),
  ];
  final without = [week[2]];

  test('attendance marked ahead of time is not a cancelled class', () {
    final before = parseSummary(
        summary([
          s('2026-12-09', 'Not Marked', true),
          s('2026-12-10', 'Not Marked', true),
        ]),
        now,
        {});
    // The office marks both classes before they are held.
    final after = parseSummary(
        summary([
          s('2026-12-09', 'Present', false),
          s('2026-12-10', 'Present', false),
        ]),
        now,
        {});
    expect(after.next.length, 2);
    expect(
        classChanges(comingClasses(before.next, now),
            comingClasses(after.next, now), now),
        isEmpty);
    // Once it has started it is a class held, as before.
    final later = parseSummary(summary([s('2026-12-09', 'Present', false)]),
        DateTime(2026, 12, 9, 10), {});
    expect(later.next, isEmpty);
  });

  test('a class that drops off the site is held, then announced', () {
    final found = classChanges(week, without, now);
    expect(found.map((x) => x.title), [
      'Class cancelled: Linear Algebra and Calculus',
      'Class cancelled: Linear Algebra and Calculus',
    ]);
    var (say, hold) = confirmGone(found, [], without, {}, now);
    expect(say, isEmpty);
    expect(hold.length, 2);

    // The next check, 15 minutes on, finds nothing new: still waiting.
    hold = decodeHeld(encodeHeld(hold));
    final soon = now.add(const Duration(minutes: 15));
    (say, hold) = confirmGone([], hold, without, {}, soon);
    expect(say, isEmpty);
    expect(hold.length, 2);

    // An hour after it was first missed, and still missing: said once.
    final hour = now.add(const Duration(minutes: 61));
    (say, hold) = confirmGone([], hold, without, {}, hour);
    expect(say.map((x) => x.body), [
      'Wed 9 Dec, 09:30 is off the timetable.',
      'Thu 10 Dec, 09:30 is off the timetable.',
    ]);
    expect(hold, isEmpty);
    (say, hold) = confirmGone([], hold, without, {}, hour);
    expect(say, isEmpty);
  });

  test('a class that comes back is never called cancelled', () {
    var (say, hold) =
        confirmGone(classChanges(week, without, now), [], without, {}, now);
    final later = now.add(const Duration(hours: 2));
    // Back on the site: the same check sees it as an added class, which
    // must not be announced either way round as a cancellation.
    (say, hold) = confirmGone([], hold, week, {}, later);
    expect(say, isEmpty);
    expect(hold, isEmpty);
  });

  test('a held class that has started by the next check is dropped', () {
    // First missed at 09:00, half an hour before it starts.
    final nine = DateTime(2026, 12, 9, 9);
    var (say, hold) =
        confirmGone(classChanges(week, without, nine), [], without, {}, nine);
    expect(hold.length, 2);
    (say, hold) =
        confirmGone([], hold, without, {}, DateTime(2026, 12, 9, 9, 45));
    expect(say, isEmpty);
    expect(hold.single.change.gone!.date.day, 10);
  });

  test('a class the admin called off is announced at once', () {
    final found = classChanges(week, without, now);
    final (say, hold) =
        confirmGone(found, [], without, {found.first.gone!.key}, now);
    expect(say.single.body, 'Wed 9 Dec, 09:30 is off the timetable.');
    expect(hold.single.change.gone!.date.day, 10);
  });

  test('other changes are not held', () {
    final after = [...week, c(11, '16:00', 'Law')];
    final (say, hold) =
        confirmGone(classChanges(week, after, now), [], after, {}, now);
    expect(say.single.title, 'Extra class: Law');
    expect(hold, isEmpty);
  });

  test('a broken saved list is forgotten', () {
    expect(decodeHeld('nope'), isEmpty);
    expect(decodeHeld(null), isEmpty);
  });
}
