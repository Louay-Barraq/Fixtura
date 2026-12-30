import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

import '../logic/tournament_rules.dart';
import '../models/match.dart';
import '../models/standing.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import 'bracket_view.dart';
import 'short_section_header.dart';
import 'standing_row_tile.dart';
import 'standings_header.dart';

/// The picture people share: podium once finished, then the league table, the
/// group tables, or the bracket once the groups are over.
class ResultsCard extends StatelessWidget {
  final Tournament tournament;
  final List<Team> teams;
  final List<MatchModel> matches;

  const ResultsCard({super.key, required this.tournament, required this.teams, required this.matches});

  static const double _padding = 24;
  static const double _minWidth = 440;

  bool get _showsBracket =>
      tournament.type == TournamentType.knockout ||
      (tournament.type == TournamentType.groupsKnockout && groupStageComplete(matches));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bracket = bracketMatches(tournament.type, matches);
    final winners = podium(tournament, teams, matches);

    var width = _minWidth;
    if (_showsBracket) {
      final needed = BracketCanvas.sizeFor(bracket).width + 2 * _padding;
      if (needed > width) width = needed;
    }

    return Container(
      width: width,
      color: const Color(0xFFFFFCFC),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Colors.black,
            padding: const EdgeInsets.symmetric(horizontal: _padding, vertical: 16),
            child: Text(
              tournament.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'BebasNeue', fontSize: 36, height: 1.1, color: Colors.white),
            ),
          ),
          Container(height: 6, color: const Color(0xFFD71212)),
          Padding(
            padding: const EdgeInsets.all(_padding),
            child: Column(
              children: [
                if (winners.isNotEmpty) ...[
                  _Podium(winners: winners),
                  const Gap(24),
                ],
                if (_showsBracket)
                  BracketCanvas(matches: bracket, teams: teams)
                else if (tournament.type == TournamentType.roundRobin)
                  ..._table(computeStandings(
                    teams,
                    matches,
                    tournament.pointsForWin,
                    tournament.pointsForDraw,
                    tournament.pointsForLoss,
                  ))
                else
                  for (final (g, rows) in computeGroupStandings(tournament, teams, matches).indexed) ...[
                    if (g > 0) const Gap(16),
                    ShortSectionHeader(title: l10n.groupName(groupLetter(g))),
                    const Gap(10),
                    ..._table(rows),
                  ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              l10n.madeWithFixtura,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'RobotoMono',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFFD71212),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _table(List<Standing> rows) => [
        const StandingsHeader(),
        const Gap(10),
        for (final (i, s) in rows.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StandingRowTile(
              rank: i + 1,
              playerName: s.team.name,
              goalDifference: s.goalDifference,
              points: s.points(tournament.pointsForWin, tournament.pointsForDraw, tournament.pointsForLoss),
            ),
          ),
      ];
}

class _Podium extends StatelessWidget {
  final List<Team> winners;

  const _Podium({required this.winners});

  @override
  Widget build(BuildContext context) {
    // Second place, champion, third place, as on a real podium
    final places = [if (winners.length > 1) 1, 0, if (winners.length > 2) 2];
    const heights = [84.0, 60.0, 44.0];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final place in places)
          Container(
            width: 124,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (place == 0) const Icon(Icons.emoji_events_rounded, size: 36, color: Color(0xFFD71212)),
                Text(
                  winners[place].name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: place == 0 ? 16 : 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
                const Gap(6),
                Container(
                  height: heights[place],
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: place == 0 ? const Color(0xFFD71212) : Colors.black,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  ),
                  child: Text(
                    '${place + 1}',
                    style: const TextStyle(fontFamily: 'BebasNeue', fontSize: 32, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
