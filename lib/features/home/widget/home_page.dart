import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/live_ping_badge.dart';
import 'package:hiddify/features/home/widget/server_picker.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the home page of a beginner, laid out the way Happ is.
///
/// From top to bottom: the app's name and the settings button, the subscription in use, the big
/// connect button, and right under it the ping of the server connected to (a tap tests it
/// again). Below that the servers of the subscription fill the rest of the page
/// ([ServerListPanel]): the two test buttons, the automatic choice and the scrollable list of
/// servers with their flags and pings. One more action sits at the bottom: adding a
/// subscription. Everything else (connections, logs, the leak test, quick settings) is out of
/// sight here; its routes stay.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    final activeProfile = ref.watch(activeProfileProvider).value;

    return Scaffold(
      body: SafeArea(
        // the page is written in Persian: its rows read right to left, whatever the phone's language
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Gap(8),
                    Row(
                      children: [
                        const Expanded(child: HomeTitle()),
                        IconButton(
                          tooltip: t.pages.settings.title,
                          iconSize: 30,
                          onPressed: () => context.goNamed('settings'),
                          icon: const Icon(Icons.settings_rounded),
                        ),
                      ],
                    ),
                    const Gap(4),
                    _SubscriptionBadge(profileName: activeProfile?.name),
                    const ConnectionButton(),
                    // EPIC World: the live ping of the connected server, right under the button
                    const LivePingBadge(),
                    const Gap(8),
                    // EPIC World: the servers of the subscription, always on this page
                    const Expanded(child: ServerListPanel()),
                    const Gap(10),
                    FilledButton.tonalIcon(
                      key: const ValueKey('epic_add_subscription_button'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                      onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 26),
                      label: Text(
                        t.pages.profiles.add,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Gap(12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The subscription in use, in one plain pill under the header: its name, or a word that there is
/// none yet (the connect button then opens the add sheet itself).
class _SubscriptionBadge extends StatelessWidget {
  const _SubscriptionBadge({required this.profileName});

  final String? profileName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = (profileName ?? '').trim();
    final label = name.isEmpty ? 'هنوز اشتراکی اضافه نشده' : 'اشتراک: $name';
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5, color: scheme.onSecondaryContainer),
        ),
      ),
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
