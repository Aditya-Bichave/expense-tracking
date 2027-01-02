import 'package:expense_tracker/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> texts(AppLocalizations l10n) => [
    l10n.incomeVsExpense,
    l10n.comparePeriod,
    l10n.hideComparison,
    l10n.changePeriodAggregation,
    l10n.expense,
    l10n.income,
    l10n.description,
    l10n.amount,
    l10n.selectCategory,
    l10n.frequency,
    l10n.selectTime,
    l10n.dayOfWeek,
    l10n.addRecurringRule,
    l10n.editRecurringRule,
    l10n.anErrorOccurred,
    l10n.spendingByCategory,
    l10n.showPieChart,
    l10n.showBarChart,
    l10n.budgetPerformance,
    l10n.compareToPreviousPeriod,
    l10n.noBudgetsFoundForPeriod,
    l10n.spendingOverTime,
    l10n.changeGranularity,
    l10n.reportDataNotLoadedYet,
    l10n.dayOfMonth,
    l10n.ends,
    l10n.selectEndDate,
    l10n.numberOfOccurrences,
    l10n.save,
    l10n.contributionDate,
  ];

  test('every text is there in every language', () async {
    final english = texts(lookupAppLocalizations(const Locale('en')));
    for (final locale in AppLocalizations.supportedLocales) {
      final translated = texts(await AppLocalizations.delegate.load(locale));
      for (final (i, text) in translated.indexed) {
        expect(text.trim(), isNotEmpty);
        expect(text, isNot(contains(r'\n')), reason: '$locale');
        if (locale.languageCode != 'en') {
          expect(text, isNot(english[i]), reason: '$locale');
        }
      }
    }
  });
}
