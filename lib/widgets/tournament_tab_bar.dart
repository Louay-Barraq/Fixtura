import 'package:flutter/material.dart';
import 'package:fixtura/l10n/app_localizations.dart';

enum TournamentTab { fixtures, standings, bracket, roulette }

class TournamentTabBar extends StatefulWidget {
  /// Tabs to show, two per row. An odd last one is centered on its own row.
  final List<TournamentTab> tabs;
  final TournamentTab initialTab;
  final ValueChanged<TournamentTab> onTabSelected;

  const TournamentTabBar({
    super.key,
    required this.tabs,
    this.initialTab = TournamentTab.fixtures,
    required this.onTabSelected,
  });

  @override
  State<TournamentTabBar> createState() => _TournamentTabBarState();
}

class _TournamentTabBarState extends State<TournamentTabBar> {
  late TournamentTab currentTab;

  @override
  void initState() {
    super.initState();
    currentTab = widget.initialTab;
  }

  void _selectTab(TournamentTab tab) {
    setState(() {
      currentTab = tab;
    });
    widget.onTabSelected(tab);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            offset: const Offset(0, 2),
            blurRadius: 4,
            spreadRadius: 2,
            color: Colors.black.withValues(alpha: 0.25),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.tabs.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            if (i + 1 < widget.tabs.length)
              Row(
                children: [
                  Expanded(child: _buildTabButton(widget.tabs[i])),
                  const SizedBox(width: 12),
                  Expanded(child: _buildTabButton(widget.tabs[i + 1])),
                ],
              )
            else
              FractionallySizedBox(
                widthFactor: 0.5,
                child: _buildTabButton(widget.tabs[i]),
              ),
          ],
        ],
      ),
    );
  }

  String _label(TournamentTab tab) {
    final l10n = AppLocalizations.of(context)!;
    return switch (tab) {
      TournamentTab.fixtures => l10n.fixtures,
      TournamentTab.standings => l10n.standings,
      TournamentTab.bracket => l10n.bracketTab,
      TournamentTab.roulette => l10n.rouletteUpper,
    };
  }

  Widget _buildTabButton(TournamentTab tab) {
    final bool isSelected = currentTab == tab;

    return GestureDetector(
      onTap: () => _selectTab(tab),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.black : const Color(0xFFF1F1F1),
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
          BoxShadow(
            offset: const Offset(0, 2),
            blurRadius: 4,
            spreadRadius: 2,
            color: Colors.black.withValues(alpha: 0.25),
          ),
        ],
        ),
        child: Text(
          _label(tab),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'RobotoMono',
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: 1.1,
            color: isSelected ? Colors.white : Colors.black,
          ),
        ),
      ),
    );
  }
}
