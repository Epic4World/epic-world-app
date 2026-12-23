import 'dart:async';
import 'dart:math' as math;

import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/widget/live_ping_badge.dart';
import 'package:hiddify/features/home/widget/marquee_text.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/notifier/profile_notifier.dart';
import 'package:hiddify/features/proxy/active/ip_widget.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/proxy/widget/upload_speed.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hiddify/utils/text_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the servers of the subscription, right under the connect button on the home page,
/// the way Happ shows them.
///
/// From top to bottom: three buttons in one row ("تست پینگ" pings every server and writes each
/// result beside it, "بروزرسانی اشتراک" fetches the subscription again so its servers and its
/// usage bar catch up, and "تست سرعت" tests the speed of every server of the subscription, the
/// resting ones included), the automatic (fastest) choice as a row of its own, and then every
/// server of the subscription as a list: flag, name, its ping in milliseconds (and its speed
/// once tested). A name longer than the row glides sideways the way [MarqueeText] tells. The
/// list is not a scroll of its own: it
/// is part of the home page, which scrolls as one piece (the connect button scrolls away with
/// it). A tap picks a server and connects through it at once; keeping a finger on a row opens the
/// sheet of that server ([showServerActions]) with its own ping test and speed test. Nothing here
/// is a new page or tab.
class ServerListPanel extends ConsumerWidget {
  const ServerListPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(activeProfileProvider).value;
    final running = ref.watch(serviceRunningProvider);
    final overview = ref.watch(proxiesOverviewNotifierProvider);
    final notifier = ref.read(proxiesOverviewNotifierProvider.notifier);
    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.serverList;

    if (profile == null) {
      return _PanelMessage(
        icon: Icons.playlist_add_rounded,
        text: s.noProfile,
      );
    }
    if (!running) {
      return _PanelMessage(
        icon: Icons.power_settings_new_rounded,
        text: s.notConnected,
      );
    }
    // the main group (all the subscription's servers), even if the proxies page last switched
    // to a routing rule's group: this list is about the home screen's connection
    final main = overview.hasValue ? notifier.mainGroup : null;
    if (main != null) return _LoadedServerList(group: main);
    if (overview.hasError) {
      return _PanelMessage(
        icon: Icons.refresh_rounded,
        title: s.loadFailedTitle,
        text: s.loadFailed,
        actionLabel: s.retry,
        onAction: () => ref.invalidate(proxiesOverviewNotifierProvider),
      );
    }
    return _PanelMessage(
      icon: Icons.hourglass_top_rounded,
      text: s.loading,
      loading: true,
    );
  }
}

/// The list itself, once the core has sent the main group: the two test buttons, the automatic
/// choice, and the servers.
class _LoadedServerList extends ConsumerStatefulWidget {
  const _LoadedServerList({required this.group});

  final OutboundGroup group;

  @override
  ConsumerState<_LoadedServerList> createState() => _LoadedServerListState();
}

class _LoadedServerListState extends ConsumerState<_LoadedServerList> {
  bool _pingBusy = false;
  bool _speedBusy = false;
  bool _updateBusy = false;

  /// How many servers the running speed test has finished and how many it walks through; shown
  /// on the button ("تست سرعت ۳ از ۲۴") so a long list does not look stuck.
  int _speedDone = 0;
  int _speedTotal = 0;

  OutboundGroup get _group => widget.group;

  /// The subscription's servers (the automatic groups are the row on top), the ones in use
  /// first and the resting ones after, each part in the fast-first order the core sent.
  List<OutboundInfo> get _servers {
    final all = <OutboundInfo>[];
    for (final p in _group.items) {
      if (!p.isGroup) all.add(p);
    }
    return [...all.where((p) => !p.resting), ...all.where((p) => p.resting)];
  }

  /// The row highlights at the tap (optimistic); the core's own update follows on its stream.
  void _select(String tag) {
    unawaited(ref.read(proxiesOverviewNotifierProvider.notifier).changeProxy(_group.tag, tag));
  }

