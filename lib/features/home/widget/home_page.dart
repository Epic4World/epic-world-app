import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/app_routing_shortcut.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/live_ping_badge.dart';
import 'package:hiddify/features/home/widget/server_picker.dart';
import 'package:hiddify/features/home/widget/usage_bar.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the home page of a beginner, laid out the way Happ is.
///
/// One page that scrolls as a whole: the app's name and the settings button, the subscription's
/// usage bar (how much of its traffic is used), the big connect button with the live ping of the
/// server connected to under it, the three buttons of the server list (ping test, updating the
/// subscription, speed test), the automatic choice and every server of the subscription with
/// their flags and pings. The connect button belongs to the page and scrolls away with it; only
/// adding a subscription stays at the bottom, always one tap away. Everything else (connections,
/// logs, the leak test, quick settings) is out of sight here; its routes stay.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        // the page is written in Persian: its rows read right to left, whatever the phone's language
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: const [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Gap(8),
                          _HomeHeader(),
                          Gap(8),
                          // EPIC World: how much of the subscription's traffic is used
                          SubscriptionUsageBar(),
                          Gap(2),
                          ConnectionButton(),
                          // EPIC World: the live ping of the connected server, right under the button
                          LivePingBadge(),
                          Gap(12),
                          // EPIC World: the servers of the subscription, in the same scroll
                          ServerListPanel(),
                          Gap(18),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: _HomeBottomActions(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo, the app's name and the settings button, at the very top of the home page.
class _HomeHeader extends ConsumerWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    return Row(
      children: [
        const Expanded(child: HomeTitle()),
        IconButton(
          tooltip: t.pages.settings.title,
          iconSize: 30,
          onPressed: () => context.goNamed('settings'),
          icon: const Icon(Icons.settings_rounded),
        ),
      ],
    );
  }
}

/// What stays at the bottom of the page, always one tap away: adding a subscription, and on
/// Android the shortcut to App-based routing's app list ([AppRoutingShortcutButton]) beside it.
class _HomeBottomActions extends StatelessWidget {
  const _HomeBottomActions();

  @override
  Widget build(BuildContext context) {
    if (!PlatformUtils.isAndroid) return const _AddProfileButton();
    return const Row(
      children: [
        Expanded(child: _AddProfileButton()),
        Gap(8),
        AppRoutingShortcutButton(),
      ],
    );
  }
}

/// Adding a subscription. Its word is kept small so the button itself stays compact and leaves
/// the room to the servers.
class _AddProfileButton extends ConsumerWidget {
  const _AddProfileButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    return FilledButton.tonalIcon(
      key: const ValueKey('epic_add_subscription_button'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
      icon: const Icon(Icons.add_circle_outline_rounded, size: 21),
      label: Text(t.pages.profiles.add, textAlign: TextAlign.center),
    );
  }
}

/// The logo and the app's name, at the top of the home page.
class HomeTitle extends ConsumerWidget {
  const HomeTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    return Row(
      children: [
        Image.asset('assets/images/logo.png', width: 40, height: 40),
        const Gap(10),
        Flexible(
          child: Text(
            t.common.appTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
