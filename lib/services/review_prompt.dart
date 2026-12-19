import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/share_text.dart';
import '../models/match.dart';

/// Tells the dashboard when the user comes back to it.
final routeObserver = RouteObserver<PageRoute<void>>();

/// Decides when to suggest rating the app, and opens its Play Store page.
///
/// The suggestion waits until the app has been of real use, is never made more
/// than [maxAsks] times, and stops for good once the user rates or declines.
class ReviewPrompt {
  static const int minPlayedMatches = 5;
  static const int maxAsks = 3;
  static const Duration waitBetweenAsks = Duration(days: 7);

  static const String _doneKey = 'review_done';
  static const String _countKey = 'review_ask_count';
  static const String _lastKey = 'review_last_asked_at';

  static final Uri _marketUri = Uri.parse('market://details?id=com.louaybarraq.fixtura');

  /// The app is only published on Google Play.
  static bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isDue({
    required bool hasCompletedTournament,
    required List<MatchModel> matches,
    DateTime? now,
  }) async {
    // BYEs are recorded as played, so only matches with two sides count
    final played = matches
        .where((m) => m.isPlayed && m.homeTeamId != null && m.awayTeamId != null)
        .length;
    if (!hasCompletedTournament && played < minPlayedMatches) return false;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_doneKey) ?? false) return false;
    if ((prefs.getInt(_countKey) ?? 0) >= maxAsks) return false;

    final last = prefs.getInt(_lastKey);
    if (last == null) return true;
    final since = (now ?? DateTime.now()).difference(DateTime.fromMillisecondsSinceEpoch(last));
    return since >= waitBetweenAsks;
  }

  static Future<void> recordAsked({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_countKey, (prefs.getInt(_countKey) ?? 0) + 1);
    await prefs.setInt(_lastKey, (now ?? DateTime.now()).millisecondsSinceEpoch);
  }

  static Future<void> stopAsking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_doneKey, true);
  }

  /// Opens the Play Store app, or its web page if there is no store app.
  /// Once it opens, the user is not asked again. False if neither opened.
  static Future<bool> openStoreListing() async {
    for (final uri in [_marketUri, Uri.parse(storeUrl)]) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          await stopAsking();
          return true;
        }
      } catch (e) {
        debugPrint('Could not open $uri: $e');
      }
    }
    return false;
  }
}
