import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

/// Shown on a finished tournament: who won, and a button to play it again.
class ChampionBanner extends StatelessWidget {
  final String championName;
  final VoidCallback? onRematch;

  const ChampionBanner({super.key, required this.championName, required this.onRematch});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 30),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.championTitle,
                  style: const TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 10,
                    letterSpacing: 1.5,
                    color: Colors.white70,
                  ),
                ),
                Text(
                  championName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const Gap(12),
          GestureDetector(
            onTap: onRematch,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFD71212),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.replay_rounded, color: Colors.white, size: 18),
                  const Gap(6),
                  Text(
                    l10n.rematch,
                    style: const TextStyle(fontFamily: 'BebasNeue', fontSize: 18, letterSpacing: 1, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
