import 'dart:math';

import '../models/match.dart';
import '../models/standing.dart';
import '../models/team.dart';
import '../models/tournament.dart';

/// Pure tournament rules shared by the provider, the screens and the tests.
/// Nothing here touches the database.

/// Group counts and qualifier counts the groups + knockout format offers.
/// Every combination gives a knockout bracket whose size is a power of two.
const List<int> groupCountOptions = [2, 4, 8];
const List<int> qualifierOptions = [1, 2];

/// Fewest players for [groupCount] groups: every group needs at least one
/// player more than the number who qualify from it.
int minPlayersForGroups(int groupCount, int qualifiersPerGroup) =>
    groupCount * (qualifiersPerGroup + 1);

String groupLetter(int groupIndex) => String.fromCharCode(65 + groupIndex);

bool isKnockoutStage(TournamentType type, MatchModel match) =>
    type == TournamentType.knockout ||
    (type == TournamentType.groupsKnockout && match.groupIndex == null);

/// The format a single match is played under: group matches behave like a
/// league match (draws allowed), bracket matches like a knockout match.
TournamentType stageType(TournamentType type, MatchModel match) {
  if (type != TournamentType.groupsKnockout) return type;
  return match.groupIndex == null ? TournamentType.knockout : TournamentType.roundRobin;
}

bool _isLeagueBye(TournamentType type, MatchModel m) =>
    !isKnockoutStage(type, m) && (m.homeTeamId == null || m.awayTeamId == null);

/// Matches that count toward progress: league and group BYEs are left out,
/// bracket matches all count (their BYEs are recorded as played walkovers).
List<MatchModel> countedMatches(TournamentType type, List<MatchModel> matches) =>
    matches.where((m) => !_isLeagueBye(type, m)).toList();

int tournamentProgress(TournamentType type, List<MatchModel> matches) {
  final counted = countedMatches(type, matches);
  if (counted.isEmpty) return 0;
  final played = counted.where((m) => m.isPlayed).length;
  return ((played / counted.length) * 100).round();
}

/// League table for [teams] from the played, non-BYE matches among [matches].
///
/// Order: points, goal difference, goals scored, then the same three counted
/// only in the matches between the players still level (head-to-head). Names
/// decide only when all of that is equal.
List<Standing> computeStandings(
  List<Team> teams,
  List<MatchModel> matches,
  int pointsWin,
  int pointsDraw,
  int pointsLoss,
) {
  int byRecord(Standing a, Standing b) =>
      Standing.compareRecord(a, b, pointsWin, pointsDraw, pointsLoss);

  // Splits sorted [rows] into runs of players with the same record.
  List<List<Standing>> levelRuns(List<Standing> rows) {
    final runs = <List<Standing>>[];
    for (final row in rows) {
      if (runs.isNotEmpty && byRecord(runs.last.first, row) == 0) {
        runs.last.add(row);
      } else {
        runs.add([row]);
      }
    }
    return runs;
  }

  // Orders players who are level, by the table of their own matches. Players
  // still level after that are compared again among themselves only.
  List<Team> breakTie(List<Team> level) {
    if (level.length < 2) return level;
    final runs = levelRuns(_table(level, matches)..sort(byRecord));
    if (runs.length == 1) {
      return [...level]..sort((a, b) => a.name.compareTo(b.name));
    }
    return [for (final run in runs) ...breakTie([for (final s in run) s.team])];
  }

  final rows = _table(teams, matches)..sort(byRecord);
  final byTeam = {for (final s in rows) s.team.id: s};
  return [
    for (final run in levelRuns(rows))
      for (final team in breakTie([for (final s in run) s.team])) byTeam[team.id]!,
  ];
}

/// Unsorted records of [teams], from the matches they played against each other.
List<Standing> _table(List<Team> teams, List<MatchModel> matches) {
  final table = {for (final team in teams) team.id!: Standing(team: team)};

  for (final match in matches) {
    if (!match.isPlayed || match.homeTeamId == null || match.awayTeamId == null) continue;
    final home = table[match.homeTeamId];
    final away = table[match.awayTeamId];
    if (home == null || away == null) continue;

    final hs = match.homeScore ?? 0;
    final as = match.awayScore ?? 0;
    home
      ..played += 1
      ..goalsFor += hs
      ..goalsAgainst += as;
    away
      ..played += 1
      ..goalsFor += as
      ..goalsAgainst += hs;

    if (hs > as) {
      home.won += 1;
      away.lost += 1;
    } else if (as > hs) {
      away.won += 1;
      home.lost += 1;
    } else {
      home.drawn += 1;
      away.drawn += 1;
    }
  }

  return table.values.toList();
}

/// One sorted table per group, group A first.
List<List<Standing>> computeGroupStandings(
  Tournament tournament,
  List<Team> teams,
  List<MatchModel> matches,
) {
  return List.generate(tournament.groupCount, (g) {
    return computeStandings(
      teams.where((t) => t.groupIndex == g).toList(),
      matches.where((m) => m.groupIndex == g).toList(),
      tournament.pointsForWin,
      tournament.pointsForDraw,
      tournament.pointsForLoss,
    );
  });
}

bool groupStageComplete(List<MatchModel> matches) => matches
    .where((m) => m.groupIndex != null && m.homeTeamId != null && m.awayTeamId != null)
    .every((m) => m.isPlayed);

