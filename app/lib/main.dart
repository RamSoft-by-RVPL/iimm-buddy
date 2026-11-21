import 'dart:async';

import 'package:cookie_bridge/cookie_bridge.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'attendance_ui.dart';
import 'backend.dart';
import 'crony_ui.dart';
import 'background.dart';
import 'demo.dart';
import 'exams_ui.dart';
import 'free.dart';
import 'free_ui.dart';
import 'faculty.dart';
import 'polls_ui.dart';
import 'role_ui.dart';
import 'my_reminders.dart';
import 'health.dart';
import 'inbox.dart';
import 'inbox_ui.dart';
import 'leave.dart';
import 'leave_ui.dart';
import 'log.dart';
import 'looks.dart';
import 'mascot.dart';
import 'menu_ui.dart';
import 'moodle.dart';
import 'moodle_ui.dart';
import 'motion.dart';
import 'notify.dart';
import 'plan_ui.dart';
import 'push.dart';
import 'rate.dart';
import 'session.dart';
import 'settings_ui.dart';
import 'theme.dart';
import 'site.dart';
import 'streak.dart';
import 'streak_ui.dart';
import 'timetable_ui.dart';
import 'ui_common.dart';
import 'update.dart';
import 'too_old_ui.dart';
import 'usage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store(await SharedPreferences.getInstance());
  teacherDirectory = decodeTeachers(store.prefs.getString('faculty'));
  applyLooks(store.prefs);
  unawaited(phoneColors().then((c) => savePhoneColors(store.prefs, c)));
  demoMode = isDemo(store.prefs);
  final session = Session();
  try {
    await initNotifications();
    await registerBackground();
    unawaited(initPush(store.prefs));
  } catch (_) {
    // The app still works without reminders and background checks.
  }
  runApp(AttendanceApp(
      store: store,
      session: session,
      moodle: Moodle(store.prefs, onScreen: session.ensureMoodle)));
}

class AttendanceApp extends StatefulWidget {
  const AttendanceApp(
      {super.key,
      required this.store,
      required this.session,
      required this.moodle});
  final Moodle moodle;
  final Store store;
  final Session session;

  @override
  State<AttendanceApp> createState() => _AttendanceAppState();
}

class _AttendanceAppState extends State<AttendanceApp> {
  @override
  void initState() {
    super.initState();
    lookChanged.addListener(_relook);
  }

  @override
  void dispose() {
    lookChanged.removeListener(_relook);
    super.dispose();
  }

  /// A new look or font: every screen that is open is built and painted
  /// again, since most of them read the colours without asking the theme.
  void _relook() {
    if (!mounted) return;
    setState(() {});
    redrawEverything();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crony',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: currentMode,
      home: Root(
          store: widget.store, session: widget.session, moodle: widget.moodle),
    );
  }
}

class Root extends StatefulWidget {
  const Root(
      {super.key,
      required this.store,
      required this.session,
      required this.moodle});
  final Moodle moodle;
  final Store store;
  final Session session;

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  /// Crony's first-visit note for each tab.
  static const _tips = [
    "I keep count so you don't have to. Your next class and anything that "
        'needs you sit right here.',
    'Each tube is a whole course. Keep the drink above the dashed line; '
        'the drops are classes you can still miss.',
    "Tap any upcoming class and I'll show you what skipping it does.",
    "Tap days on the calendar. I'll check them against every course.",
    'Search reads inside every saved PDF and slide, not just the file names.',
  ];

  Snapshot? snap;
  String? error;
  bool syncing = false;
  int tab = 0;
  List<Problem> problems = const [];
  Timer? _tick;
  int _unread = 0;
  final moodleKey = GlobalKey<MoodleTabState>();

