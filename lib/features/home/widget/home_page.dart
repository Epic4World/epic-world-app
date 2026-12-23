import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/server_picker.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the home page of a beginner. One big connect button with its status, the name of
/// the subscription in use, a box under the button with the server in use (a tap opens the list
/// of servers to pick another, or the automatic fastest choice), and one other action: adding a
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
                padding: const EdgeInsets.symmetric(horizontal: 20),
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
                    Expanded(
                      // scrolls instead of overflowing when the badge, the button and the server
                      // selector do not fit a short window
                      child: LayoutBuilder(
                        builder: (context, constraints) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: constraints.maxHeight),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _SubscriptionBadge(profileName: activeProfile?.name),
                                const Gap(6),
                                const ConnectionButton(),
                                // EPIC World: the server in use, a tap opens the list to pick another
                                const Gap(18),
                                const ServerPickerCard(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('epic_add_subscription_button'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                      onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
                      label: Text(
                        t.pages.profiles.add,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Gap(16),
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
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSecondaryContainer),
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
