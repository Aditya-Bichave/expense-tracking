import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const palettes = {
    UIMode.elemental: AppTheme.elementalPalette1,
    UIMode.quantum: AppTheme.quantumPalette1,
    UIMode.aether: AppTheme.aetherPalette1,
    UIMode.stitch: AppTheme.stitchPalette1,
    UIMode.glass: AppTheme.glassPulse,
  };

  Widget app(UIMode mode, ThemeMode brightness) {
    final themes = AppTheme.buildTheme(mode, palettes[mode]!);
    return MaterialApp(
      theme: themes.light,
      darkTheme: themes.dark,
      themeMode: brightness,
      home: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Title'),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'One'),
                Tab(text: 'Two'),
              ],
            ),
          ),
          body: ListView(
            children: [
              for (final onPressed in [() {}, null]) ...[
                ElevatedButton(
                  onPressed: onPressed,
                  child: const Text('Elevated'),
                ),
                FilledButton(onPressed: onPressed, child: const Text('Filled')),
                OutlinedButton(
                  onPressed: onPressed,
                  child: const Text('Outlined'),
                ),
                TextButton(onPressed: onPressed, child: const Text('Text')),
              ],
              const Chip(label: Text('Chip')),
              const ListTile(title: Text('Tile'), subtitle: Text('More')),
              const TextField(decoration: InputDecoration(labelText: 'Field')),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {},
            label: const Text('Add'),
          ),
        ),
      ),
    );
  }

  // Text styles that differ in `inherit` cannot be animated into each other,
  // so changing the theme would throw while such a text is on the screen.
  for (final brightness in [ThemeMode.light, ThemeMode.dark]) {
    for (final from in UIMode.values) {
      for (final to in UIMode.values.where((mode) => mode != from)) {
        testWidgets('${from.name} turns into ${to.name} (${brightness.name})', (
          tester,
        ) async {
          await tester.pumpWidget(app(from, brightness));
          await tester.pumpWidget(app(to, brightness));
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 50));
            expect(tester.takeException(), isNull);
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
