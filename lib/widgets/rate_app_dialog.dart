import 'package:fixtura/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../logic/share_text.dart';
import '../services/review_prompt.dart';

/// Suggests rating the app. Closing it any other way counts as "later".
Future<void> showRateAppDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  await ReviewPrompt.recordAsked();
  if (!context.mounted) return;

  TextButton action(BuildContext ctx, String label, Color color, VoidCallback onPressed) => TextButton(
        onPressed: () {
          Navigator.pop(ctx);
          onPressed();
        },
        child: Text(
          label,
          style: TextStyle(fontFamily: 'RobotoMono', color: color, fontWeight: FontWeight.bold),
        ),
      );

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      icon: const Icon(Icons.star_rounded, size: 40, color: Color(0xFFD71212)),
      title: Text(
        l10n.ratePromptTitle,
        textAlign: TextAlign.center,
        style: const TextStyle(fontFamily: 'BebasNeue', fontSize: 22, color: Colors.black),
      ),
      content: Text(
        l10n.ratePromptBody,
        textAlign: TextAlign.center,
        style: const TextStyle(fontFamily: 'RobotoMono', fontSize: 13, color: Colors.black87),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      actions: [
        action(ctx, l10n.ratePromptRate, const Color(0xFFD71212), () async {
          if (!await ReviewPrompt.openStoreListing()) {
            messenger.showSnackBar(SnackBar(content: Text(l10n.couldNotOpenLink(storeUrl))));
          }
        }),
        action(ctx, l10n.ratePromptLater, Colors.black87, () {}),
        action(ctx, l10n.ratePromptNever, Colors.black54, ReviewPrompt.stopAsking),
      ],
    ),
  );
}
