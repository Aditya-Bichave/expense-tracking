import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/theme/config/glass_configs.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_section.dart';
import 'package:expense_tracker/ui_kit/components/lists/app_list_tile.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

class AppearanceSettingsSection extends StatelessWidget {
  final SettingsState state;
  final bool isLoading;

  const AppearanceSettingsSection({
    super.key,
    required this.state,
    required this.isLoading,
  });

  List<String> _getRelevantPaletteIdentifiers(UIMode uiMode) {
    switch (uiMode) {
      case UIMode.elemental:
        return [
          AppTheme.elementalPalette1,
          AppTheme.elementalPalette2,
          AppTheme.elementalPalette3,
          AppTheme.elementalPalette4,
        ];
      case UIMode.quantum:
        return [
          AppTheme.quantumPalette1,
          AppTheme.quantumPalette2,
          AppTheme.quantumPalette3,
          AppTheme.quantumPalette4,
        ];
      case UIMode.aether:
        return [
          AppTheme.aetherPalette1,
          AppTheme.aetherPalette2,
          AppTheme.aetherPalette3,
          AppTheme.aetherPalette4,
        ];
      case UIMode.stitch:
        return [AppTheme.stitchPalette1];
      case UIMode.glass:
        return GlassConfigs.accents.keys.toList();
    }
  }

  static String _modeName(UIMode mode) {
    final name =
        AppTheme.uiModeNames[mode] ??
        toBeginningOfSentenceCase(mode.name) ??
        mode.name;
    return mode == UIMode.glass ? name : '$name (classic)';
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final relevantPaletteIdentifiers = _getRelevantPaletteIdentifiers(
      state.uiMode,
    );
    final bool isEnabled = !isLoading && !state.isInDemoMode;
    final isGlass = state.uiMode == UIMode.glass;

    return AppSection(
      title: 'Appearance',
      child: Column(
        children: [
          AppListTile(
            leading: Icon(
              Icons.view_quilt_outlined,
              color: kit.colors.textPrimary,
            ),
            title: const Text('UI Mode'),
            subtitle: Text(_modeName(state.uiMode)),
            trailing: PopupMenuButton<UIMode>(
              enabled: isEnabled,
              icon: Icon(
                Icons.arrow_drop_down,
                color: kit.colors.textSecondary,
              ),
              tooltip: "Select UI Mode",
              initialValue: state.uiMode,
              onSelected: (UIMode newMode) =>
                  context.read<SettingsBloc>().add(UpdateUIMode(newMode)),
              // Newest first; the classic looks stay available below it.
              itemBuilder: (context) => UIMode.values.reversed
                  .map(
                    (mode) => PopupMenuItem<UIMode>(
                      value: mode,
                      child: Text(_modeName(mode), style: kit.typography.body),
                    ),
                  )
                  .toList(),
            ),
          ),
          if (isGlass)
            _AccentPicker(
              selected: state.paletteIdentifier,
              onSelected: isEnabled
                  ? (id) => context.read<SettingsBloc>().add(
                      UpdatePaletteIdentifier(id),
                    )
                  : null,
            )
          else
            AppListTile(
              leading: Icon(
                Icons.palette_outlined,
                color: kit.colors.textPrimary,
              ),
              title: const Text('Palette / Variant'),
              subtitle: Text(
                AppTheme.paletteNames[state.paletteIdentifier] ??
                    state.paletteIdentifier,
              ),
              trailing: PopupMenuButton<String>(
                enabled: isEnabled,
                icon: Icon(
                  Icons.arrow_drop_down,
                  color: kit.colors.textSecondary,
                ),
                tooltip: "Select Palette",
                initialValue: state.paletteIdentifier,
                onSelected: (String newIdentifier) => context
                    .read<SettingsBloc>()
                    .add(UpdatePaletteIdentifier(newIdentifier)),
                itemBuilder: (context) => relevantPaletteIdentifiers
                    .map(
                      (id) => PopupMenuItem<String>(
                        value: id,
                        child: Text(
                          AppTheme.paletteNames[id] ?? id,
                          style: kit.typography.body,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          AppListTile(
            leading: Icon(
              Icons.brightness_6_outlined,
              color: kit.colors.textPrimary,
            ),
            title: const Text('Brightness Mode'),
            subtitle: Text(
              toBeginningOfSentenceCase(state.themeMode.name) ??
                  state.themeMode.name,
            ),
            trailing: PopupMenuButton<ThemeMode>(
              enabled: isEnabled,
              icon: Icon(
                Icons.arrow_drop_down,
                color: kit.colors.textSecondary,
              ),
              tooltip: "Select Brightness Mode",
              initialValue: state.themeMode,
              onSelected: (ThemeMode newMode) =>
                  context.read<SettingsBloc>().add(UpdateTheme(newMode)),
              itemBuilder: (context) => ThemeMode.values
                  .map(
                    (mode) => PopupMenuItem<ThemeMode>(
                      value: mode,
                      child: Text(
                        toBeginningOfSentenceCase(mode.name) ?? mode.name,
                        style: kit.typography.body,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

/// The glass accents as colour drops, so a choice is seen before it is made.
class _AccentPicker extends StatelessWidget {
  const _AccentPicker({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 12,
        children: [
          for (final MapEntry(key: id, value: accent)
              in GlassConfigs.accents.entries)
            Semantics(
              button: true,
              selected: id == selected,
              child: InkWell(
                key: ValueKey('accent_$id'),
                borderRadius: BorderRadius.circular(20),
                onTap: onSelected == null
                    ? null
                    : () {
                        glassTick();
                        onSelected!(id);
                      },
                child: SizedBox(
                  width: 84,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              isDark ? accent.dark : accent.light,
                              accent.glowA,
                              accent.glowB,
                            ],
                          ),
                          border: Border.all(
                            color: id == selected
                                ? kit.colors.textPrimary
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppTheme.paletteNames[id]!,
                        style: kit.typography.labelSmall.copyWith(
                          color: kit.colors.textPrimary,
                          fontWeight: id == selected
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
