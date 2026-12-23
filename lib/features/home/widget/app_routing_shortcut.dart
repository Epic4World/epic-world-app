import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World, Android only: the shortcut at the bottom of the home page to App-based routing's
/// app list, where the apps that go through the VPN (proxy only) or the ones that skip it (bypass)
/// are chosen.
///
/// App-based routing is off until the user turns it on, and its app list only works while it is
/// on (`Preferences.perAppProxyModeInUse` is null otherwise), so a tap while it is off opens
/// Settings → Routing, where the switch sits at the top above the app list. Once it is on, the
/// button goes straight to the app list.
class AppRoutingShortcutButton extends ConsumerWidget {
  const AppRoutingShortcutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    return Tooltip(
      message: t.pages.settings.routing.appBasedRouting.title,
      child: OutlinedButton.icon(
        key: const ValueKey('epic_app_routing_shortcut'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        onPressed: () => context.goNamed(ref.read(Preferences.perAppProxyEnabled) ? 'appList' : 'routingOptions'),
        icon: const Icon(Icons.apps_rounded, size: 20),
        label: Text(t.pages.home.appRoutingShortcut, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
