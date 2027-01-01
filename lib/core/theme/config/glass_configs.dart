import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/theme/config/stitch_configs.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:flutter/material.dart';

import 'theme_config_interface.dart';

/// One accent of the Liquid Glass look.
///
/// [light] and [dark] are the same hue at two lightnesses, because a colour
/// that reads on paper does not read on ink. [glowA] and [glowB] only ever
/// colour the backdrop and decoration, never text.
@immutable
class GlassAccent {
  const GlassAccent({
    required this.light,
    required this.dark,
    required this.glowA,
    required this.glowB,
    required this.paper,
    required this.ink,
  });

  final Color light;
  final Color dark;
  final Color glowA;
  final Color glowB;
  final Color paper;
  final Color ink;

  ColorScheme scheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? dark : light;
    final base = ColorScheme.fromSeed(
      seedColor: light,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    );
    final surface = isDark ? ink : paper;
    Color lift(double amount) =>
        Color.lerp(surface, isDark ? Colors.white : Colors.white, amount)!;

    return base.copyWith(
      primary: primary,
      onPrimary: isDark ? ink : Colors.white,
      surface: surface,
      onSurface: isDark ? const Color(0xFFF5F6FF) : const Color(0xFF10121C),
      onSurfaceVariant: isDark
          ? const Color(0xFFB9BDD2)
          : const Color(0xFF4A4E63),
      surfaceContainerLowest: surface,
      surfaceContainerLow: lift(isDark ? 0.05 : 0.55),
      surfaceContainer: lift(isDark ? 0.07 : 0.65),
      surfaceContainerHigh: lift(isDark ? 0.10 : 0.80),
      surfaceContainerHighest: lift(isDark ? 0.14 : 0.90),
      outline: isDark ? const Color(0xFF7C8099) : const Color(0xFF74788F),
      outlineVariant: isDark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.black.withValues(alpha: 0.10),
    );
  }
}

class GlassConfig implements IThemePaletteConfig {
  GlassConfig(this.paletteIdentifier, this.accent)
    : lightColorScheme = accent.scheme(Brightness.light),
      darkColorScheme = accent.scheme(Brightness.dark);

  final GlassAccent accent;

  @override
  final String paletteIdentifier;
  @override
  final ColorScheme lightColorScheme;
  @override
  final ColorScheme darkColorScheme;

  // Category icons and empty-state drawings are shared with the other themes.
  @override
  ThemeAssetPaths get lightAssets => StitchConfigs.sharedAssets;
  @override
  ThemeAssetPaths get darkAssets => StitchConfigs.sharedAssets;

  @override
  LayoutDensity get layoutDensity => LayoutDensity.comfortable;
  @override
  CardStyle get cardStyle => CardStyle.glass;
  @override
  Duration get primaryAnimationDuration => const Duration(milliseconds: 420);
  @override
  ListEntranceAnimation get listEntranceAnimation =>
      ListEntranceAnimation.fadeSlide;
  @override
  bool get preferDataTableForLists => false;
  @override
  Color? get incomeGlowColorLight => null;
  @override
  Color? get expenseGlowColorLight => null;
  @override
  Color? get incomeGlowColorDark => null;
  @override
  Color? get expenseGlowColorDark => null;
}

abstract class GlassConfigs {
  static const accents = <String, GlassAccent>{
    // The signature accent. How it was chosen: docs/core/COLOR.md. The backdrop
    // stays cool and quiet, so that the accent is the one thing that stands out.
    AppTheme.glassPulse: GlassAccent(
      light: Color(0xFFBE00CA),
      dark: Color(0xFFF473FF),
      glowA: Color(0xFF4C7DFF),
      glowB: Color(0xFF5B5BD6),
      paper: Color(0xFFF4F4FA),
      ink: Color(0xFF08090F),
    ),
    AppTheme.glassElectric: GlassAccent(
      light: Color(0xFF2F4BFF),
      dark: Color(0xFF93A5FF),
      glowA: Color(0xFF22D3EE),
      glowB: Color(0xFFFFB020),
      paper: Color(0xFFEFF2FF),
      ink: Color(0xFF070A18),
    ),
    AppTheme.glassHyperlime: GlassAccent(
      light: Color(0xFF3F6B00),
      dark: Color(0xFFC6FF3D),
      glowA: Color(0xFF00C2A8),
      glowB: Color(0xFFFFD60A),
      paper: Color(0xFFF3F8E6),
      ink: Color(0xFF0A0F06),
    ),
    AppTheme.glassCoral: GlassAccent(
      light: Color(0xFFC81E45),
      dark: Color(0xFFFF8A98),
      glowA: Color(0xFFFF9F45),
      glowB: Color(0xFFB66DFF),
      paper: Color(0xFFFFF1F0),
      ink: Color(0xFF150810),
    ),
    AppTheme.glassUltraviolet: GlassAccent(
      light: Color(0xFF6B2FE3),
      dark: Color(0xFFBBA1FF),
      glowA: Color(0xFFFF5FC4),
      glowB: Color(0xFF3DD6FF),
      paper: Color(0xFFF5F0FF),
      ink: Color(0xFF0D0719),
    ),
    AppTheme.glassMint: GlassAccent(
      light: Color(0xFF006B57),
      dark: Color(0xFF4DF0C8),
      glowA: Color(0xFF38BDF8),
      glowB: Color(0xFFA3E635),
      paper: Color(0xFFEBF9F4),
      ink: Color(0xFF041210),
    ),
    AppTheme.glassMango: GlassAccent(
      light: Color(0xFF9A4500),
      dark: Color(0xFFFFB454),
      glowA: Color(0xFFFF6B6B),
      glowB: Color(0xFFFFE066),
      paper: Color(0xFFFFF6E9),
      ink: Color(0xFF140B04),
    ),
  };

  static final Map<String, GlassConfig> _configs = {
    for (final entry in accents.entries)
      entry.key: GlassConfig(entry.key, entry.value),
  };

  static IThemePaletteConfig getConfig(String paletteIdentifier) =>
      _configs[paletteIdentifier] ?? _configs[AppTheme.glassPulse]!;

  static GlassAccent accentOf(String? paletteIdentifier) =>
      accents[paletteIdentifier] ?? accents[AppTheme.glassPulse]!;
}
