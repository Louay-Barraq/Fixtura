import 'dart:math' as math;

import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../logic/tournament_rules.dart';
import '../models/match.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../utils/round_names.dart';

const double _cardWidth = 156;
const double _cardHeight = 64;
const double _columnGap = 32;
const double _rowGap = 16;
const double _headerHeight = 40;

/// Bracket rounds in playing order, each sorted from top to bottom.
List<List<MatchModel>> _roundsOf(List<MatchModel> matches) {
  final byRound = <int, List<MatchModel>>{};
  for (final m in matches) {
    byRound.putIfAbsent(m.roundNumber, () => []).add(m);
  }
  final numbers = byRound.keys.toList()..sort();
  return [
    for (final n in numbers)
      byRound[n]!..sort((a, b) => (a.bracketPos ?? 0).compareTo(b.bracketPos ?? 0)),
  ];
}

/// The whole bracket drawn at its natural size, first round at the start edge
/// and the final at the end edge. [matches] must hold bracket matches only.
class BracketCanvas extends StatelessWidget {
  final List<MatchModel> matches;
  final List<Team> teams;
  final void Function(MatchModel match)? onMatchTap;

  const BracketCanvas({
    super.key,
    required this.matches,
    required this.teams,
    this.onMatchTap,
  });

  static Size sizeFor(List<MatchModel> matches) {
    final rounds = _roundsOf(matches);
    if (rounds.isEmpty) return Size.zero;
    return Size(
      rounds.length * _cardWidth + (rounds.length - 1) * _columnGap,
      _headerHeight + rounds.first.length * (_cardHeight + _rowGap),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final rounds = _roundsOf(matches);
    final size = sizeFor(matches);

    // Every match sits halfway between the two that feed it
    double centerY(int round, int pos) =>
        _headerHeight + (pos + 0.5) * (_cardHeight + _rowGap) * (1 << round);
    double startX(int round) => round * (_cardWidth + _columnGap);

    return SizedBox(
      width: size.width,
      height: size.height,
      child: CustomPaint(
        painter: _ConnectorPainter(
          roundSizes: [for (final r in rounds) r.length],
          centerY: centerY,
          startX: startX,
          isRtl: isRtl,
        ),
        child: Stack(
          children: [
            for (var r = 0; r < rounds.length; r++) ...[
              PositionedDirectional(
                start: startX(r),
                top: 0,
                width: _cardWidth,
                height: 28,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      localizedRoundName(l10n, rounds[r].first, TournamentType.knockout, matches).toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'RobotoMono',
                        fontSize: 12,
                        letterSpacing: 1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < rounds[r].length; i++)
                PositionedDirectional(
                  start: startX(r),
                  top: centerY(r, i) - _cardHeight / 2,
                  width: _cardWidth,
                  height: _cardHeight,
                  child: _BracketMatch(match: rounds[r][i], teams: teams, onTap: onMatchTap),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BracketMatch extends StatelessWidget {
  final MatchModel match;
  final List<Team> teams;
  final void Function(MatchModel match)? onTap;

  const _BracketMatch({required this.match, required this.teams, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasBoth = match.homeTeamId != null && match.awayTeamId != null;
    final isBye = !hasBoth && match.isPlayed;
    final winner = knockoutWinner(match);

    Widget side(int? teamId, int? score, int? penalties) {
      final name = teams.where((t) => t.id == teamId).firstOrNull?.name;
      final won = winner != null && teamId == winner;
      final color = name == null || (winner != null && !won) ? Colors.black45 : Colors.black;
      final style = TextStyle(
        fontFamily: 'RobotoMono',
        fontSize: 12,
        fontWeight: won ? FontWeight.bold : FontWeight.w500,
        color: color,
      );
      return Expanded(
        child: Row(
          children: [
            Container(width: 4, color: won ? const Color(0xFFD71212) : Colors.transparent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name ?? (isBye ? l10n.bye : l10n.tbd),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (hasBoth && match.isPlayed) ...[
              if (match.hasPenalties) ...[
                Text('($penalties)', style: style.copyWith(fontSize: 10)),
                const SizedBox(width: 6),
              ],
              Text('$score', style: style.copyWith(fontSize: 14)),
            ],
            const SizedBox(width: 10),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: hasBoth && onTap != null ? () => onTap!(match) : null,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F1F1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.black, width: 1.2),
        ),
        child: Column(
          children: [
            side(match.homeTeamId, match.homeScore, match.homePenalties),
            Container(height: 1, color: Colors.black26),
            side(match.awayTeamId, match.awayScore, match.awayPenalties),
          ],
        ),
      ),
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  final List<int> roundSizes;
  final double Function(int round, int pos) centerY;
  final double Function(int round) startX;
  final bool isRtl;

  _ConnectorPainter({
    required this.roundSizes,
    required this.centerY,
    required this.startX,
    required this.isRtl,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    double x(double value) => isRtl ? size.width - value : value;

    for (var r = 0; r + 1 < roundSizes.length; r++) {
      final from = startX(r) + _cardWidth;
      final to = startX(r + 1);
      final middle = (from + to) / 2;
      for (var i = 0; i < roundSizes[r]; i++) {
        canvas.drawPath(
          Path()
            ..moveTo(x(from), centerY(r, i))
            ..lineTo(x(middle), centerY(r, i))
            ..lineTo(x(middle), centerY(r + 1, i ~/ 2))
            ..lineTo(x(to), centerY(r + 1, i ~/ 2)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectorPainter old) =>
      old.isRtl != isRtl || old.roundSizes.length != roundSizes.length;
}

/// A bracket the user can drag and pinch. It opens showing the full width when
/// that stays readable, otherwise on the first round.
class BracketView extends StatefulWidget {
  final List<MatchModel> matches;
  final List<Team> teams;
  final void Function(MatchModel match) onMatchTap;

  const BracketView({
    super.key,
    required this.matches,
    required this.teams,
    required this.onMatchTap,
  });

  @override
  State<BracketView> createState() => _BracketViewState();
}

class _BracketViewState extends State<BracketView> {
  static const double _padding = 20;
  static const double _smallestReadable = 0.7;

  final _controller = TransformationController();
  Size? _positionedFor;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _position(Size viewport, Size content, bool isRtl) {
    final scale = (viewport.width / content.width).clamp(_smallestReadable, 1.0);
    final spareWidth = viewport.width - content.width * scale;
    // Centered when it fits, else lined up with the first round
    final dx = spareWidth >= 0 ? spareWidth / 2 : (isRtl ? spareWidth : 0.0);
    _controller.value = Matrix4.identity()
      ..translateByDouble(dx, 0, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final bracket = BracketCanvas.sizeFor(widget.matches);
    final content = Size(bracket.width + 2 * _padding, bracket.height + 2 * _padding);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        if (_positionedFor != viewport) {
          _positionedFor = viewport;
          _position(viewport, content, isRtl);
        }

        final fit = math.min(viewport.width / content.width, viewport.height / content.height);
        final minScale = fit.clamp(0.2, _smallestReadable);
        // Enough room around the bracket to zoom out until all of it is visible
        final margin = EdgeInsets.symmetric(
          horizontal: math.max(0, (viewport.width / minScale - content.width) / 2),
          vertical: math.max(0, viewport.height / minScale - content.height),
        );

        return InteractiveViewer(
          transformationController: _controller,
          constrained: false,
          minScale: minScale,
          maxScale: 2,
          boundaryMargin: margin,
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: BracketCanvas(
              matches: widget.matches,
              teams: widget.teams,
              onMatchTap: widget.onMatchTap,
            ),
          ),
        );
      },
    );
  }
}
