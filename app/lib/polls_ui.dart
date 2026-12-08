// Polls on the home screen: vote with one tap (or tick several answers),
// then see how everyone voted, when the poll shows its votes.

import 'package:flutter/material.dart';

import 'backend.dart';
import 'crony_ui.dart';
import 'site.dart';
import 'theme.dart';
import 'ui_common.dart';
import 'motion.dart';

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// "Closes today, 18:00" / "Closed".
String pollWhen(Poll p, DateTime now) {
  if (!p.open) return 'Closed';
  final days = DateTime(p.closes.year, p.closes.month, p.closes.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
  final day = switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    _ => fmtDate(p.closes),
  };
  return 'Closes $day, ${_hm(p.closes)}';
}

/// Goes up when a poll was made or the list fetched again, so the home
/// screen shows it at once.
final pollsVersion = ValueNotifier<int>(0);

/// Open polls, and closed ones from the last two days, newest first.
List<Poll> pollsToShow(List<Poll> all, DateTime now) => [
      for (final p in all)
        if (p.open || now.difference(p.closes) < const Duration(days: 2)) p
    ];

class PollsCard extends StatefulWidget {
  const PollsCard({super.key, required this.store});
  final Store store;

  @override
  State<PollsCard> createState() => _PollsCardState();
}

class _PollsCardState extends State<PollsCard> {
  late List<Poll> polls = decodePolls(widget.store.prefs.getString('polls'));
  int? busy;

  void _reread() {
    if (mounted) {
      setState(
          () => polls = decodePolls(widget.store.prefs.getString('polls')));
    }
  }

  @override
  void initState() {
    super.initState();
    pollsVersion.addListener(_reread);
    pullPolls(widget.store.prefs).then((p) {
      if (mounted) setState(() => polls = p);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    pollsVersion.removeListener(_reread);
    super.dispose();
  }

  @override
  void didUpdateWidget(PollsCard old) {
    super.didUpdateWidget(old);
    polls = decodePolls(widget.store.prefs.getString('polls'));
  }

  Future<void> pick(Poll p, Set<int> picks) async {
    setState(() => busy = p.id);
    try {
      final fresh = await vote(widget.store.prefs, p.id, picks.first,
          picks: p.multi ? picks : null);
      if (mounted) setState(() => polls = fresh);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final shown = pollsToShow(polls, now);
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Polls'),
      for (final p in shown)
        PollTile(
            key: ValueKey(p.id),
            poll: p,
            busy: busy == p.id,
            onVote: p.open && busy == null ? (picks) => pick(p, picks) : null),
    ]);
  }
}

/// The line under a poll: how many voted and when the votes show.
String pollFoot(Poll p) {
  final people = '${p.voters} ${p.voters == 1 ? 'person' : 'people'} voted';
  if (!p.shown) {
    return p.results == PollResults.after
        ? '$people · results show when it closes'
        : '$people · results are private';
  }
  if (p.open && p.voted) {
    return p.multi
        ? '$people · change your answers any time before it closes'
        : '$people · tap another answer to change your vote';
  }
  return people;
}

/// One poll: answers to tap, then how everyone voted when the poll shows it.
/// On a poll that allows several answers, tick them and press Vote.
class PollTile extends StatefulWidget {
  const PollTile(
      {super.key, required this.poll, this.onVote, this.busy = false});
  final Poll poll;
  final void Function(Set<int> picks)? onVote;
  final bool busy;

  @override
  State<PollTile> createState() => _PollTileState();
}

class _PollTileState extends State<PollTile> {
  late Set<int> sel = {...widget.poll.picks};

  @override
  void didUpdateWidget(PollTile old) {
    super.didUpdateWidget(old);
    if (old.poll.picks.length != widget.poll.picks.length ||
        !old.poll.picks.containsAll(widget.poll.picks)) {
      sel = {...widget.poll.picks};
    }
  }

