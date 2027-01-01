import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';

class GlassDestination {
  const GlassDestination({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// A floating bar: two destinations, the add button, two more.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onAdd,
    required this.addTooltip,
  }) : assert(destinations.length == 4);

  final List<GlassDestination> destinations;

  /// Null while a page is open that is not in the bar.
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onAdd;
  final String addTooltip;

  @override
  Widget build(BuildContext context) {
    Widget item(int index) => Expanded(
      child: _NavItem(
        destination: destinations[index],
        selected: index == selectedIndex,
        onTap: () {
          glassTick();
          onSelected(index);
        },
      ),
    );

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LiquidGlass(
          frosted: true,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          borderRadius: BorderRadius.circular(32),
          child: Row(
            children: [
              item(0),
              item(1),
              _AddButton(onPressed: onAdd, tooltip: addTooltip),
              item(2),
              item(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed, required this.tooltip});

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressableScale(
      scale: 0.88,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            key: const ValueKey('glass_nav_add'),
            tooltip: tooltip,
            onPressed: () {
              glassTick();
              onPressed();
            },
            style: IconButton.styleFrom(
              fixedSize: const Size.square(56),
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
            ),
            icon: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final GlassDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final color = selected ? kit.colors.primary : kit.colors.textSecondary;
    final duration = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 320);

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutBack,
                padding: EdgeInsets.symmetric(
                  horizontal: selected ? 18 : 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: kit.colors.primary.withValues(
                    alpha: selected ? 0.18 : 0,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: AnimatedSwitcher(
                  duration: duration,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    selected ? destination.activeIcon : destination.icon,
                    key: ValueKey(selected),
                    color: color,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  destination.label,
                  maxLines: 1,
                  style: kit.typography.labelSmall.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same destinations down the side, for tablets and the web.
class GlassNavRail extends StatelessWidget {
  const GlassNavRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onAdd,
    required this.addTooltip,
  });

  final List<GlassDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onAdd;
  final String addTooltip;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return SafeArea(
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
        child: LiquidGlass(
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(32),
          child: SizedBox(
            width: 184,
            child: ListView(
              children: [
                // The full text would be cut off here.
                Tooltip(
                  message: addTooltip,
                  child: FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add'),
                  ),
                ),
                const SizedBox(height: 16),
                for (final (index, destination) in destinations.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ListTile(
                      selected: index == selectedIndex,
                      selectedColor: kit.colors.primary,
                      selectedTileColor: kit.colors.primary.withValues(
                        alpha: 0.16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      leading: Icon(
                        index == selectedIndex
                            ? destination.activeIcon
                            : destination.icon,
                      ),
                      title: Text(
                        destination.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => onSelected(index),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
