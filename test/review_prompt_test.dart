import 'dart:io';

import 'package:fixtura/models/match.dart';
import 'package:fixtura/services/review_prompt.dart';
import 'package:fixtura/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  List<MatchModel> played(int count, {bool bye = false}) => List.generate(
        count,
        (i) => MatchModel(
          tournamentId: 1,
          homeTeamId: 1,
          awayTeamId: bye ? null : 2,
          isPlayed: true,
          roundNumber: 1,
          roundName: 'Round 1',
        ),
      );

  Future<bool> due(int matches, {bool completed = false, bool bye = false, DateTime? now}) => ReviewPrompt.isDue(
        hasCompletedTournament: completed,
        matches: played(matches, bye: bye),
        now: now,
      );

  test('waits for real use', () async {
    expect(await due(0), isFalse);
    expect(await due(4), isFalse);
    expect(await due(9, bye: true), isFalse);
    expect(await due(5), isTrue);
    expect(await due(1, completed: true), isTrue);
  });

  test('leaves a week between asks and gives up after three', () async {
    var now = DateTime(2027);
    for (var i = 0; i < ReviewPrompt.maxAsks; i++) {
      expect(await due(5, now: now), isTrue);
      await ReviewPrompt.recordAsked(now: now);
      expect(await due(5, now: now.add(const Duration(days: 6))), isFalse);
      now = now.add(ReviewPrompt.waitBetweenAsks);
    }
    expect(await due(5, now: now), isFalse);
  });

  test('never asks again once the user declines', () async {
    await ReviewPrompt.stopAsking();
    expect(await due(20, completed: true), isFalse);
  });

  test('the version shown in Settings matches pubspec.yaml', () {
    final version = RegExp(r'^version: ([\d.]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1);
    expect(const SettingsScreen().appVersion, 'v$version');
  });
}
