import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/app_routing_shortcut.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/live_ping_badge.dart';
import 'package:hiddify/features/home/widget/server_picker.dart';
import 'package:hiddify/features/home/widget/service_mode_toggle.dart';
import 'package:hiddify/features/home/widget/usage_bar.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the home page of a beginner, laid out the way Happ is.
///
/// One page that scrolls as a whole: the app's name and the + button that adds a subscription,
/// the subscription's usage bar (how much of its traffic is used), the big connect button with
/// the live ping of the server connected to under it, the three buttons of the server list (ping
/// test, updating the subscription, speed test), the automatic choice and every server of the
/// subscription with their flags and pings. The connect button belongs to the page and scrolls
/// away with it. At the bottom, on Android only, the VPN-apps shortcut stays one tap away.
/// Everything else (connections, logs, the leak test, quick settings) is out of sight here; its
/// routes stay. On Windows the two connection modes, TUN and the system proxy, sit in a pill
/// right under the ping badge, so the mode can be changed at any moment without opening quick
/// settings.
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
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Gap(8),
                          const _HomeHeader(),
                          const Gap(8),
                          // EPIC World: how much of the subscription's traffic is used
                          const SubscriptionUsageBar(),
                          const Gap(2),
                          const ConnectionButton(),
                          // EPIC World: the live ping of the connected server, right under the button
                          const LivePingBadge(),
                          // EPIC World, Windows: TUN or the system proxy, a tap away while connected
                          if (PlatformUtils.isWindows) ...[
                            const Gap(10),
                            const Center(child: ServiceModeToggle()),
                          ],
                          const Gap(12),
                          // EPIC World: the servers of the subscription, in the same scroll
                          const ServerListPanel(),
                          const Gap(18),
                        ],
                      ),
                    ),
                  ),
                  if (PlatformUtils.isAndroid)
                    const Padding(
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

/// The logo and the app's name, with the + button that adds a subscription at the very top of
/// the home page. Settings is a destination of the navigation bar (the rail on a PC), so it
/// needs no button here.
class _HomeHeader extends ConsumerWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    return Row(
      children: [
        const Expanded(child: HomeTitle()),
        IconButton(
          key: const ValueKey('epic_add_subscription_button'),
          tooltip: t.pages.profiles.add,
          iconSize: 30,
          onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

/// What stays at the bottom of the page, always one tap away, on Android only: the shortcut to
/// App-based routing's app list ([AppRoutingShortcutButton]). Adding a subscription is the + in
/// the header now, so nothing else sits down here.
class _HomeBottomActions extends StatelessWidget {
  const _HomeBottomActions();

  @override
  Widget build(BuildContext context) {
    return const AppRoutingShortcutButton();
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