  Store get store => widget.store;
  Session get session => widget.session;
  Moodle get moodle => widget.moodle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    snap = store.cached;
    if (snap != null) noteDayUsed(store.prefs);
    session.addListener(_onSession);
    pushArrived.addListener(_onPush);
    refresh();
    _taps = notificationTaps.stream.listen(_openFrom);
    openedFromNotification().then((p) {
      if (p != null) _openFrom(p);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _takeSheet();
      _recount();
    });
    // Reminders shown while the app is open, and the background check,
    // add to the bell's count: look again every minute.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      store.prefs.reload().then((_) => _recount());
    });
  }

  /// Rebuilds when the number on the bell changes.
  void _recount() {
    if (!mounted) return;
    final n = inboxUnread(store.prefs, DateTime.now());
    if (n != _unread) setState(() => _unread = n);
  }

  Future<void> _openInbox() async {
    final place = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => InboxScreen(prefs: store.prefs)));
    _recount();
    if (place != null) _openFrom(place);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_onSession);
    pushArrived.removeListener(_onPush);
    _taps?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  /// A timetable sheet opened with, or shared to, the app.
  Future<void> _takeSheet() async {
    try {
      final f = await takeSharedFile();
      if (f == null || !mounted) return;
      final found = await store.importSheet(f.$2);
      logEvent(store.prefs, 'sheet_import', '${found.length} classes');
      final old = snap;
      final s = store.cached;
      if (!mounted) return;
      setState(() {
        snap = s ?? snap;
        tab = 2;
      });
      if (s != null) await afterSync(store, old, s, alert: false);
      // The publisher's phone passes it on to the whole batch.
      var sent = '';
      if ((store.prefs.getString('pub_key') ?? '').isNotEmpty) {
        try {
          await publishTimetable(store.prefs);
          sent = ' Sent to the whole class.';
          logEvent(store.prefs, 'publish_ok', '${found.length} classes');
        } catch (e) {
          sent = ' Not sent to the class: ${errorText(e)}.';
          logEvent(store.prefs, 'publish_fail', errorLine(e));
        }
      }
      final first =
          found.map((c) => c.date).reduce((a, b) => a.isBefore(b) ? a : b);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Timetable added: ${found.length} classes from '
              '${shortDate(first)}. Reminders are set.$sent')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not read that file as a timetable. '
              '${errorText(e)}')));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving with the sign-in unfinished: note where, to learn why people
    // do not get through.
    if (state == AppLifecycleState.paused &&
        session.state == SessionState.needsLogin &&
        store.prefs.getBool('setup_done') == true) {
      logEvent(
          store.prefs,
          'login_left',
          session.loadError ??
              (session.where.isEmpty ? 'no page' : session.where));
      unawaited(flushLogs(store.prefs, force: true));
    }
    if (state != AppLifecycleState.resumed) return;
    // Coming back to the app shows the tab it was left on.
    if (session.state != SessionState.needsLogin) {
      countScreen(store.prefs, tabScreens[tab]);
      noteDayUsed(store.prefs);
    }
    _takeSheet();
    // Background checks may have saved newer data while the app was away.
    _checkHealth();
    store.prefs.reload().then((_) {
      if (!mounted) return;
      setState(() => snap = store.cached ?? snap);
      _recount();
      if (session.state == SessionState.needsLogin) return;
      if (snap == null ||
          DateTime.now().difference(snap!.syncedAt).inMinutes >= 15) {
        refresh();
      } else {
        _quickPull();
      }
    });
  }

  StreamSubscription<String>? _taps;

  /// Goes where a tapped notification points: "timetable", "course:12",
  /// "moodle" or "home".
  void _openFrom(String place) {
    if (!mounted) return;
    logEvent(store.prefs, 'opened_from', place);
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (place == 'timetable') {
      setState(() => tab = 2);
    } else if (place == 'menu') {
      setState(() => tab = 0);
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => MenuScreen(store: store)));
    } else if (place == 'moodle') {
      setState(() => tab = 4);
    } else if (place.startsWith('course:')) {
      setState(() => tab = 4);
      final id = int.tryParse(place.substring(7));
      MoodleCourse? course;
      for (final c in moodle.cachedCourses ?? const <MoodleCourse>[]) {
        if (c.id == id) course = c;
      }
      if (course != null) {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CourseScreen(moodle: moodle, course: course!)));
      }
    } else {
      setState(() => tab = 0);
    }
  }

  /// A push was handled while the app is open: show what it brought.
  void _onPush() {
    store.prefs.reload().then((_) {
      if (mounted) setState(() => snap = store.cached ?? snap);
      _recount();
    });
  }

  /// Every time the app comes to the front: messages, the shared timetable
  /// and updates from the server, without waiting for the next full refresh.
  Future<void> _quickPull() async {
    final s = snap;
    if (s == null) return;
    try {
      final merged = await withSharedTimetable(store, s, alert: false);
      await checkUpdate(store.prefs);
      if (!mounted) return;
      setState(() => snap = merged);
      if (!identical(merged, s)) {
        await afterSync(store, s, merged, alert: false);
      }
    } catch (_) {}
  }

  SessionState? _last;
  void _onSession() {
    final s = session.state;
    if (s == SessionState.signedIn && _last == SessionState.needsLogin) {
      store.prefs.setInt('signins', (store.prefs.getInt('signins') ?? 0) + 1);
      store.prefs.remove('bg_out');
      microsoftRemembers().then((stay) => logEvent(
          store.prefs,
          'signed_in',
          stay == null
              ? ''
              : stay
                  ? 'stays signed in'
                  : 'this session only'));
      refresh(); // the user has just signed in on screen
    }
    _last = s;
    if (mounted) setState(() {});
  }

  Future<void> refresh() async {
    if (syncing) return;
    setState(() {
      syncing = true;
      error = null;
    });
    logEvent(store.prefs, 'refresh', 'version $appVersion');
    try {
      final old = snap;
      var s = await store.sync(session.api);
      if (mounted) setState(() => snap = s);
      s = await withSharedTimetable(store, s, alert: false);
      if (mounted) setState(() => snap = s);
      await afterSync(store, old, s, alert: false);
      logEvent(store.prefs, 'sync_ok', '${s.next.length} classes ahead');
      unawaited(sendUsage(store.prefs));
      unawaited(store.prefs.remove('bg_out'));
      unawaited(initPush(store.prefs)); // the batch is known now
      unawaited(checkUpdate(store.prefs).then((_) {
        if (mounted) setState(() {});
      }));
      await _askPermissionOnce();
      // Once: how the student wants assignment reminders.
      if (mounted &&
          store.prefs.getBool('setup_done') == true &&
          store.prefs.getBool('asked_due') != true) {
        await store.prefs.setBool('asked_due', true);
        if (mounted) await askDueTimes(context, store);
      }
      _cheer(s);
      // Moodle in the same pass: deadlines for the timetable, reminders,
      // and it keeps the Moodle session alive.
      // With alerts: something added to Moodle is announced even when it is
      // found while the app is open.
      unawaited(checkMoodle(store, moodle, alert: true).then((_) {
        logEvent(store.prefs, 'moodle_ok');
        if (mounted) setState(() {});
        _recount();
      }).catchError((Object e) {
        logEvent(store.prefs, e is NotSignedIn ? 'need_login' : 'moodle_fail',
            e is NotSignedIn ? 'moodle' : errorLine(e));
      }).whenComplete(() => flushLogs(store.prefs, force: true)));
    } on NotSignedIn {
      // The sign-in screen takes over.
      logEvent(store.prefs, 'need_login', 'attendance');
    } catch (e) {
      logEvent(store.prefs, 'sync_fail', errorLine(e));
      if (mounted) setState(() => error = errorText(e));
      unawaited(flushLogs(store.prefs, force: true));
    } finally {
      if (mounted) setState(() => syncing = false);
      _recount();
    }
  }

  Future<void> _askPermissionOnce() => _checkHealth();

  /// Looks for phone settings that would stop reminders.
  Future<void> _checkHealth() async {
    try {
      final (_, p) = await checkHealth();
      final health = [for (final x in p) x.code].join(', ');
      if (store.prefs.getString('log_health') != health) {
        await store.prefs.setString('log_health', health);
        logEvent(store.prefs, 'health', health.isEmpty ? 'all fine' : health);
      }
      if (mounted) setState(() => problems = p);
    } catch (_) {}
  }

  /// Settings changed: recompute what depends on them.
  Future<void> settingsChanged() async {
    final s = store.cached ?? snap;
    setState(() => snap = s);
    if (s != null) await afterSync(store, s, s, alert: false);
    unawaited(checkMoodle(store, moodle, alert: true).catchError((_) {}));
  }

  /// A run of full days that has reached a milestone is cheered once.
  void _cheer(Snapshot s) {
    final streak = streakOf(s.sessions);
    final before = store.prefs.getInt('streak_cheered') ?? 0;
    final cheered = cheeredAfter(streak.days, before);
    if (cheered != before) store.prefs.setInt('streak_cheered', cheered);
    final hit = milestoneReached(streak.days, cheered);
    if (hit == null || !mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    store.prefs.setInt('streak_cheered', hit);
    logEvent(store.prefs, 'streak', '$hit days');
    cheerStreak(context, hit, streak);
  }

  Future<void> _startDemo() async {
    await startDemo(store.prefs);
    logEvent(store.prefs, 'demo');
    session.enterDemo();
  }

  Future<void> signOut() async {
    // Friends must not keep seeing a timetable from a signed-out phone.
    if (myCode(store.prefs) != null) {
      await stopSharing(store.prefs).catchError((_) {});
    }
    await stopDemo(store.prefs);
    await store.clear();
    await moodle.clear();
    await removeCalendar().catchError((_) {});
    store.calendarSync = false;
    setState(() => snap = null);
    await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    // The admin has stopped this version: only updating gets past.
    if (tooOld(store.prefs)) {
      return TooOldScreen(
          prefs: store.prefs,
          onChanged: () {
            if (mounted) setState(() {});
          });
    }
    // Straight after installing: the permissions reminders depend on.
    if (store.prefs.getBool('setup_done') != true) {
      return SetupScreen(onDone: () async {
        await store.prefs.setBool('setup_done', true);
        logEvent(store.prefs, 'setup_done');
        await _checkHealth();
        if (mounted) setState(() {});
      });
    }
    if (session.state == SessionState.needsLogin) {
      return LoginScreen(
          session: session, prefs: store.prefs, onDemo: _startDemo);
    }
    final s = snap;
    final notice = currentNotice(store.prefs, DateTime.now());
    final update = knownUpdate(store.prefs);
    Widget needData(Widget Function(Snapshot) build) => s == null
        ? Center(
            child: error != null
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    EmptyNote(
                        icon: Icons.cloud_off_outlined,
                        title: 'Could not load your attendance',
                        text: error),
                    FilledButton(
                        onPressed: refresh, child: const Text('Try again')),
                  ])
                : const LoadingNote('Getting your attendance...'),
          )
        : Column(children: [
            if (demoMode)
              const Strip(
                icon: Icons.visibility_outlined,
                text: 'Demo with a sample student. Sign out in Settings to '
                    'use your own account.',
              ),
            if (update != null)
              Strip(
                icon: Icons.system_update_outlined,
                text: 'Version ${update.version} is ready.'
                    '${update.notes.isEmpty ? '' : ' ${update.notes}'}',
                action: 'Update',
                filled: true,
                onAction: () => runUpdate(context, store.prefs, update),
              ),
            if (notice != null)
              Strip(
                icon: Icons.campaign_outlined,
                text: notice.body.isEmpty
                    ? notice.title
                    : '${notice.title}\n${notice.body}',
                action: 'Close',
                onAction: () async {
                  await store.prefs.setInt('notice_closed', notice.id);
                  if (mounted) setState(() {});
                },
              ),
            if (askForRating(store.prefs))
              Strip(
                icon: Icons.star_outline,
                text: 'Is Crony useful? A rating on Google Play helps '
                    'other students find it.',
                action: 'Rate',
                onAction: () async {
                  logEvent(store.prefs, 'rate', 'today');
                  await ratingDone(store.prefs);
                  if (mounted) setState(() {});
                  try {
                    await openPlayPage();
                  } catch (_) {}
                },
              ),
            if (problems.isNotEmpty &&
                (store.remindClasses || store.notifyMoodle))
              Strip(
                icon: Icons.notifications_off_outlined,
                color: Tone.of(context).bad,
                text: problems.length == 1
                    ? '${problems.first.title}. Reminders may not arrive.'
                    : '${problems.first.title}, and '
                        '${problems.length - 1} more to allow. Reminders '
                        'may not arrive.',
                // One tap asks Android for the first thing missing; the
                // strip stays, with the next one, until all are allowed.
                action: problems.first.button,
                onAction: () async {
                  logEvent(store.prefs, 'health_fix', problems.first.code);
                  try {
                    await problems.first.fix();
                  } catch (_) {}
                  await _checkHealth();
                },
              ),
            if (error != null)
              Strip(
                icon: Icons.cloud_off_outlined,
                color: Tone.of(context).warn,
                text: error == collegeDownText
                    ? '$error Showing your last saved data.'
                    : 'Showing saved data. Could not refresh: $error',
                action: 'Retry',
                onAction: refresh,
              ),
            Expanded(child: build(s)),
          ]);

    final now = DateTime.now();
    final shown = snap;
    final synced = shown?.syncedAt;
    final (title, subtitle) = switch (tab) {
      0 => (
          longDay(now),
          syncing
              ? 'Updating from the portal'
              : synced == null
                  ? null
                  : 'Updated ${DateUtils.isSameDay(synced, now) ? '' : '${fmtDate(synced)}, '}${hhmm(synced)} from the portal'
        ),
      1 => ('Register', '${store.minPct}% needed in every course'),
      2 => ('Timetable', null),
      3 => ('Plan leave', null),
      _ => ('Moodle', null),
    };
    final below = shown != null &&
        shown.courses.any((c) => statusColor(c, store.minPct) == bad);
    final tight = shown != null &&
        shown.courses.any((c) => statusColor(c, store.minPct) == warn);

    Widget attendance(Snapshot s, {bool register = false}) => AttendanceTab(
          register: register,
          snap: s,
          minPct: store.minPct,
          onRefresh: refresh,
          fixEmail: store.fixEmail,
          leaveCount:
              absences(s).where((x) => store.leaves.containsKey(x.id)).length,
          onOpenTimetable: () => setState(() => tab = 2),
          onOpenRegister: () => setState(() => tab = 1),
          free: FreeCard(
              store: store,
              snap: s,
              onChanged: () {
                if (mounted) setState(() {});
              }),
          exams:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            RoleCard(store: store, snap: s),
            PollsCard(store: store),
            MenuCard(
                store: store,
                onChanged: () {
                  if (mounted) setState(() {});
                }),
            ExamsCard(
                store: store,
                snap: s,
                onChanged: () {
                  if (mounted) setState(() {});
                }),
            MyRemindersCard(
                store: store,
                onChanged: () {
                  if (mounted) setState(() {});
                }),
            TermCard(events: store.calendar),
          ]),
          shortNames: store.shortNames,
          onShortName: (c, v) {
            store.setShortName(c.name, v);
            settingsChanged(); // reminders and widget use the new name
          },
          onOpenLeave: () async {
            await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => LeaveLogScreen(
                        store: store, snap: s, minPct: store.minPct)));
            if (mounted) setState(() {});
          },
          onEditTotal: (c, total) {
            store.setTotal(c.id, total);
            setState(() => snap = store.cached ?? snap);
          },
        );

    return Scaffold(
      appBar: AppBar(
        bottom: const LiquidEdge(),
        toolbarHeight: 76,
        titleSpacing: 20,
        title: BigTitle(title, subtitle: subtitle),
        actions: [
          if (tab == 0 && shown != null)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Crony(
                  mood: below
                      ? Mood.worried
                      : tight
                          ? Mood.idle
                          : Mood.happy,
                  size: 34,
                  play: true),
            ),
          InboxBell(unread: _unread, onPressed: _openInbox),
          if (tab != 0)
            IconButton(
              tooltip: 'Refresh',
              onPressed: syncing
                  ? null
                  : () {
                      refresh();
                      moodleKey.currentState?.load();
                    },
              icon: syncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                        store: store,
                        onChanged: settingsChanged,
                        onSignOut: signOut))),
          ),
        ],
      ),
      body: Stack(children: [
        Positioned.fill(
            child: TabTurn(
          index: tab,
          child: switch (tab) {
            0 => needData((s) => attendance(s)),
            1 => needData((s) => attendance(s, register: true)),
            2 => needData((s) => TimetableTab(
                snap: s,
                minPct: store.minPct,
                fixEmail: store.fixEmail,
                exams: store.allExams(s.courses),
                calendar: store.calendar,
                shortNames: store.shortNames,
                onOpenDeadline: (d) {
                  if (d.url.isEmpty) return;
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WebPage(
                              title: d.name, url: d.url, moodle: moodle)));
                },
                deadlines: moodle.cachedDeadlines ?? const [])),
            3 => needData((s) => PlanTab(
                snap: s,
                minPct: store.minPct,
                calendar: store.calendar,
                shortNames: store.shortNames)),
            _ => MoodleTab(key: moodleKey, moodle: moodle),
          },
        )),
        if ((s != null || tab == 4) && store.prefs.getBool('tip_$tab') != true)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: CronyTip(
                key: ValueKey('tip$tab'),
                text: _tips[tab],
                onDone: () async {
                  await store.prefs.setBool('tip_$tab', true);
                  if (mounted) setState(() {});
                }),
          ),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) {
          if (i != tab) {
            tick();
            countScreen(store.prefs, tabScreens[i]);
          }
          setState(() => tab = i);
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today),
              label: 'Today'),
          NavigationDestination(
              icon: Icon(Icons.view_week_outlined),
              selectedIcon: Icon(Icons.view_week),
              label: 'Register'),
          NavigationDestination(
              icon: Icon(Icons.schedule_outlined),
              selectedIcon: Icon(Icons.schedule),
              label: 'Timetable'),
          NavigationDestination(
              icon: Icon(Icons.event_busy_outlined),
              selectedIcon: Icon(Icons.event_busy),
              label: 'Leave'),
          NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: 'Moodle'),
        ],
      ),
    );
  }
}

