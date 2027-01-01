abstract class AppConstants {
  static const String appName = "Financial OS"; // Centralized app name

  // Backup/Restore related keys
  static const String backupMetaKey = 'metadata';
  static const String backupDataKey = 'data';
  static const String backupVersionKey = 'appVersion';
  static const String backupTimestampKey = 'backupTimestamp';
  static const String backupFormatVersionKey = 'formatVersion';
  static const String backupFormatVersion = '1.0';
  static const String backupAccountsKey = 'accounts';
  static const String backupExpensesKey = 'expenses';
  static const String backupIncomesKey = 'incomes';
}

/// External destinations opened from the settings screen.
///
/// Kept in one place so the page, the legal section and their tests all agree
/// on the exact URL rather than repeating string literals.
abstract class ExternalUrls {
  static const String help = 'https://example.com/help';
  static const String privacy = 'https://example.com/privacy';
  static const String terms = 'https://example.com/terms';
}