  /// Fetches the active subscription again, the way the profiles page does: the list of servers,
  /// their pings and the usage bar are renewed, and the core reconnects when the connection is
  /// on. A failure is reported by the update notifier in its own dialog; the list stays as it was.
  Future<void> _updateSubscription() async {
    if (_updateBusy) return;
    final profile = ref.read(activeProfileProvider).value;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (profile is! RemoteProfileEntity) {
      final s = ref.read(translationsProvider).requireValue.pages.home.serverList;
      messenger?.showSnackBar(
        SnackBar(content: Text(s.notUpdatable), duration: const Duration(seconds: 3)),
      );
      return;
    }
    setState(() => _updateBusy = true);
    try {
      await ref.read(updateProfileNotifierProvider(profile.id).notifier).updateProfile(profile);
    } catch (_) {
      // the update notifier already showed what went wrong
    } finally {
      if (mounted) setState(() => _updateBusy = false);
    }
  }

  /// Pings every server of the subscription, a few at a time; each row fills in as its answer
  /// arrives (the resting ones are woken for their test, as the proxies page does).
  Future<void> _pingAll() async {
    if (_pingBusy) return;
    final tags = <String>[];
    for (final p in _group.items) {
      if (!p.isGroup) tags.add(p.tag);
    }
    if (tags.isEmpty) return;
    setState(() => _pingBusy = true);
    try {
      await ref.read(proxiesOverviewNotifierProvider.notifier).urlTestProxies(tags);
    } finally {
      if (mounted) setState(() => _pingBusy = false);
    }
  }

