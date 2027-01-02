import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/ui_kit/tokens/app_colors.dart';
import 'package:expense_tracker/ui_kit/tokens/app_motion.dart';
import 'package:expense_tracker/ui_kit/tokens/app_radii.dart';
import 'package:expense_tracker/ui_kit/tokens/app_shadows.dart';
import 'package:expense_tracker/ui_kit/tokens/app_spacing.dart';
import 'package:expense_tracker/ui_kit/tokens/app_typography.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Turns the shared base theme into the Liquid Glass look.
///
/// Doing it here, and not in each screen, is what gives every existing page
/// the new style: cards, fields, sheets and dialogs all read these themes.
abstract final class GlassTheme {
  static ThemeData apply(ThemeData base) {
    final scheme = base.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final text = _typography(base.textTheme, scheme);
    // The other themes leave these buttons to Material, whose text styles do not
    // inherit. Flutter cannot animate between the two kinds, and would throw
    // when the theme changes while such a button is on the screen.
    final buttonText = text.labelLarge?.copyWith(inherit: false);

    final glassFill = Colors.white.withValues(alpha: isDark ? 0.09 : 0.70);
    final rim = BorderSide(
      color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.95),
    );
    final sheetFill = Color.lerp(
      scheme.surface,
      Colors.white,
      isDark ? 0.08 : 0.70,
    )!;
    const pill = StadiumBorder();
    RoundedRectangleBorder rounded(double radius, [BorderSide? side]) =>
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: side ?? BorderSide.none,
        );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: text,
      listTileTheme: base.listTileTheme.copyWith(
        titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          // The platform ones keep the back gesture working on phones.
          TargetPlatform.iOS: _AuroraTransitions(
            CupertinoPageTransitionsBuilder(),
          ),
          TargetPlatform.android: _AuroraTransitions(
            PredictiveBackPageTransitionsBuilder(),
          ),
          TargetPlatform.macOS: _AuroraTransitions(_LiftTransitions()),
          TargetPlatform.windows: _AuroraTransitions(_LiftTransitions()),
          TargetPlatform.linux: _AuroraTransitions(_LiftTransitions()),
          TargetPlatform.fuchsia: _AuroraTransitions(_LiftTransitions()),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: glassFill,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: rounded(24, rim),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glassFill,
        border: field(scheme.outline),
        enabledBorder: field(scheme.outline.withValues(alpha: 0.55)),
        focusedBorder: field(scheme.primary, 2),
        errorBorder: field(scheme.error),
        focusedErrorBorder: field(scheme.error, 2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: glassFill,
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.55)),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        highlightElevation: 0,
        shape: rounded(22),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: glassFill,
        selectedColor: scheme.primary.withValues(alpha: isDark ? 0.30 : 0.16),
        side: rim,
        shape: pill,
        labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sheetFill,
        modalBackgroundColor: sheetFill,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          side: rim,
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheetFill,
        surfaceTintColor: Colors.transparent,
        shape: rounded(32, rim),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: sheetFill,
        surfaceTintColor: Colors.transparent,
        shape: rounded(20, rim),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: rounded(18),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: scheme.primary.withValues(alpha: isDark ? 0.26 : 0.14),
          borderRadius: BorderRadius.circular(18),
        ),
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.onSurface.withValues(alpha: 0.10),
        linearMinHeight: 8,
        borderRadius: BorderRadius.circular(8),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.onSurface.withValues(alpha: 0.08),
        thickness: 1,
        space: 1,
      ),
      extensions: [
        ...base.extensions.values.where((e) => e is! AppKitTheme),
        AppKitTheme(
          colors: AppColors(scheme),
          typography: AppTypography(text),
          spacing: const AppSpacing(),
          radii: const AppRadii(sm: 12, md: 20, lg: 26, xl: 32),
          motion: const AppMotion(),
          shadows: AppShadows(isDark: isDark),
        ),
      ],
    );
  }

  // Given here rather than left to Material, because `kit.typography` reads
  // the theme before Material fills in its sizes.
  static const _sizes = TextTheme(
    displayLarge: TextStyle(fontSize: 52, height: 1.05),
    displayMedium: TextStyle(fontSize: 44, height: 1.05),
    displaySmall: TextStyle(fontSize: 34, height: 1.1),
    headlineLarge: TextStyle(fontSize: 30, height: 1.15),
    headlineMedium: TextStyle(fontSize: 26, height: 1.2),
    headlineSmall: TextStyle(fontSize: 17, height: 1.25),
    titleLarge: TextStyle(fontSize: 20, height: 1.25),
    titleMedium: TextStyle(fontSize: 16, height: 1.35),
    titleSmall: TextStyle(fontSize: 14, height: 1.35),
    bodyLarge: TextStyle(fontSize: 16, height: 1.45),
    bodyMedium: TextStyle(fontSize: 14, height: 1.45),
    bodySmall: TextStyle(fontSize: 13, height: 1.4),
    labelLarge: TextStyle(fontSize: 15, height: 1.3),
    labelMedium: TextStyle(fontSize: 13, height: 1.3),
    labelSmall: TextStyle(fontSize: 12, height: 1.3),
  );

  /// A characterful face for figures and headings, a quiet one for the rest.
  static TextTheme _typography(TextTheme base, ColorScheme scheme) {
    final body = GoogleFonts.plusJakartaSansTextTheme(
      base.merge(_sizes),
    ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
    TextStyle? heading(TextStyle? style, double tracking) =>
        GoogleFonts.bricolageGrotesque(
          textStyle: style,
          fontWeight: FontWeight.w700,
          letterSpacing: tracking,
          color: scheme.onSurface,
        );
    return body.copyWith(
      displayLarge: heading(body.displayLarge, -2),
      displayMedium: heading(body.displayMedium, -1.6),
      displaySmall: heading(body.displaySmall, -1),
      headlineLarge: heading(body.headlineLarge, -0.8),
      headlineMedium: heading(body.headlineMedium, -0.6),
      headlineSmall: heading(body.headlineSmall, -0.4),
      titleLarge: heading(body.titleLarge, -0.3),
      titleMedium: body.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: body.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

/// Puts the aurora behind a page, then hands over to the real transition.
class _AuroraTransitions extends PageTransitionsBuilder {
  const _AuroraTransitions(this._inner);

  final PageTransitionsBuilder _inner;

  @override
  Duration get transitionDuration => _inner.transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _inner.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    route.opaque ? AuroraBackground(child: child) : child,
  );
}

/// Web and desktop: the new page rises into place as the old one recedes.
class _LiftTransitions extends PageTransitionsBuilder {
  const _LiftTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (context.reduceMotion) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final leave = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );
    return ScaleTransition(
      scale: Tween<double>(begin: 1, end: 0.97).animate(leave),
      child: FadeTransition(
        opacity: enter,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(enter),
          child: child,
        ),
      ),
    );
  }
}
