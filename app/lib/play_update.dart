// Updates through Google Play's own in-app update screen (Play build on
// Android only). Play Store updates apps by itself too, but only when it
// gets round to it; this asks the student as soon as a new version is out.
//
// Normal case: Play's "Update available" sheet (a flexible update). If the
// student agrees, it downloads in the background while Crony keeps working,
// then a bar offers to restart into the new version.
// When the admin has stopped this version (see tooOld), Play's full-screen
// update runs instead (an immediate update).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'log.dart';
import 'update.dart';

/// Whether this copy can update through Play.
bool get playUpdates => playStore && Platform.isAndroid;

/// The newer version Play has, or null (no update, no Play, no connection).
Future<AppUpdateInfo?> playUpdateInfo() async {
  if (!playUpdates) return null;
  try {
    final i = await InAppUpdate.checkForUpdate();
    final there = i.updateAvailability == UpdateAvailability.updateAvailable ||
        i.updateAvailability ==
            UpdateAvailability.developerTriggeredUpdateInProgress;
    return there ? i : null;
  } catch (_) {
    return null;
  }
}

/// Hours between two offers of the same version, so "No thanks" is not
/// followed by the same sheet every time the app opens.
const playAskEvery = Duration(hours: 24);

/// Whether to show Play's sheet for [code] now.
bool shouldOfferPlayUpdate(SharedPreferences prefs, int code, DateTime now) {
  final last = (prefs.getString('play_upd_asked') ?? '').split('|');
  if (last.length != 2 || last[0] != '$code') return true;
  final at = DateTime.tryParse(last[1]);
  return at == null || now.difference(at) >= playAskEvery;
}

/// Offers Play's update sheet when a new version is out (at most once a day
/// per version, unless [force]). Returns true when the new version has
/// downloaded and only needs [restartIntoPlayUpdate].
Future<bool> offerPlayUpdate(SharedPreferences prefs,
    {bool force = false}) async {
  final i = await playUpdateInfo();
  if (i == null) return false;
  if (i.installStatus == InstallStatus.downloaded) return true;
  final code = i.availableVersionCode ?? 0;
  final now = DateTime.now();
  if (!force && !shouldOfferPlayUpdate(prefs, code, now)) return false;
  if (!i.flexibleUpdateAllowed) return false;
  await prefs.setString('play_upd_asked', '$code|${now.toIso8601String()}');
  try {
    final r = await InAppUpdate.startFlexibleUpdate();
    logEvent(prefs, 'play_update', '$code ${r.name}');
    return r == AppUpdateResult.success;
  } catch (e) {
    logEvent(prefs, 'play_update_fail', errorLine(e));
    return false;
  }
}

/// The bar shown once the new version has downloaded.
const readySnack = SnackBar(
    duration: Duration(days: 1),
    content: Text('The new version of Crony is ready.'),
    action: SnackBarAction(label: 'Restart', onPressed: restartIntoPlayUpdate));

/// Installs the downloaded update; Android restarts Crony into it.
Future<void> restartIntoPlayUpdate() async {
  try {
    await InAppUpdate.completeFlexibleUpdate();
  } catch (_) {}
}

/// For a stopped version: Play's full-screen update. Returns false when
/// Play could not run it (then open the Play Store page instead).
Future<bool> playUpdateNow(SharedPreferences prefs) async {
  final i = await playUpdateInfo();
  if (i == null || !i.immediateUpdateAllowed) return false;
  try {
    final r = await InAppUpdate.performImmediateUpdate();
    logEvent(prefs, 'play_update', 'now ${r.name}');
    return r != AppUpdateResult.inAppUpdateFailed;
  } catch (e) {
    logEvent(prefs, 'play_update_fail', errorLine(e));
    return false;
  }
}
