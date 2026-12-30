import 'package:fixtura/l10n/app_localizations_en.dart';
import 'package:fixtura/logic/share_text.dart';
import 'package:fixtura/logic/tournament_rules.dart';
import 'package:fixtura/models/match.dart';
import 'package:fixtura/models/team.dart';
import 'package:fixtura/models/tournament.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<Team> players(String names) => [
        for (final (i, n) in names.split('').indexed) Team(id: i + 1, tournamentId: 1, name: n),
      ];

  // "A 2-1 B" style results; ids follow the order of [teams]
  List<MatchModel> results(List<Team> teams, List<String> lines) {
    int id(String name) => teams.firstWhere((t) => t.name == name).id!;
    return [
      for (final line in lines)
        () {
          final [home, score, away] = line.split(' ');
          final [h, a] = score.split('-').map(int.parse).toList();
          return MatchModel(
            tournamentId: 1,
            homeTeamId: id(home),
            awayTeamId: id(away),
            homeScore: h,
            awayScore: a,
            isPlayed: true,
            roundNumber: 1,
            roundName: 'Round 1',
          );
        }(),
    ];
  }

  String order(List<Team> teams, List<String> lines) =>
      computeStandings(teams, results(teams, lines), 3, 1, 0).map((s) => s.team.name).join();

  group('head-to-head', () {
    test('beats the alphabet when two players have the same record', () {
      // A and B: 3 points, 1 scored, 1 conceded each. B won their match.
      expect(order(players('ABCD'), ['B 1-0 A', 'A 1-0 C', 'D 1-0 B', 'C 0-0 D']), 'DBAC');
    });

    test('comes after goal difference and goals scored', () {
      // B beat A, but A has the better goal difference
      expect(order(players('ABCD'), ['B 1-0 A', 'A 5-0 C', 'D 1-0 B']).startsWith('A'), isTrue);
    });

    test('a perfect circle falls back to names', () {
      expect(order(players('CAB'), ['A 1-0 B', 'B 1-0 C', 'C 1-0 A']), 'ABC');
    });

    test('players still level are compared again among themselves', () {
      // A, B and C have the same record. Their own three matches separate C but
      // leave A and B level, and B won the match between those two.
      expect(order(players('ABCD'), ['A 0-2 B', 'A 3-1 C', 'A 3-3 D', 'B 1-3 C', 'B 3-3 D', 'C 2-2 D']), 'CBAD');
    });

    test('does not depend on the order players are listed in', () {
      final lines = ['B 1-0 A', 'A 1-0 C', 'D 1-0 B', 'C 0-0 D'];
      expect(order(players('DCBA'), lines), order(players('ABCD'), lines));
    });

    test('players without results are listed by name', () {
      expect(order(players('CAB'), []), 'ABC');
    });
  });

  group('penalties', () {
    MatchModel drawn(int? hp, int? ap) => MatchModel(
          id: 1, tournamentId: 1, homeTeamId: 1, awayTeamId: 2, homeScore: 2, awayScore: 2,
          homePenalties: hp, awayPenalties: ap, isPlayed: true, roundNumber: 1, roundName: 'Final',
        );

    test('decide a drawn knockout match', () {
      expect(knockoutWinner(drawn(4, 3)), 1);
      expect(knockoutWinner(drawn(3, 4)), 2);
      expect(knockoutWinner(drawn(null, null)), isNull);
      expect(knockoutWinner(drawn(3, 3)), isNull);
    });

    test('are shown in the shared text and give the podium', () {
      final teams = players('AB');
      final cup = Tournament(id: 1, name: 'Cup', type: TournamentType.knockout, createdAt: DateTime(2026));
      final text = buildShareText(l10n: AppLocalizationsEn(), tournament: cup, teams: teams, matches: [drawn(3, 4)]);
      expect(text, contains('Champion: B'));
      expect(text, contains('A 2–2 B (3–4 pens)'));
      expect(podium(cup, teams, [drawn(3, 4)]).map((t) => t.name), ['B', 'A']);
    });
  });

  test('a league podium has three places, and none before the end', () {
    final teams = players('ABCD');
    final league = Tournament(id: 1, name: 'L', type: TournamentType.roundRobin, createdAt: DateTime(2026));
    final done = results(teams, ['A 3-0 B', 'C 1-0 D', 'A 1-0 C', 'B 1-0 D', 'A 1-0 D', 'C 2-0 B']);
    expect(podium(league, teams, done).map((t) => t.name), ['A', 'C', 'B']);
    expect(podium(league, teams, [...done, done.first.copyWith(isPlayed: false)]), isEmpty);
  });

  test('rematch names count up and skip names in use', () {
    expect(rematchName('Cup', ['Cup']), 'Cup #2');
    expect(rematchName('Cup #2', ['Cup', 'Cup #2']), 'Cup #3');
    expect(rematchName('Cup', ['Cup', 'Cup #2']), 'Cup #3');
    expect(rematchName('World Cup 2026', []), 'World Cup 2026 #2', reason: 'a year is not a counter');
  });
}
