// The copy from the website gets no more versions: Crony is on Google Play
// now. On an Android phone with the website's copy, this screen stands in
// for the whole app and sends the student to Play.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'log.dart';
import 'mascot.dart';
import 'rate.dart';
import 'theme.dart';
import 'update.dart';

/// True for the website's copy on Android. The Play build and the iPhone
/// build go on as before.
bool websiteCopy({bool play = playStore, bool? android}) =>
    !play && (android ?? Platform.isAndroid);

class MovedToPlayScreen extends StatefulWidget {
  const MovedToPlayScreen({super.key, required this.prefs});
  final SharedPreferences prefs;

  @override
  State<MovedToPlayScreen> createState() => _MovedToPlayScreenState();
}

class _MovedToPlayScreenState extends State<MovedToPlayScreen> {
  @override
  void initState() {
    super.initState();
    logEvent(widget.prefs, 'moved_to_play', appVersion);
  }

  Future<void> _open() async {
    logEvent(widget.prefs, 'moved_to_play_tap');
    try {
      await openPlayPage();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not open Google Play. Search for Crony in '
              'the Play Store.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final p = TextStyle(
        fontSize: 16, height: 1.45, color: t.colorScheme.onSurfaceVariant);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Spacer(),
            const Crony(mood: Mood.happy, size: 96, play: true),
            const SizedBox(height: 20),
            Text('Crony has moved to Google Play.',
                style: Brand.hand(37, height: 1.05)),
            const SizedBox(height: 14),
            Text(
                'This copy came from the website and gets no more '
                'updates. Install Crony from Google Play and sign in '
                'there once.',
                style: p),
            const SizedBox(height: 10),
            Text(
                'Then remove this copy, or every alert will come '
                'twice.',
                style: p),
            const Spacer(flex: 2),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _open,
                icon: const Icon(Icons.shop_outlined),
                label: const Text('Get Crony on Google Play'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
