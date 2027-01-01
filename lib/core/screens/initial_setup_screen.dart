import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/data/countries.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/money_orb.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_button.dart';
import 'package:expense_tracker/ui_bridge/bridge_bottom_sheet.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class InitialSetupScreen extends StatefulWidget {
  const InitialSetupScreen({super.key});

  @override
  State<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends State<InitialSetupScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<SettingsBloc>().add(const ResetSkipSetupFlag());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsBloc = context.watch<SettingsBloc>();
    final currentCountryCode = settingsBloc.state.selectedCountryCode;
    final currentCountry = AppCountries.findCountryByCode(currentCountryCode);

    return BridgeScaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SafeArea(
                  bottom: false,
                  child: Center(
                    child: MoneyOrb(
                      level: 0.62,
                      size: 168,
                      semanticLabel: 'Savings filling up',
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                GlassEntrance(
                  child: Text(
                    'Spend today.\nStill save.',
                    style: context.kit.typography.display,
                  ),
                ),
                const SizedBox(height: 12),
                GlassEntrance(
                  index: 1,
                  child: Text(
                    'See what’s safe to spend, catch what’s leaking, and '
                    'split the rest with friends.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                GlassEntrance(
                  index: 2,
                  child: FilledButton(
                    onPressed: () => context.go(RouteNames.login),
                    child: const Text('Sign Up / Log In'),
                  ),
                ),
                const SizedBox(height: 12),
                GlassEntrance(
                  index: 3,
                  child: OutlinedButton(
                    onPressed: () {
                      log.info('[InitialSetup] Demo Mode button tapped.');
                      context.read<SettingsBloc>().add(const EnterDemoMode());
                      context.go(RouteNames.dashboard);
                    },
                    child: const Text('Explore Demo Mode'),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    BridgeTextButton(
                      onPressed: () {
                        log.info('[InitialSetup] Skip button tapped.');
                        context.read<SettingsBloc>().add(const SkipSetup());
                        context.go(RouteNames.dashboard);
                      },
                      child: const Text('Skip for Now'),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.language_rounded, size: 20),
                      label: Text(
                        currentCountry != null
                            ? 'Currency: ${currentCountry.name} (${currentCountry.currencySymbol})'
                            : 'Select Currency',
                      ),
                      onPressed: () => _showCurrencyPicker(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCurrencyPicker(BuildContext context) {
    bridgeShowModalBottomSheet(
      context: context,
      builder: (builderContext) {
        return BlocProvider.value(
          value: BlocProvider.of<SettingsBloc>(context),
          child: const CurrencyPickerSheet(),
        );
      },
    );
  }
}

class CurrencyPickerSheet extends StatelessWidget {
  const CurrencyPickerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsBloc = context.watch<SettingsBloc>();
    final currentCode = settingsBloc.state.selectedCountryCode;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(top: 8.0, bottom: 8.0),
        child: Wrap(
          children: <Widget>[
            Padding(
              padding: context.space.allLg,
              child: Text(
                'Select Your Currency',
                style: theme.textTheme.titleLarge,
              ),
            ),
            const Divider(height: 1),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.5,
              ),
              child: RadioGroup<String>(
                groupValue: currentCode,
                onChanged: (value) {
                  if (value != null) {
                    context.read<SettingsBloc>().add(UpdateCountry(value));
                    Navigator.pop(context);
                  }
                },
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: AppCountries.availableCountries.length,
                  itemBuilder: (context, index) {
                    final country = AppCountries.availableCountries[index];
                    return RadioListTile<String>(
                      title: Text(
                        '${country.name} (${country.currencySymbol})',
                      ),
                      value: country.code,
                      activeColor: theme.colorScheme.primary,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
