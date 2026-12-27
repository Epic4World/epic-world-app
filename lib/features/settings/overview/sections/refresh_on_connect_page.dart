import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/features/settings/widget/preference_tile.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: refreshing a stale subscription when connecting. A page of its own, beside the
/// device info, so the switch and the interval are easy to find.
class RefreshOnConnectPage extends ConsumerWidget {
  const RefreshOnConnectPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    return Scaffold(
      appBar: AppBar(title: Text(t.pages.settings.subscription.refreshOnConnect)),
      body: ListView(
        children: [
          // when tapping connect, refresh a subscription older than the chosen interval before
          // connecting, silently falling back to the stored config when it does not answer
          SwitchListTile.adaptive(
            title: Text(t.pages.settings.subscription.refreshOnConnect),
            subtitle: Text(t.pages.settings.subscription.refreshOnConnectMsg),
            secondary: const Icon(Icons.sync_rounded),
            value: ref.watch(Preferences.refreshSubscriptionOnConnect),
            onChanged: ref.read(Preferences.refreshSubscriptionOnConnect.notifier).update,
          ),
          ChoicePreferenceWidget<int>(
            title: t.pages.settings.subscription.refreshOnConnectInterval,
            icon: Icons.schedule_rounded,
            enabled: ref.watch(Preferences.refreshSubscriptionOnConnect),
            selected: ref.watch(Preferences.refreshSubscriptionOnConnectAfter),
            preferences: ref.watch(Preferences.refreshSubscriptionOnConnectAfter.notifier),
            choices: const [0, 1, 3, 6, 12, 24, 48, 168],
            presentChoice: (hours) => switch (hours) {
              0 => t.pages.settings.subscription.refreshOnConnectEveryTime,
              1 => '1 ${t.pages.settings.subscription.refreshOnConnectHour}',
              _ => '$hours ${t.pages.settings.subscription.refreshOnConnectHours}',
            },
          ),
        ],
      ),
    );
  }
}