  bool get changed =>
      sel.length != widget.poll.picks.length ||
      !sel.containsAll(widget.poll.picks);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final p = widget.poll;
    final canVote = p.open && widget.onVote != null && !widget.busy;
    final muted = t.colorScheme.onSurfaceVariant;
    // Answers as plain buttons until this phone has voted on a one-answer
    // poll; after that (or once closed) as bars.
    final buttons = !p.multi && !p.voted && p.open;
    final pct = p.shown && (p.voted || !p.open);
    return TiltCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
              [
                if (p.from.isNotEmpty) 'From your ${p.from}',
                pollWhen(p, DateTime.now()),
              ].join(' · '),
              style: t.textTheme.labelMedium?.copyWith(color: muted)),
          const SizedBox(height: 4),
          Text(p.question,
              style: t.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
          if (p.multi || p.results != PollResults.live) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (p.multi) const _Tag(Icons.checklist, 'Pick any'),
              if (p.results == PollResults.after)
                const _Tag(Icons.schedule, 'Results when it closes'),
              if (p.results == PollResults.hidden)
                const _Tag(Icons.lock_outline, 'Private results'),
            ]),
          ],
          const SizedBox(height: 10),
          for (final (i, o) in p.options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: buttons
                  ? OutlinedButton(
                      onPressed: canVote ? () => widget.onVote!({i}) : null,
                      style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft),
                      child: Text(o),
                    )
                  : _Bar(
                      label: o,
                      share: pct ? p.share(i) : 0,
                      percent: pct,
                      mine: p.multi ? sel.contains(i) : p.picks.contains(i),
                      tick: p.multi,
                      onTap: !canVote
                          ? null
                          : p.multi
                              ? () => setState(() =>
                                  sel.contains(i) ? sel.remove(i) : sel.add(i))
                              : () => widget.onVote!({i})),
            ),
          if (p.multi && p.open && (changed || !p.voted))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton(
                onPressed: canVote && sel.isNotEmpty && changed
                    ? () => widget.onVote!({...sel})
                    : null,
                child: Text(widget.busy
                    ? 'Sending...'
                    : p.voted
                        ? 'Change my answers'
                        : sel.isEmpty
                            ? 'Tick one or more'
                            : 'Vote'),
              ),
            ),
          Text(pollFoot(p),
              style: t.textTheme.bodySmall?.copyWith(color: muted)),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: t.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(text,
            style: t.textTheme.labelSmall
                ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ]),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(
      {required this.label,
      required this.share,
      required this.percent,
      required this.mine,
      this.tick = false,
      this.onTap});
  final String label;
  final double share;
  final bool percent;
  final bool mine;

  /// A tick box in front (a poll that allows several answers).
  final bool tick;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fill = mine
        ? t.colorScheme.primaryContainer
        : t.colorScheme.surfaceContainerHighest;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color:
                  mine ? t.colorScheme.primary : t.colorScheme.outlineVariant,
              width: mine ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(alignment: Alignment.centerLeft, children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (_, w, __) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: w,
                child: ColoredBox(color: fill),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              if (tick || mine) ...[
                Icon(
                    tick
                        ? (mine
                            ? Icons.check_box
                            : Icons.check_box_outline_blank)
                        : Icons.check_circle,
                    size: 18,
                    color: mine
                        ? t.colorScheme.primary
                        : t.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
              ],
              Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: mine ? FontWeight.w600 : null))),
              if (percent)
                Text('${(share * 100).round()}%',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Makes a poll (role holders): question, 2 to 6 answers, how long it runs.
Future<bool> askPoll(BuildContext context, Store store, MyRole r) async {
  final q = TextEditingController();
  final answers = [
    TextEditingController(text: 'Yes'),
    TextEditingController(text: 'No')
  ];
  var hours = 24;
  var results = PollResults.live;
  var multi = false;
  const lengths = {3: '3 hours', 24: '1 day', 72: '3 days', 168: '1 week'};
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetHead('Ask a poll',
                    subtitle:
                        'Goes to ${r.audience} as "${r.label} poll: ..."'),
                TextField(
                  controller: q,
                  autofocus: true,
                  maxLength: 140,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Question',
                      hintText: 'Shift Friday\'s class to Saturday?'),
                ),
                const FieldLabel('Answers'),
                for (final (i, a) in answers.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: a,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Answer ${i + 1}',
                        counterText: '',
                        suffixIcon: answers.length > 2
                            ? IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => set(() => answers.removeAt(i)))
                            : null,
                      ),
                    ),
                  ),
                if (answers.length < 6)
                  TextButton.icon(
                    onPressed: () =>
                        set(() => answers.add(TextEditingController())),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Another answer'),
                  ),
                const SizedBox(height: 8),
                const FieldLabel('Open for'),
                Segmented(
                    options: lengths.values.toList(),
                    selected: lengths.keys.toList().indexOf(hours),
                    onChanged: (i) =>
                        set(() => hours = lengths.keys.toList()[i])),
                const SizedBox(height: 12),
                const FieldLabel('Who sees the votes'),
                Segmented(
                    options: [for (final r in PollResults.values) r.label],
                    selected: results.index,
                    onChanged: (i) =>
                        set(() => results = PollResults.values[i])),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(results.about,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Let people pick more than one'),
                  value: multi,
                  onChanged: (v) => set(() => multi = v),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () {
                      final opts = [
                        for (final a in answers)
                          if (a.text.trim().isNotEmpty) a.text.trim()
                      ];
                      if (q.text.trim().isEmpty || opts.length < 2) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'Write the question and at least two answers')));
                        return;
                      }
                      if (opts.toSet().length != opts.length) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Two answers are the same')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.send),
                    label: const Text('Send poll'),
                  ),
                ),
              ]),
        ),
      ),
    ),
  );
  if (ok != true) return false;
  await createPoll(
      store.prefs,
      q.text.trim(),
      [
        for (final a in answers)
          if (a.text.trim().isNotEmpty) a.text.trim()
      ],
      hours,
      results: results,
      multi: multi);
  try {
    await pullPolls(store.prefs);
    pollsVersion.value++;
  } catch (_) {}
  return true;
}

/// Small note for poll results in the role screen (its maker always sees
/// the votes).
String pollSummary(Poll p) => p.voters == 0
    ? 'No votes yet'
    : [
        for (final (i, o) in p.options.indexed)
          '$o ${i < (p.votes?.length ?? 0) ? p.votes![i] : 0}'
      ].join(' · ');
