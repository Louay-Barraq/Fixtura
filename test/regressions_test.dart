import 'dart:io';

import 'package:fixtura/l10n/app_localizations.dart';
import 'package:fixtura/models/tournament.dart';
import 'package:fixtura/providers/locale_provider.dart';
import 'package:fixtura/providers/tournament_provider.dart';
import 'package:fixtura/screens/dashboard_screen.dart';
import 'package:fixtura/widgets/custom_roulette_wheel.dart';
import 'package:fixtura/widgets/dropdown_tile.dart';
import 'package:fixtura/widgets/dynamic_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Widget _app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: home),
    );

void main() {
  testWidgets('the dashboard shows the newest active tournament', (tester) async {
    late TournamentProvider provider;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('fixtura_last_active_test');
      await databaseFactory.setDatabasesPath(dir.path);
      provider = TournamentProvider();
      await provider.clearAllTournaments();
      for (final name in ['Older Cup', 'Newer Cup']) {
        await provider.createTournament(
          name: name,
          type: TournamentType.roundRobin,
          legs: 1,
          teamNames: ['Ali', 'Bob'],
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: _app(const DashboardScreen()),
    ));
    await tester.pump();

    expect(find.text('Newer Cup'), findsOneWidget);
    expect(find.text('Older Cup'), findsNothing);
  });

  testWidgets('a dropdown follows the value its parent gives it', (tester) async {
    Widget tile(String value) => _app(DropdownTile(
          title: 'Player',
          subtitle: 'Pick',
          initialValue: value,
          options: const ['Ali', 'Bob'],
          onChanged: (_) {},
        ));
    await tester.pumpWidget(tile('Bob'));
    await tester.pumpWidget(tile('Ali'));

    expect(tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>)).value, 'Ali');
  });

  testWidgets('a dropdown survives two players with the same name', (tester) async {
    await tester.pumpWidget(_app(DropdownTile(
      title: 'Player',
      subtitle: 'Pick',
      initialValue: 'Ali',
      options: const ['Ali', 'Ali'],
      onChanged: (_) {},
    )));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a comma separated entry adds each name', (tester) async {
    var tags = <String>[];
    await tester.pumpWidget(_app(DynamicInput(tagType: 'Players', onTagsChanged: (t) => tags = List.of(t))));
    await tester.enterText(find.byType(TextField), 'John, David،  Sami, John,');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    expect(tags, ['John', 'David', 'Sami']);
  });

  testWidgets('changing the wheel options mid-spin cancels the spin', (tester) async {
    final results = <String>[];
    Widget wheel(List<String> items) => _app(CustomRouletteWheel(items: items, onResult: results.add));
    await tester.pumpWidget(wheel(['A', 'B']));
    await tester.tap(find.text('GO'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(wheel(['C', 'D']));
    await tester.pump(const Duration(seconds: 4));

    expect(results, isEmpty);
  });
}