/// Team ids for the first knockout round, as [home0, away0, home1, away1, ...]
/// in bracket order, or all nulls while group matches are still to be played.
///
/// With one qualifier per group, neighbouring group winners meet (A v B, C v D).
/// With two, each winner meets the runner-up of its neighbouring group, and
/// the two winners of a group pair start in opposite halves of the bracket:
/// [A1 v B2, C1 v D2, ..., B1 v A2, D1 v C2, ...].
List<int?> knockoutSlots(Tournament tournament, List<Team> teams, List<MatchModel> matches) {
  final slotCount = tournament.groupCount * tournament.qualifiersPerGroup;
  if (!groupStageComplete(matches)) return List.filled(slotCount, null);

  final tables = computeGroupStandings(tournament, teams, matches);
  int? at(int group, int place) =>
      place < tables[group].length ? tables[group][place].team.id : null;

  if (tournament.qualifiersPerGroup == 1) {
    return [for (var g = 0; g < tournament.groupCount; g++) at(g, 0)];
  }

  final firstHalf = <int?>[];
  final secondHalf = <int?>[];
  for (var g = 0; g < tournament.groupCount; g += 2) {
    firstHalf.addAll([at(g, 0), at(g + 1, 1)]);
    secondHalf.addAll([at(g + 1, 0), at(g, 1)]);
  }
  return [...firstHalf, ...secondHalf];
}

/// The round the fixtures tab opens on: the first one with a match still to
/// play, else the last round that has results (a finished tournament opens on
/// its final round), else the first round.
int defaultRound(List<MatchModel> matches) {
  if (matches.isEmpty) return 1;
  final rounds = matches.map((m) => m.roundNumber).toSet().toList()..sort();
  for (final r in rounds) {
    if (matches.any((m) =>
        m.roundNumber == r && !m.isPlayed && m.homeTeamId != null && m.awayTeamId != null)) {
      return r;
    }
  }
  final played = matches.where((m) => m.isPlayed && m.homeTeamId != null && m.awayTeamId != null);
  if (played.isNotEmpty) return played.map((m) => m.roundNumber).reduce(max);
  return rounds.first;
}

/// Winner of a played knockout match, or null if it has no winner yet.
int? knockoutWinner(MatchModel match) {
  if (!match.isPlayed) return null;
  final hs = match.homeScore, as = match.awayScore;
  if (hs == null || as == null) return match.homeTeamId ?? match.awayTeamId;
  if (hs != as) return hs > as ? match.homeTeamId : match.awayTeamId;

  final hp = match.homePenalties, ap = match.awayPenalties;
  if (hp == null || ap == null || hp == ap) return null;
  return hp > ap ? match.homeTeamId : match.awayTeamId;
}

/// The bracket matches of a knockout or groups + knockout tournament.
List<MatchModel> bracketMatches(TournamentType type, List<MatchModel> matches) =>
    matches.where((m) => isKnockoutStage(type, m)).toList();

/// Best players of a finished tournament, champion first: the top three of a
/// league, or the two finalists of a bracket. Empty until it is finished.
List<Team> podium(Tournament tournament, List<Team> teams, List<MatchModel> matches) {
  final champion = championId(tournament, teams, matches);
  if (champion == null) return const [];

  if (tournament.type == TournamentType.roundRobin) {
    return computeStandings(
      teams,
      matches,
      tournament.pointsForWin,
      tournament.pointsForDraw,
      tournament.pointsForLoss,
    ).take(3).map((s) => s.team).toList();
  }

  final finalMatch = bracketMatches(tournament.type, matches)
      .reduce((a, b) => a.roundNumber >= b.roundNumber ? a : b);
  final runnerUp = finalMatch.homeTeamId == champion ? finalMatch.awayTeamId : finalMatch.homeTeamId;
  return [
    for (final id in [champion, runnerUp]) ...teams.where((t) => t.id == id),
  ];
}

/// Name for a rematch of [name]: "Cup" becomes "Cup #2", then "Cup #3".
/// Skips names already in [taken].
String rematchName(String name, Iterable<String> taken) {
  final numbered = RegExp(r'^(.*) #(\d+)$').firstMatch(name);
  final base = numbered?.group(1) ?? name;
  var number = int.tryParse(numbered?.group(2) ?? '') ?? 1;
  final used = taken.toSet();
  String next;
  do {
    next = '$base #${++number}';
  } while (used.contains(next));
  return next;
}

/// The tournament winner once every counted match is played, else null.
int? championId(Tournament tournament, List<Team> teams, List<MatchModel> matches) {
  if (matches.isEmpty || tournamentProgress(tournament.type, matches) < 100) return null;

  if (tournament.type == TournamentType.roundRobin) {
    final table = computeStandings(
      teams,
      matches,
      tournament.pointsForWin,
      tournament.pointsForDraw,
      tournament.pointsForLoss,
    );
    return table.isEmpty ? null : table.first.team.id;
  }

  final bracket = bracketMatches(tournament.type, matches);
  if (bracket.isEmpty) return null;
  final finalMatch = bracket.reduce((a, b) => a.roundNumber >= b.roundNumber ? a : b);
  return knockoutWinner(finalMatch);
}
