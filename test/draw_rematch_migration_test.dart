import 'dart:io';
import 'dart:math';

import 'package:fixtura/models/match.dart';
import 'package:fixtura/models/tournament.dart';
import 'package:fixtura/providers/tournament_provider.dart';
import 'package:fixtura/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late TournamentProvider provider;

  // A database as version 1.2.0 (schema 5) left it, with one finished final.
  Future<void> writeVersion5(String path) async {
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE tournaments (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
            type TEXT NOT NULL, legs INTEGER NOT NULL DEFAULT 1, points_for_win INTEGER NOT NULL DEFAULT 3,
            points_for_draw INTEGER NOT NULL DEFAULT 1, points_for_loss INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'active', use_roulette INTEGER NOT NULL DEFAULT 0,
            roulette_pool TEXT, roulette_unique INTEGER NOT NULL DEFAULT 1,
            roulette_round_unique INTEGER NOT NULL DEFAULT 1, group_count INTEGER NOT NULL DEFAULT 0,
            qualifiers_per_group INTEGER NOT NULL DEFAULT 0)''');
          await db.execute('''CREATE TABLE teams (id INTEGER PRIMARY KEY AUTOINCREMENT, tournament_id INTEGER NOT NULL,
            name TEXT NOT NULL, color_hex TEXT, assigned_team TEXT, group_index INTEGER)''');
          await db.execute('''CREATE TABLE roulette_assignments (id INTEGER PRIMARY KEY AUTOINCREMENT,
            tournament_id INTEGER NOT NULL, team_id INTEGER NOT NULL, round_number INTEGER NOT NULL,
            assigned_team TEXT NOT NULL, UNIQUE(tournament_id, team_id, round_number) ON CONFLICT REPLACE)''');
          await db.execute('''CREATE TABLE matches (id INTEGER PRIMARY KEY AUTOINCREMENT, tournament_id INTEGER NOT NULL,
            home_team_id INTEGER, away_team_id INTEGER, home_score INTEGER, away_score INTEGER,
            is_played INTEGER NOT NULL DEFAULT 0, round_number INTEGER NOT NULL, round_name TEXT NOT NULL,
            bracket_pos INTEGER, next_match_id INTEGER, next_match_is_home INTEGER, group_index INTEGER)''');
          await db.insert('tournaments', {'name': 'Old Cup', 'type': 'knockout', 'created_at': '2026-01-01T00:00:00'});
          await db.insert('teams', {'tournament_id': 1, 'name': 'Ali'});
          await db.insert('teams', {'tournament_id': 1, 'name': 'Bob'});
          await db.insert('matches', {
            'tournament_id': 1, 'home_team_id': 1, 'away_team_id': 2, 'home_score': 3, 'away_score': 2,
            'is_played': 1, 'round_number': 1, 'round_name': 'Final', 'bracket_pos': 0,
          });
        },
      ),
    );
    await db.close();
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('fixtura_draw_test');
    await databaseFactory.setDatabasesPath(dir.path);
    await writeVersion5(p.join(dir.path, 'fixtura.db'));
  });

  setUp(() => provider = TournamentProvider());

  Future<int> create({
    TournamentType type = TournamentType.knockout,
    int players = 8,
    bool randomDraw = false,
    int seed = 1,
    int groups = 0,
  }) async {
    final id = await provider.createTournament(
      name: 'Cup', type: type, legs: 1,
      teamNames: List.generate(players, (i) => 'P$i'),
      groupCount: groups, qualifiersPerGroup: groups == 0 ? 0 : 1,
      randomDraw: randomDraw, random: Random(seed),
    );
    await provider.loadTournamentDetails(id!);
    return id;
  }

  String name(int? id) => provider.activeTeams.where((t) => t.id == id).firstOrNull?.name ?? '-';
  List<MatchModel> round(int n) => provider.activeMatches.where((m) => m.roundNumber == n).toList();
  List<String> pairs() => [for (final m in round(1)) '${name(m.homeTeamId)}v${name(m.awayTeamId)}'];

  // Must run first: it opens the database written by the previous version.
  test('updating from 1.2.0 keeps old results and can store penalties', () async {
    await provider.loadAllTournaments();
    final old = provider.tournaments.single;
    await provider.loadTournamentDetails(old.id!);
    final finalMatch = provider.activeMatches.single;
    expect([finalMatch.homeScore, finalMatch.awayScore, finalMatch.hasPenalties], [3, 2, false]);
    expect(name(provider.championTeamId), 'Ali');

    await provider.updateMatchScore(finalMatch.id!, 2, 2, homePenalties: 3, awayPenalties: 4);
    expect(name(provider.championTeamId), 'Bob');
    expect(provider.activeTournament!.status, 'completed');
  });

  group('after a clean start', () {
    setUp(() => provider.clearAllTournaments());

    test('without a random draw the typed order is kept', () async {
      await create();
      expect(pairs(), ['P0vP4', 'P1vP5', 'P2vP6', 'P3vP7']);
    });

    test('a random draw changes the matchups and loses nobody', () async {
      final seen = <String>{};
      for (var seed = 0; seed < 5; seed++) {
        await create(randomDraw: true, seed: seed);
        seen.add(pairs().join(' '));
        final drawn = {for (final m in round(1)) ...[name(m.homeTeamId), name(m.awayTeamId)]};
        expect(drawn, {for (var i = 0; i < 8; i++) 'P$i'});
      }
      expect(seen.length, 5);
    });

    test('a random group draw keeps the groups even', () async {
      await create(type: TournamentType.groupsKnockout, players: 9, groups: 4, randomDraw: true, seed: 3);
      final sizes = [for (var g = 0; g < 4; g++) provider.activeTeams.where((t) => t.groupIndex == g).length];
      expect(sizes, [3, 2, 2, 2]);
    });

    test('penalties send the right player on, and a new winner clears the next round', () async {
      await create(players: 4);
      final [semi1, semi2] = round(1);
      await provider.updateMatchScore(semi1.id!, 1, 1, homePenalties: 5, awayPenalties: 4);
      await provider.updateMatchScore(semi2.id!, 1, 0);
      expect(round(2).single.homeTeamId, semi1.homeTeamId);
      await provider.updateMatchScore(round(2).single.id!, 0, 0, homePenalties: 2, awayPenalties: 1);

      // Same winner: no warning. Other winner: the final is cleared.
      expect(provider.laterMatchClearedBy(semi1, 1, 1, homePenalties: 3, awayPenalties: 2), isNull);
      expect(provider.laterMatchClearedBy(semi1, 1, 1, homePenalties: 2, awayPenalties: 3)?.id, round(2).single.id);

      await provider.updateMatchScore(semi1.id!, 1, 1, homePenalties: 2, awayPenalties: 3);
      final finalMatch = round(2).single;
      expect(finalMatch.homeTeamId, semi1.awayTeamId);
      expect([finalMatch.isPlayed, finalMatch.hasPenalties], [false, false]);
    });

    test('penalties are dropped for a decided score and for league matches', () async {
      await create(players: 2);
      await provider.updateMatchScore(round(1).single.id!, 1, 1, homePenalties: 1, awayPenalties: 0);
      await provider.updateMatchScore(round(1).single.id!, 2, 1, homePenalties: 1, awayPenalties: 0);
      expect(round(1).single.hasPenalties, isFalse);

      await create(type: TournamentType.roundRobin, players: 2);
      await provider.updateMatchScore(round(1).single.id!, 1, 1, homePenalties: 1, awayPenalties: 0);
      expect(round(1).single.hasPenalties, isFalse);
    });

    test('a backup keeps penalties', () async {
      await create(players: 2);
      await provider.updateMatchScore(round(1).single.id!, 1, 1, homePenalties: 4, awayPenalties: 5);
      final json = await BackupService().exportJson();
      await provider.clearAllTournaments();
      await BackupService().importJson(json);
      await provider.loadAllTournaments();
      await provider.loadTournamentDetails(provider.tournaments.single.id!);
      expect([round(1).single.homePenalties, round(1).single.awayPenalties], [4, 5]);
      expect(name(provider.championTeamId), 'P1');
    });

    test('a rematch copies players and rules, not results', () async {
      final id = await provider.createTournament(
        name: 'Ligue', type: TournamentType.roundRobin, legs: 2, teamNames: ['A', 'B', 'C'],
        pointsWin: 2, pointsDraw: 1, pointsLoss: 0,
        useRoulette: true, roulettePool: ['PSG', 'OM', 'OL'], rouletteUnique: true, rouletteRoundUnique: false,
      );
      await provider.loadTournamentDetails(id!);
      await provider.setRouletteAssignment(provider.activeTeams.first.id!, 1, 'PSG');
      for (final m in provider.activeMatches.where((m) => !m.isPlayed).toList()) {
        await provider.updateMatchScore(m.id!, 1, 0);
      }

      final rematchId = await provider.createRematch(id);
      await provider.loadTournamentDetails(rematchId!);
      final t = provider.activeTournament!;
      expect(t.name, 'Ligue #2');
      expect([t.type, t.legs, t.pointsForWin, t.status], [TournamentType.roundRobin, 2, 2, 'active']);
      expect([t.useRoulette, t.roulettePool.length, t.rouletteRoundUnique], [true, 3, false]);
      expect(provider.activeTeams.map((x) => x.name), ['A', 'B', 'C']);
      expect(provider.championTeamId, isNull);
      expect(provider.getRouletteAssignmentForTeamRound(provider.activeTeams.first.id!, 1), isNull);

      // The original is untouched
      await provider.loadTournamentDetails(id);
      expect(provider.activeTournament!.status, 'completed');
      expect(await provider.createRematch(999999), isNull);
    });
  });
}
