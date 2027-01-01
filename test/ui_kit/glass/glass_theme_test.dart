import 'dart:math';

import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/theme/config/glass_configs.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  // 4.5 is what WCAG AA asks of normal text.
  for (final MapEntry(key: id, value: accent) in GlassConfigs.accents.entries) {
    for (final brightness in Brightness.values) {
      test('$id is readable in ${brightness.name}', () {
        final scheme = accent.scheme(brightness);
        final grounds = [
          scheme.surface,
          scheme.surfaceContainerLow,
          scheme.surfaceContainerHighest,
        ];
        for (final ground in grounds) {
          for (final (name, text) in [
            ('primary', scheme.primary),
            ('onSurface', scheme.onSurface),
            ('onSurfaceVariant', scheme.onSurfaceVariant),
          ]) {
            expect(
              _contrast(text, ground),
              greaterThanOrEqualTo(4.5),
              reason: '$name on $ground',
            );
          }
        }
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  }

  Widget app(Widget child, {bool reduceMotion = false}) {
    final theme = AppTheme.buildTheme(UIMode.glass, AppTheme.glassCoral);
    return MaterialApp(
      theme: theme.light,
      darkTheme: theme.dark,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: child,
      ),
    );
  }

  testWidgets('the theme knows its accent and the backdrop comes to rest', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      app(
        AuroraBackground(
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(context.isGlassMode, isTrue);
    expect(context.glassAccent, GlassConfigs.accents[AppTheme.glassCoral]);
    await tester.pumpAndSettle(); // times out if it never rests
  });

  testWidgets('glass can be tapped and has a name for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      app(
        Center(
          child: LiquidGlass(
            onTap: () => taps++,
            semanticLabel: 'Open savings',
            child: const SizedBox(width: 80, height: 80),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(LiquidGlass));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.bySemanticsLabel('Open savings'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('numbers count up, or are there at once without motion', (
    tester,
  ) async {
    Widget number() =>
        Scaffold(body: CountUpText(value: 100, format: (v) => '${v.round()}'));
    await tester.pumpWidget(app(number()));
    expect(find.text('100'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(number(), reduceMotion: true));
    expect(find.text('100'), findsOneWidget);
  });
}
