// This file centralizes the shared enums for the UI Kit components.
// All new components should rely on these variants where possible.

/// Standard visual variants for components.
enum UiVariant {
  /// The main, high-emphasis style (e.g., filled button)
  primary,

  /// The secondary, medium-emphasis style (e.g., outlined button)
  secondary,

  /// Low-emphasis or transparent style (e.g., text button)
  ghost,

  /// Destructive action style (e.g., delete button)
  destructive,

  /// Secondary destructive style (e.g., outlined delete button)
  destructiveSecondary,

  /// Success state style
  success,

  /// Warning state style
  warning,

  /// Info state style
  info,
}
