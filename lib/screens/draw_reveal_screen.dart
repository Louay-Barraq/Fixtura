import 'dart:async';

import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';

import '../logic/tournament_rules.dart';
import '../models/tournament.dart';
import '../providers/tournament_provider.dart';
import '../widgets/create_tournament_button.dart';
import '../widgets/short_section_header.dart';
import 'tournament_details_screen.dart';

/// Replaces the current screen with a tournament that was just created,
/// showing the draw first when it decided the groups or the bracket.
void openNewTournament(
  BuildContext context, {
  required int tournamentId,
  required TournamentType type,
  required bool randomDraw,
}) {
  final showDraw = randomDraw && type != TournamentType.roundRobin;
  // The draw speaks for itself, and a snackbar would cover its button
  if (!showDraw) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.tournamentCreatedSuccess,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.black,
      ),
    );
  }
  Navigator.pushReplacement(
    context,
    MaterialPageRoute(
      builder: (_) => showDraw
          ? DrawRevealScreen(tournamentId: tournamentId)
          : TournamentDetailsScreen(tournamentId: tournamentId),
    ),
  );
}

/// Shows a finished random draw one name at a time. The draw is already saved,
/// so leaving early changes nothing.
class DrawRevealScreen extends StatefulWidget {
  final int tournamentId;

  const DrawRevealScreen({super.key, required this.tournamentId});

  @override
  State<DrawRevealScreen> createState() => _DrawRevealScreenState();
}

class _DrawRevealScreenState extends State<DrawRevealScreen> {
  Timer? _timer;
  int _revealed = 0;
  List<({String title, List<String> names})>? _pots;

  int get _total => _pots?.fold<int>(0, (sum, pot) => sum + pot.names.length) ?? 0;
  bool get _done => _pots != null && _revealed >= _total;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final l10n = AppLocalizations.of(context)!;
    final skipAnimation = MediaQuery.of(context).disableAnimations;
    final provider = Provider.of<TournamentProvider>(context, listen: false);
    await provider.loadTournamentDetails(widget.tournamentId);
    if (!mounted) return;
    if (provider.activeTournament?.id != widget.tournamentId) return _open();

    setState(() => _pots = _readPots(provider, l10n));
    if (skipAnimation) {
      _revealAll();
      return;
    }
    // Slower for a few names, and never more than about six seconds in all
    final step = (6000 ~/ _total.clamp(1, 1000)).clamp(80, 600);
    _timer = Timer.periodic(Duration(milliseconds: step), (timer) {
      setState(() => _revealed++);
      if (_done) timer.cancel();
    });
  }

  List<({String title, List<String> names})> _readPots(TournamentProvider provider, AppLocalizations l10n) {
    final tournament = provider.activeTournament!;
    final teams = provider.activeTeams;

    if (tournament.type == TournamentType.groupsKnockout) {
      return [
        for (var g = 0; g < tournament.groupCount; g++)
          (
            title: l10n.groupName(groupLetter(g)),
            names: [for (final t in teams.where((t) => t.groupIndex == g)) t.name],
          ),
      ];
    }

    String name(int? id) => teams.where((t) => t.id == id).firstOrNull?.name ?? l10n.bye;
    return [
      for (final m in provider.activeMatches.where((m) => m.roundNumber == 1))
        (title: '', names: [name(m.homeTeamId), name(m.awayTeamId)]),
    ];
  }

  void _revealAll() {
    _timer?.cancel();
    setState(() => _revealed = _total);
  }

  void _open() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => TournamentDetailsScreen(tournamentId: widget.tournamentId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pots = _pots;
    var index = 0;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFCFC),
      body: SafeArea(
        child: Column(
          children: [
            const Gap(20),
            ShortSectionHeader(title: l10n.drawTitle),
            const Gap(12),
            Expanded(
              child: pots == null
                  ? const Center(child: CircularProgressIndicator(color: Colors.black))
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      children: [
                        for (final pot in pots)
                          _PotCard(
                            title: pot.title,
                            slots: [
                              for (final name in pot.names) (name: name, visible: index++ < _revealed),
                            ],
                          ),
                      ],
                    ),
            ),
            const Gap(12),
            CreateTournamentButton(
              text: _done ? l10n.drawContinue : l10n.skip,
              onPressed: pots == null ? null : (_done ? _open : _revealAll),
            ),
            const Gap(20),
          ],
        ),
      ),
    );
  }
}

class _PotCard extends StatelessWidget {
  final String title;
  final List<({String name, bool visible})> slots;

  const _PotCard({required this.title, required this.slots});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(offset: const Offset(0, 2), blurRadius: 4, color: Colors.black.withValues(alpha: 0.25)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                title,
                style: const TextStyle(fontFamily: 'BebasNeue', fontSize: 20, letterSpacing: 1, color: Color(0xFFD71212)),
              ),
            ),
          for (final slot in slots)
            Container(
              height: 36,
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: AlignmentDirectional.centerStart,
              decoration: BoxDecoration(
                color: slot.visible ? Colors.black : Colors.black12,
                borderRadius: BorderRadius.circular(6),
              ),
              child: AnimatedScale(
                scale: slot.visible ? 1 : 0.6,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                child: Text(
                  slot.visible ? slot.name : '?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: slot.visible ? Colors.white : Colors.black45,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
