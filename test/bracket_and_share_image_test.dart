import 'dart:io';
import 'dart:ui' as ui;

import 'package:fixtura/l10n/app_localizations.dart';
import 'package:fixtura/models/match.dart';
import 'package:fixtura/models/tournament.dart';
import 'package:fixtura/providers/tournament_provider.dart';
import 'package:fixtura/screens/draw_reveal_screen.dart';
import 'package:fixtura/screens/tournament_details_screen.dart';
import 'package:fixtura/widgets/bracket_view.dart';
import 'package:fixtura/widgets/champion_banner.dart';
import 'package:fixtura/widgets/results_card.dart';
import 'package:fixtura/widgets/score_entry_dialog.dart';
import 'package:fixtura/widgets/share_results_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late TournamentProvider provider;
  // Set FIXTURA_SHOTS to a folder to also save what these tests draw
  final shots = Platform.environment['FIXTURA_SHOTS'];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('fixtura_bracket_test');
    await databaseFactory.setDatabasesPath(dir.path);
    // Real fonts, so that layout errors here are real ones
    for (final (family, file) in [('RobotoMono', 'RobotoMono-Regular'), ('BebasNeue', 'BebasNeue-Regular')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
  });

  setUp(() async {
    provider = TournamentProvider();
    await provider.clearAllTournaments();
  });

  Future<int> create(TournamentType type, int players, {int groups = 0}) async {
    final id = await provider.createTournament(
      name: 'Friday Night Cup', type: type, legs: 1,
      teamNames: List.generate(players, (i) => 'Player ${i + 1}'),
      groupCount: groups, qualifiersPerGroup: groups == 0 ? 0 : 2,
    );
    await provider.loadTournamentDetails(id!);
    return id;
  }

  // Plays every match that has two players, round after round. The first of
  // each bracket round goes to penalties.
  Future<void> playAll() async {
    MatchModel? next() =>
        provider.activeMatches.where((m) => !m.isPlayed && m.homeTeamId != null && m.awayTeamId != null).firstOrNull;
    for (var m = next(); m != null; m = next()) {
      final shootout = m.groupIndex == null && m.bracketPos == 0;
      await provider.updateMatchScore(m.id!, 2, shootout ? 2 : 1, homePenalties: 4, awayPenalties: 3);
    }
  }

  Future<void> show(WidgetTester tester, Widget home, {String locale = 'en'}) async {
    tester.view.physicalSize = const Size(402 * 3, 874 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<Uint8List> capture(WidgetTester tester, Finder finder, String name) async {
    final png = (await tester.runAsync(() => capturePng(tester.renderObject<RenderRepaintBoundary>(finder))))!;
    if (shots != null) File('$shots/$name.png').writeAsBytesSync(png);
    return png;
  }

  Finder boundaryOf(Type type) => find.ancestor(of: find.byType(type), matching: find.byType(RepaintBoundary)).first;

  testWidgets('a knockout has a bracket tab instead of a table, and a match opens its score sheet', (tester) async {
    final id = (await tester.runAsync(() => create(TournamentType.knockout, 6)))!;
    await show(tester, TournamentDetailsScreen(tournamentId: id));
    expect(find.text('STANDINGS'), findsNothing);

    await tester.tap(find.text('BRACKET'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('QUARTER-FINALS'), findsOneWidget);
    expect(find.text('FINAL'), findsOneWidget);
    expect(find.text('BYE'), findsNWidgets(2), reason: '6 players leave 2 byes');

    await tester.tap(find.text('Player 1'));
    await tester.pumpAndSettle();
    expect(find.byType(ScoreEntryDialog), findsOneWidget);
  });

  for (final locale in ['en', 'ar']) {
    testWidgets('the first round starts at the reading edge ($locale)', (tester) async {
      final id = (await tester.runAsync(() async {
        final id = await create(TournamentType.knockout, 16);
        await playAll();
        return id;
      }))!;
      await show(tester, TournamentDetailsScreen(tournamentId: id), locale: locale);
      final l10n = await AppLocalizations.delegate.load(Locale(locale));
      await tester.tap(find.text(l10n.bracketTab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final first = tester.getCenter(find.text(l10n.roundOf(16).toUpperCase()));
      final last = tester.getCenter(find.text(l10n.finalRound.toUpperCase()));
      expect(first.dx, inInclusiveRange(0, 402), reason: 'the first round is on screen');
      expect(locale == 'ar' ? last.dx < first.dx : last.dx > first.dx, isTrue);
    });
  }

  testWidgets('groups + knockout has both tabs; a finished one shows the champion and a rematch', (tester) async {
    final id = (await tester.runAsync(() async {
      final id = await create(TournamentType.groupsKnockout, 8, groups: 2);
      await playAll();
      return id;
    }))!;
    await show(tester, TournamentDetailsScreen(tournamentId: id));
    expect(find.text('STANDINGS'), findsOneWidget);
    expect(find.text('BRACKET'), findsOneWidget);
    expect(find.byType(ChampionBanner), findsOneWidget);
    expect(find.textContaining('4 – 3 pens'), findsOneWidget);

    await tester.tap(find.text('REMATCH'));
    for (var i = 0; i < 40 && find.byType(DrawRevealScreen).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('THE DRAW'), findsOneWidget);
    expect(find.text('?'), findsWidgets, reason: 'names are still hidden');

    await tester.tap(find.text('SKIP'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('?'), findsNothing);
    expect(find.text('START PLAYING'), findsOneWidget);
    expect(provider.activeTournament!.name, 'Friday Night Cup #2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a match still to be drawn cannot be opened', (tester) async {
    final opened = <MatchModel>[];
    await tester.runAsync(() => create(TournamentType.knockout, 4));
    await show(tester, Scaffold(
      body: BracketView(matches: provider.activeMatches, teams: provider.activeTeams, onMatchTap: opened.add),
    ));
    await tester.tap(find.text('TBD').first);
    expect(opened, isEmpty);
    await tester.tap(find.text('Player 1'));
    expect(opened.single.roundNumber, 1);
  });

  for (final (label, type, players, groups, play, locale) in [
    ('league', TournamentType.roundRobin, 5, 0, true, 'en'),
    ('league_ar', TournamentType.roundRobin, 4, 0, true, 'ar'),
    ('bracket', TournamentType.knockout, 8, 0, true, 'en'),
    ('bracket_ar', TournamentType.knockout, 8, 0, true, 'ar'),
    ('bracket_64', TournamentType.knockout, 64, 0, true, 'fr'),
    ('groups_open', TournamentType.groupsKnockout, 8, 2, false, 'es'),
  ]) {
    testWidgets('the share sheet draws a picture: $label', (tester) async {
      await tester.runAsync(() async {
        await create(type, players, groups: groups);
        if (play) await playAll();
      });
      await show(tester, Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ShareResultsSheet(
            tournament: provider.activeTournament!,
            teams: provider.activeTeams,
            matches: provider.activeMatches,
          ),
        ),
      ), locale: locale);
      expect(tester.takeException(), isNull);

      final png = await capture(tester, boundaryOf(ResultsCard), label);
      final image = (await tester.runAsync(() async => (await (await ui.instantiateImageCodec(png)).getNextFrame()).image))!;
      expect(image.width, greaterThan(300));
      expect(image.height <= 4096 && image.width <= 4096, isTrue, reason: '${image.width}x${image.height}');
    });
  }
}
