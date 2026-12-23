import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/active/ip_widget.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/proxy/widget/proxy_tile.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the server box right under the big connect button, on the same home screen.
///
/// It says which server the connection is on (and its flag), with a plain word for how it was
/// chosen: the fastest (automatic) or by hand. A tap opens the list of servers ([ServerPickerSheet])
/// to pick one; the top row of the list goes back to the automatic, fastest choice. Nothing here
/// is a new page or tab: a beginner never has to leave the home screen's one button flow.
class ServerPickerCard extends ConsumerWidget {
  const ServerPickerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = ref.watch(translationsProvider).requireValue;
    // no subscription yet: there is no server to speak of, and the big button already offers
    // to add one (the box would only be noise for someone who has not started)
    final profile = ref.watch(activeProfileProvider).value;
    if (profile == null) return const SizedBox.shrink();

    final autoGoal = ref.watch(ConfigOptions.defaultProxy).usesBalanceGroup;
    final card = ref.watch(activeProxyCardProvider);
    final running = ref.watch(serviceRunningProvider);
    final server = card?.server;

    final String title;
    final String subtitle;
    if (card != null && server != null) {
      title = server.displayName(t);
      final group = card.group;
      if (group == null) {
        subtitle = 'انتخاب دستی';
      } else if (group == lowestGroupTag) {
        subtitle = 'سریعترین سرور (خودکار)';
      } else if (group == balanceGroupTag) {
        subtitle = 'انتخاب خودکار';
      } else {
        subtitle = 'گروه خودکار';
      }
    } else {
      title = autoGoal ? 'خودکار' : 'سریعترین (خودکار)';
      subtitle = running ? 'در حال آماده شدن لیست سرورها…' : 'برای عوض کردن سرور، اینجا را بزن';
    }

    return Semantics(
      button: true,
      label: 'سرور فعلی: $title. $subtitle. برای دیدن لیست سرورها بزن.',
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: .55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .55)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showServerPicker(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 12, 10),
              child: Row(
                children: [
                  _ServerFlag(server: server),
                  const Gap(12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                        const Gap(2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const Gap(6),
                  Icon(Icons.expand_more_rounded, size: 32, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The flag of the server in use: a bolt in a circle until the core has looked one up.
class _ServerFlag extends StatelessWidget {
  const _ServerFlag({this.server});

  final OutboundInfo? server;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = server;
    if (s == null) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
        child: Icon(Icons.bolt_rounded, color: scheme.onPrimaryContainer, size: 28),
      );
    }
    return SizedBox(
      width: 44,
      height: 44,
      child: Center(child: proxyCountryFlag(s.flagCountries(ProxyFlag.bubble), size: 44)),
    );
  }
}

Future<void> showServerPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheetContext) => Directionality(
      // Persian labels and phone numbers read right to left, whatever the phone's language
      textDirection: TextDirection.rtl,
      child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.84,
        child: const ServerPickerSheet(),
      ),
    ),
  );
}

/// The list of servers, opened by the box under the connect button: the automatic (fastest)
/// choice on top, then every server of the subscription, fastest first (the core sends them so).
/// One tap picks and closes; the home screen's box then shows the new server.
class ServerPickerSheet extends ConsumerWidget {
  const ServerPickerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final running = ref.watch(serviceRunningProvider);
    final overview = ref.watch(proxiesOverviewNotifierProvider);
    // the main group (all the subscription's servers), even if the proxies page last switched
    // to a routing rule's group: this list is about the home screen's connection
    final main = running && overview.hasValue ? ref.read(proxiesOverviewNotifierProvider.notifier).mainGroup : null;