class LoginScreen extends StatelessWidget {
  const LoginScreen(
      {super.key,
      required this.session,
      required this.prefs,
      required this.onDemo});
  final Session session;
  final VoidCallback onDemo;
  final SharedPreferences prefs;

  void _help(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final t = Theme.of(ctx);
        Widget line(IconData icon, String text) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: t.colorScheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: t.textTheme.bodyMedium)),
              ]),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SheetHead('Trouble signing in?'),
                  line(
                      Icons.school_outlined,
                      'Crony works with an IIM Mumbai student account: the '
                      'same Microsoft sign-in you use for Moodle.'),
                  line(
                      Icons.alternate_email,
                      'Type your full college email address, then your '
                      'college password. Crony never sees the password.'),
                  line(
                      Icons.wifi_off_outlined,
                      'A blank or broken page usually means the internet '
                      'dropped or the college site is down. Start again in a '
                      'minute.'),
                  const SizedBox(height: 4),
                  FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        session.restartLogin();
                      },
                      child: const Text('Start again')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => WebPage(
                                    title: 'Tell us what went wrong',
                                    url:
                                        '$apiBase/ideas?user=${installId(prefs)}')));
                      },
                      child: const Text('Tell us what went wrong')),
                ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Signed in on this phone before: Microsoft did not keep the sign-in.
    final again = (prefs.getInt('signins') ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(
        bottom: const LiquidEdge(),
        toolbarHeight: 76,
        titleSpacing: 20,
        title: BigTitle(again ? 'Sign in again' : 'Sign in once',
            subtitle: 'Your IIM Mumbai Microsoft account'),
        actions: [
          IconButton(
            tooltip: 'Start the sign-in again',
            onPressed: session.restartLogin,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: Column(children: [
        Strip(
          icon: again ? Icons.priority_high : Icons.lock_outline,
          filled: again,
          text: again
              ? 'Microsoft did not keep your last sign-in. This time, when '
                  'it asks "Stay signed in?", choose Yes, and Crony will not '
                  'ask again.'
              : 'Sign in with your IIM Mumbai Microsoft account. Choose '
                  '"Yes" when asked to stay signed in, so you only do this '
                  'once. Your password goes only to Microsoft.',
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => session.loadError == null
                ? WebViewWidget(controller: session.controller)
                : Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const EmptyNote(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not open the sign-in page',
                          text: 'Check your internet connection. If it is '
                              'fine, the college site may be down for a '
                              'while.'),
                      FilledButton(
                          onPressed: session.restartLogin,
                          child: const Text('Try again')),
                    ]),
                  ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextButton.icon(
                onPressed: () => _help(context),
                icon: const Icon(Icons.help_outline),
                label: const Text('Trouble signing in?'),
              ),
              TextButton.icon(
                onPressed: onDemo,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('No IIM Mumbai account? Try the demo'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
