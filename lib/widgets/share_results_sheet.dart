import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gap/gap.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../logic/share_text.dart';
import '../models/match.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../utils/share_origin.dart';
import 'results_card.dart';

/// PNG of the widget under [boundary], three times its size on screen. Very
/// large brackets get a lower scale so the picture stays within 4096 pixels.
Future<Uint8List> capturePng(RenderRepaintBoundary boundary) async {
  final ratio = math.min(3.0, 4096 / boundary.size.longestSide);
  final image = await boundary.toImage(pixelRatio: ratio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Previews the results picture and shares it, or the text summary instead.
class ShareResultsSheet extends StatefulWidget {
  final Tournament tournament;
  final List<Team> teams;
  final List<MatchModel> matches;

  const ShareResultsSheet({super.key, required this.tournament, required this.teams, required this.matches});

  @override
  State<ShareResultsSheet> createState() => _ShareResultsSheetState();
}

class _ShareResultsSheetState extends State<ShareResultsSheet> {
  final _cardKey = GlobalKey();
  bool _busy = false;
  bool _failed = false;

  Future<void> _shareImage(BuildContext buttonContext) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final origin = shareOrigin(buttonContext);
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final png = await capturePng(_cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary);
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, 'fixtura-results.png'));
      await file.writeAsBytes(png);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: '${l10n.madeWithFixtura} · $storeUrl',
          subject: widget.tournament.name,
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('Sharing the results image failed: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shareText(BuildContext buttonContext) {
    SharePlus.instance.share(
      ShareParams(
        text: buildShareText(
          l10n: AppLocalizations.of(context)!,
          tournament: widget.tournament,
          teams: widget.teams,
          matches: widget.matches,
        ),
        subject: widget.tournament.name,
        sharePositionOrigin: shareOrigin(buttonContext),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).padding.bottom + 20),
      decoration: const BoxDecoration(
        color: Color(0xFFFFFCFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
            child: FittedBox(
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(border: Border.all(color: Colors.black26)),
                child: RepaintBoundary(
                  key: _cardKey,
                  child: ResultsCard(
                    tournament: widget.tournament,
                    teams: widget.teams,
                    matches: widget.matches,
                  ),
                ),
              ),
            ),
          ),
          if (_failed) ...[
            const Gap(12),
            Text(
              l10n.shareImageFailed,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'RobotoMono', fontSize: 12, color: Color(0xFFD71212)),
            ),
          ],
          const Gap(16),
          Row(
            children: [
              Expanded(child: _button(l10n.shareText, filled: false, onTap: _shareText)),
              const Gap(12),
              Expanded(child: _button(l10n.shareImage, filled: true, onTap: _shareImage)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _button(String label, {required bool filled, required void Function(BuildContext) onTap}) {
    const red = Color(0xFFD71212);
    return Builder(
      builder: (buttonContext) => GestureDetector(
        onTap: () => onTap(buttonContext),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? red : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: red, width: 1.5),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'BebasNeue',
                fontSize: 18,
                letterSpacing: 1.2,
                color: filled ? Colors.white : red,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