    final Widget body;
    if (!running) {
      body = _PickerMessage(
        icon: Icons.power_settings_new_rounded,
        title: 'اول وصل شو',
        text: 'برای دیدن و انتخاب سرورها، اول دکمهٔ بزرگ اتصال را در صفحهٔ اصلی بزن.',
        actionLabel: 'باشه',
        onAction: () => Navigator.of(context).pop(),
      );
    } else if (overview.hasError && !overview.hasValue) {
      body = _PickerMessage(
        icon: Icons.refresh_rounded,
        title: 'لیست سرورها نیامد',
        text: 'دوباره امتحان کن.',
        actionLabel: 'تلاش دوباره',
        onAction: () => ref.invalidate(proxiesOverviewNotifierProvider),
      );
    } else if (main == null) {
      body = const _PickerMessage(
        icon: Icons.hourglass_top_rounded,
        title: 'در حال آماده کردن لیست سرورها…',
        text: 'چند لحظه صبر کن.',
      );
    } else {
      body = _PickerList(group: main);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'انتخاب سرور',
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'بستن',
                iconSize: 30,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class _PickerList extends ConsumerWidget {
  const _PickerList({required this.group});

  final OutboundGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final notifier = ref.read(proxiesOverviewNotifierProvider.notifier);
    final usesBalance = ref.watch(ConfigOptions.defaultProxy).usesBalanceGroup;
    final autoTag = usesBalance ? balanceGroupTag : lowestGroupTag;
    final autoSelected = group.selected == lowestGroupTag || group.selected == balanceGroupTag || group.selected == autoTag;
    final autoTitle = usesBalance ? 'انتخاب خودکار' : 'سریعترین (خودکار)';
    final autoSubtitle = usesBalance ? 'طبق تنظیمات «انتخاب خودکار»' : 'خودش سریعترین سرور را انتخاب میکند';

    // the subscription's servers only (the automatic groups are the row on top), the ones in
    // use first and the resting ones after, each part in the fast-first order the core sent
    final servers = group.items.where((p) => !p.isGroup).toList();
    final ordered = [...servers.where((p) => !p.resting), ...servers.where((p) => p.resting)];

    void select(String tag) {
      // the row highlights at the tap (optimistic); the core's own update follows on its stream
      unawaited(notifier.changeProxy(group.tag, tag));
      Navigator.of(context).pop();
    }

    // bigger type in the rows than the generic list, for the same older eyes as the home screen
    final rowsTheme = theme.copyWith(
      listTileTheme: theme.listTileTheme.copyWith(
        titleTextStyle: theme.textTheme.titleMedium?.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        subtitleTextStyle: theme.textTheme.bodyMedium?.copyWith(fontSize: 15, color: scheme.onSurfaceVariant),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _AutoTile(
            title: autoTitle,
            subtitle: autoSubtitle,
            selected: autoSelected,
            onTap: () => select(autoTag),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 6),
          child: Text(
            'یا یک سرور را دستی انتخاب کن',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ordered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'سروری در این اشتراک نیست',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17, color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              : Theme(
                  data: rowsTheme,
                  child: ListView.builder(
                    padding: const EdgeInsetsDirectional.only(start: 8, end: 8, bottom: 16),
                    itemCount: ordered.length,
                    itemBuilder: (context, index) {
                      final server = ordered[index];
                      return ProxyTile(
                        server,
                        key: ValueKey(server.tag),
                        selected: group.selected == server.tag,
                        quiet: true,
                        onTap: () => select(server.tag),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

/// The automatic (fastest) choice, at the top of the list: one tap goes back to it from any
/// server picked by hand.
class _AutoTile extends StatelessWidget {
  const _AutoTile({required this.title, required this.subtitle, required this.selected, required this.onTap});

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                  child: Icon(Icons.bolt_rounded, color: scheme.onPrimary, size: 30),
                ),
                const Gap(12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w800, color: fg)),
                      const Gap(2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 30,
                  color: selected ? scheme.primary : scheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain centered note in the sheet: the list is not there yet, or cannot be seen before
/// connecting, with one big optional button.
class _PickerMessage extends StatelessWidget {
  const _PickerMessage({required this.icon, required this.title, required this.text, this.actionLabel, this.onAction});

  final IconData icon;
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: scheme.primary),
            const Gap(16),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
            const Gap(10),
            Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17, height: 1.5, color: scheme.onSurfaceVariant)),
            if (onAction != null) ...[
              const Gap(24),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(200, 56),
                  textStyle: theme.textTheme.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
                ),
                onPressed: onAction,
                child: Text(actionLabel ?? 'باشه'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