  /// Tests the speed of EVERY server of the subscription, one after the other: the download
  /// and then the upload of each, as the sheet of one server does (not the "speed test
  /// direction" setting, so every row gets both numbers).
  ///
  /// No limit and no "fastest only" here: every server of the list is walked through, the
  /// resting (asleep) ones included, each by its own tag, which wakes it for its test the same
  /// way a ping of a resting server does. (Before, a list short enough was handed to the core
  /// as a whole and only the awake servers were counted, so on a subscription the core keeps
  /// mostly at rest only the first few rows were tested; a longer list went through
  /// fastestProxies with its cap. Both are gone.)
  /// The button shows how far it has got ("تست سرعت ۳ از ۲۴") and stays busy until the last
  /// server is done; the row being tested shows "تست دانلود…" / "تست آپلود…" as the core
  /// reports it.
  Future<void> _speedAll() async {
    if (_speedBusy) return;
    final tags = <String>[];
    for (final p in _group.items) {
      if (!p.isGroup) tags.add(p.tag);
    }
    if (tags.isEmpty) return;
    final notifier = ref.read(proxiesOverviewNotifierProvider.notifier);
    setState(() {
      _speedBusy = true;
      _speedDone = 0;
      _speedTotal = tags.length;
    });
    try {
      for (var i = 0; i < tags.length; i++) {
        // the home page may be left mid-run: the notifier reads its providers on every call
        if (!mounted) break;
        await notifier.downloadTest(tags[i]);
        if (!mounted) break;
        await notifier.uploadTest(tags[i]);
        if (!mounted) break;
        setState(() => _speedDone = i + 1);
      }
    } finally {
      if (mounted) setState(() => _speedBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final group = widget.group;
    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.serverList;
    final fa = t.$meta.locale.languageCode == 'fa';
    final usesBalance = ref.watch(ConfigOptions.defaultProxy).usesBalanceGroup;
    final autoTag = usesBalance ? balanceGroupTag : lowestGroupTag;
    final selected = group.selected;
    final autoSelected = selected == lowestGroupTag || selected == balanceGroupTag;
    final autoTitle = usesBalance ? s.auto : s.fastestAuto;
    final autoSubtitle = usesBalance ? s.autoBalanceHint : s.autoFastestHint;
    final speedLabel = !_speedBusy || _speedTotal <= 0
        ? s.speedTest
        : s.speedTestCount(
            done: localizeDigits('${math.min(_speedDone + 1, _speedTotal)}', persian: fa),
            total: localizeDigits('$_speedTotal', persian: fa),
          );

    final servers = _servers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionButton(
                  icon: Icons.network_ping_rounded,
                  label: s.pingTest,
                  hint: s.pingAllHint,
                  busy: _pingBusy,
                  onTap: _pingAll,
                ),
              ),
              const Gap(8),
              Expanded(
                child: _ActionButton(
                  icon: Icons.refresh_rounded,
                  label: s.update,
                  hint: s.updateHint,
                  busy: _updateBusy,
                  onTap: _updateSubscription,
                ),
              ),
              const Gap(8),
              Expanded(
                child: _ActionButton(
                  icon: Icons.speed_rounded,
                  label: speedLabel,
                  hint: s.speedAllHint,
                  busy: _speedBusy,
                  onTap: _speedAll,
                ),
              ),
            ],
          ),
        ),
        const Gap(10),
        _AutoTile(
          title: autoTitle,
          subtitle: autoSubtitle,
          selected: autoSelected,
          onTap: () => _select(autoTag),
        ),
        const Gap(8),
        if (servers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Text(
              s.empty,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17, color: scheme.onSurfaceVariant),
            ),
          )
        else
          // the home page is one scroll, so the list only lays its rows out and never scrolls itself
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: servers.length,
            itemBuilder: (context, index) {
              final server = servers[index];
              return Padding(
                key: ValueKey(server.tag),
                padding: const EdgeInsets.only(bottom: 6),
                child: _ServerRow(
                  server: server,
                  selected: selected == server.tag,
                  onTap: () => _select(server.tag),
                  onLongPress: () => showServerActions(context, server.tag),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// One of the three buttons in the row above the list: an icon over a short word, tall enough
/// for a thumb and narrow enough that all three sit side by side on a small phone; a small
/// spinner takes the icon's place while its work runs. [hint] is the long explanation a screen
/// reader or a long press tells.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.hint, required this.busy, required this.onTap});

  final IconData icon;
  final String label;
  final String hint;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: hint,
      child: FilledButton.tonal(
        onPressed: busy ? null : onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(68),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.25),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6))
            else
              Icon(icon, size: 25),
            const Gap(4),
            Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

/// The automatic (fastest) choice, right above the servers: one tap goes back to it from any
/// server picked by hand. It looks selected (filled, with a tick) while the core runs on it.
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
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: .5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 1.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                  child: Icon(Icons.bolt_rounded, color: scheme.onPrimary, size: 28),
                ),
                const Gap(10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: fg),
                      ),
                      const Gap(1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(6),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 28,
                  color: selected ? scheme.onPrimaryContainer : scheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One server in the list: its flag, its name, its ping in milliseconds (green, orange or red by
/// how quick it is) and its speed once tested. A tap picks it; keeping a finger on it opens the
/// sheet of its own tests.
class _ServerRow extends ConsumerWidget {
  const _ServerRow({required this.server, required this.selected, required this.onTap, required this.onLongPress});

  final OutboundInfo server;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.serverList;
    final sheet = t.pages.home.serverSheet;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final muted = selected ? scheme.onPrimaryContainer.withValues(alpha: .75) : scheme.onSurfaceVariant;

    final delay = server.urlTestDelay;
    final valid = ConnectionConst.isValidDelay(delay);
    final resting = server.resting;
    final failed = !resting && !valid && (delay >= ConnectionConst.maxDelay || delay < 0 || server.status == Status.FAILED);

    final name = server.displayName(t);
    final fa = t.$meta.locale.languageCode == 'fa';

    // the speeds a row shows under the server's name, once it has been speed-tested: the upload
    // and the download (bytes a second; 0 untested, below zero failed). Empty before any test.
    String speedSummary() {
      final parts = <String>[];
      final up = server.uploadSpeed.toInt();
      final down = server.downloadSpeed.toInt();
      if (server.uploadTesting || server.uploadQueued) {
        parts.add(sheet.testingUpload);
      } else if (up > 0) {
        parts.add(sheet.uploadSpeed(speed: formatMbps(up)));
      } else if (up < 0) {
        parts.add(sheet.uploadFailed);
      }
      if (server.downloadTesting || server.downloadQueued) {
        parts.add(sheet.testingDownload);
      } else if (down > 0) {
        parts.add(sheet.downloadSpeed(speed: formatMbps(down)));
      } else if (down < 0) {
        parts.add(sheet.downloadFailed);
      }
      return parts.join(' · ');
    }

    final speed = speedSummary();

    final semantic = StringBuffer(name);
    if (valid) {
      semantic.write(s.semanticPing(delay: localizeDigits('$delay', persian: fa)));
    } else if (failed) {
      semantic.write(s.semanticPingFailed);
    }
    if (selected) semantic.write(s.semanticSelected);
    semantic.write(s.semanticHint);

    final Widget ping;
    if (valid) {
      ping = Text(
        '$delay ms',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontSize: 15,
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: epicPingColor(context, delay),
        ),
      );
    } else if (resting) {
      ping = Icon(Icons.bedtime_outlined, size: 18, color: muted);
    } else if (failed) {
      ping = Icon(Icons.wifi_off_rounded, size: 18, color: scheme.error);
    } else {
      ping = Text('—', style: TextStyle(fontSize: 16, height: 1.15, fontWeight: FontWeight.w700, color: muted));
    }

    return Semantics(
      button: true,
      selected: selected,
      label: semantic.toString(),
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: .5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 1.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: Center(
                      child: proxyCountryFlag(server.flagCountries(ProxyFlag.bubble), size: 40),
                    ),
                  ),
                  const Gap(10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // a long name glides sideways inside its own column so it can be read whole
                        MarqueeText(
                          name,
                          style: theme.textTheme.titleMedium?.copyWith(fontSize: 17.5, fontWeight: FontWeight.w700, color: fg),
                        ),
                        if (speed.isNotEmpty) ...[
                          const Gap(2),
                          Text(
                            speed,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w600, color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Gap(6),
                  SizedBox(width: 62, child: Align(alignment: AlignmentDirectional.centerEnd, child: ping)),
                  const Gap(6),
                  Icon(
                    selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 26,
                    color: selected ? scheme.onPrimaryContainer : scheme.outline.withValues(alpha: .8),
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

/// The sheet of one server, opened by keeping a finger on its row: its name and flag, its ping
/// and its speeds, and two big buttons that test this server only. Closing it is the handle or
/// the cross; the home list stays as it was underneath.
Future<void> showServerActions(BuildContext context, String tag) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheetContext) => _ServerActionsSheet(tag: tag),
  );
}

OutboundInfo? _findServer(OutboundGroup? group, String tag) {
  if (group == null) return null;
  for (final p in group.items) {
    if (!p.isGroup && p.tag == tag) return p;
  }
  return null;
}

class _ServerActionsSheet extends ConsumerStatefulWidget {
  const _ServerActionsSheet({required this.tag});

  final String tag;

  @override
  ConsumerState<_ServerActionsSheet> createState() => _ServerActionsSheetState();
}

class _ServerActionsSheetState extends ConsumerState<_ServerActionsSheet> {
  bool _pinging = false;
  bool _speeding = false;

  /// Pings this server alone. The notifier waits for the core to finish, so the button's spinner
  /// stays until the new ping is in.
  Future<void> _testPing() async {
    if (_pinging) return;
    setState(() => _pinging = true);
    try {
      await ref.read(proxiesOverviewNotifierProvider.notifier).urlTest(widget.tag);
    } finally {
      if (mounted) setState(() => _pinging = false);
    }
  }

  /// Tests this server's download and then its upload, as the app's "both" speed test does: the
  /// core runs the two in turn, never at once. The numbers appear in the card and in the list.
  Future<void> _testSpeed() async {
    if (_speeding) return;
    setState(() => _speeding = true);
    try {
      final notifier = ref.read(proxiesOverviewNotifierProvider.notifier);
      await notifier.downloadTest(widget.tag);
      await notifier.uploadTest(widget.tag);
    } finally {
      if (mounted) setState(() => _speeding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.serverSheet;
    final overview = ref.watch(proxiesOverviewNotifierProvider);
    final notifier = ref.read(proxiesOverviewNotifierProvider.notifier);
    final main = overview.hasValue ? notifier.mainGroup : null;
    final server = _findServer(main, widget.tag);

    final Widget content;
    if (server == null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 44, color: scheme.onSurfaceVariant),
          const Gap(12),
          Text(
            s.gone,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const Gap(16),
          FilledButton.tonal(onPressed: () => Navigator.of(context).pop(), child: Text(t.common.ok)),
        ],
      );
    } else {
      final delay = server.urlTestDelay;
      final valid = ConnectionConst.isValidDelay(delay);
      final pingFailed = delay >= ConnectionConst.maxDelay || delay < 0 || server.status == Status.FAILED;
      final up = server.uploadSpeed.toInt();
      final down = server.downloadSpeed.toInt();

      final Widget pingValue;
      if (_pinging) {
        pingValue = _BusyLine(label: s.gettingPing);
      } else if (valid) {
        pingValue = Text(
          s.pingMs(delay: delay),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: epicPingColor(context, delay)),
        );
      } else if (pingFailed) {
        pingValue = Text(
          s.pingFailed,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.error),
        );
      } else {
        pingValue = Text(s.notTestedYet, style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant));
      }

      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Center(child: proxyCountryFlag(server.flagCountries(ProxyFlag.bubble), size: 42)),
              ),
              const Gap(12),
              Expanded(
                child: MarqueeText(
                  server.displayName(t),
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: t.common.close,
                iconSize: 28,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const Gap(8),
          _InfoCard(icon: Icons.network_ping_rounded, title: s.ping, child: pingValue),
          const Gap(10),
          _InfoCard(
            icon: Icons.speed_rounded,
            title: s.speed,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SpeedLine(
                  label: s.download,
                  speed: down,
                  testing: server.downloadTesting || server.downloadQueued,
                  waiting: _speeding,
                  testingLabel: s.testing,
                  failedLabel: s.failed,
                  waitingLabel: s.waiting,
                  notTestedLabel: s.notTested,
                ),
                const Gap(6),
                _SpeedLine(
                  label: s.upload,
                  speed: up,
                  testing: server.uploadTesting || server.uploadQueued,
                  waiting: _speeding,
                  testingLabel: s.testing,
                  failedLabel: s.failed,
                  waitingLabel: s.waiting,
                  notTestedLabel: s.notTested,
                ),
                const Gap(6),
                Text(
                  s.speedNote,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const Gap(14),
          FilledButton.tonalIcon(
            onPressed: _pinging ? null : _testPing,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              textStyle: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            icon: _pinging
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.6))
                : const Icon(Icons.network_ping_rounded, size: 26),
            label: Text(_pinging ? s.gettingPing : s.testPing),
          ),
          const Gap(10),
          FilledButton.tonalIcon(
            onPressed: _speeding ? null : _testSpeed,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              textStyle: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            icon: _speeding
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.6))
                : const Icon(Icons.speed_rounded, size: 26),
            label: Text(_speeding ? s.testingSpeed : s.testSpeed),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: content,
    );
  }
}

