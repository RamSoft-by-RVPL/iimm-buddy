import 'package:attendance_planner/backend.dart';
import 'package:attendance_planner/polls_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hidden, after-close and several-answer polls decode', () {
    final ps = decodePolls('{"polls":['
        '{"id":1,"question":"Hidden?","options":["A","B"],"votes":null,"total":null,'
        '"open":true,"closes":"2026-12-12T10:00:00Z","mine":1,"results":"hidden",'
        '"multi":false,"voters":7,"picks":[1]},'
        '{"id":2,"question":"Pick any","options":["A","B","C"],"votes":[3,0,2],'
        '"open":true,"closes":"2026-12-12T10:00:00Z","mine":0,"results":"live",'
        '"multi":true,"voters":4,"picks":[0,2]},'
        '{"id":3,"question":"Old server","options":["A","B"],"votes":[1,1],'
        '"open":false,"closes":"2026-12-01T10:00:00Z","mine":0}]}');
    expect(ps.length, 3);
    expect(ps[0].shown, isFalse);
    expect(ps[0].results, PollResults.hidden);
    expect(ps[0].voters, 7);
    expect(ps[0].picks, {1});
    expect(pollFoot(ps[0]), '7 people voted · results are private');
    expect(ps[1].multi, isTrue);
    expect(ps[1].picks, {0, 2});
    // Several answers: each share is of the people who voted.
    expect(ps[1].share(0), 0.75);
    expect(ps[1].share(2), 0.5);
    expect(ps[2].results, PollResults.live);
    expect(ps[2].voters, 2);
    expect(ps[2].picks, {0});
    expect(ps[2].share(0), 0.5);
  });

  testWidgets('a hidden poll shows no percentages; several answers need Vote',
      (tester) async {
    final closes = DateTime.now().add(const Duration(days: 1));
    final hidden = Poll(1, 'Rate the app', ['Good', 'Bad'], null, true, closes,
        mine: 0, results: PollResults.hidden, voters: 5);
    Set<int>? sent;
    final multi = Poll(2, 'What next?', ['CGPA', 'Buggy', 'Events'], null,
        true, closes,
        multi: true, results: PollResults.after, voters: 0);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(children: [
      PollTile(poll: hidden, onVote: (_) {}),
      PollTile(poll: multi, onVote: (p) => sent = p),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Private results'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('5 people voted · results are private'), findsOneWidget);
    expect(find.text('Results when it closes'), findsOneWidget);
    expect(find.text('Tick one or more'), findsOneWidget);
    await tester.tap(find.text('CGPA'));
    await tester.tap(find.text('Events'));
    await tester.pump();
    await tester.tap(find.text('Vote'));
    await tester.pump();
    expect(sent, {0, 2});
  });
}