/// One of the sheet's two cards: a small heading with an icon, then the value.
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.child});

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: scheme.primary),
          const Gap(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Gap(4),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A line of a card while its test runs: a small spinner and a word.
class _BusyLine extends StatelessWidget {
  const _BusyLine({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.primary)),
        const Gap(8),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.primary),
          ),
        ),
      ],
    );
  }
}

/// One direction of the sheet's speed card: "دانلود" or "آپلود" and its result.
/// [speed] is bytes a second: 0 untested, below zero failed.
class _SpeedLine extends StatelessWidget {
  const _SpeedLine({
    required this.label,
    required this.speed,
    required this.testing,
    required this.waiting,
    required this.testingLabel,
    required this.failedLabel,
    required this.waitingLabel,
    required this.notTestedLabel,
  });

  final String label;
  final int speed;
  final bool testing;
  final bool waiting;
  final String testingLabel;
  final String failedLabel;
  final String waitingLabel;
  final String notTestedLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Widget value;
    if (testing) {
      value = _BusyLine(label: testingLabel);
    } else if (speed > 0) {
      value = Text(
        '${formatMbps(speed)} Mbps',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: uploadSpeedColor(context, speed)),
      );
    } else if (speed < 0) {
      value = Text(failedLabel, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.error));
    } else if (waiting) {
      value = Text(waitingLabel, style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant));
    } else {
      value = Text(notTestedLabel, style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant));
    }
    return Row(
      children: [
        SizedBox(width: 56, child: Text(label, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
        Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: value)),
      ],
    );
  }
}

/// A plain centered note in the list's place (inside the page's own scroll): no subscription
/// yet, not connected yet, the list on its way or refused, with one big optional button.
class _PanelMessage extends StatelessWidget {
  const _PanelMessage({
    required this.icon,
    required this.text,
    this.title,
    this.actionLabel,
    this.onAction,
    this.loading = false,
  });

  final IconData icon;
  final String text;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // the home page scrolls as a whole, so this sits in its column at its own height
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            SizedBox(width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 3, color: scheme.primary))
          else
            Icon(icon, size: 40, color: scheme.primary),
          const Gap(10),
          if (title != null) ...[
            Text(
              title!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const Gap(4),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15, height: 1.5, color: scheme.onSurfaceVariant),
          ),
          if (onAction != null) ...[
            const Gap(12),
            FilledButton.tonal(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                minimumSize: const Size(160, 48),
                textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              child: Text(actionLabel ?? ''),
            ),
          ],
        ],
      ),
    );
  }
}
