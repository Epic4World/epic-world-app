import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The colour of a ping, as the proxies page colours it: green for a quick answer, orange for a
/// fair one, red for a slow one (dark and light themes each have their shades).
Color epicPingColor(BuildContext context, int delay) {
  if (Theme.of(context).brightness == Brightness.dark) {
    return switch (delay) {
      < 800 => Colors.lightGreen,
      < 1500 => Colors.orange,
      _ => Colors.redAccent,
    };
  }
  return switch (delay) {
    < 800 => Colors.green,
    < 1500 => Colors.deepOrangeAccent,
    _ => Colors.red,
  };
}

/// EPIC World: the ping of the server the traffic goes through right now, in a small pill right
/// under the big connect button. It appears once connected and follows the core's own delay of
/// the active server; a tap asks the core to test that same server again and shows the new number.
class LivePingBadge extends ConsumerStatefulWidget {
  const LivePingBadge({super.key});

  @override
  ConsumerState<LivePingBadge> createState() => _LivePingBadgeState();
}

class _LivePingBadgeState extends ConsumerState<LivePingBadge> {
  bool _asking = false;
  bool _failed = false;

  Future<void> _ask() async {
    if (_asking) return;
    final proxy = ref.read(activeProxyNotifierProvider).value;
    if (proxy == null) return;
    setState(() {
      _asking = true;
      _failed = false;
    });
    final ok = await ref
        .read(proxyRepositoryProvider)
        .urlTest(proxy.tag)
        .map((_) => true)
        .getOrElse((_) => false)
        .run();
    // the active list comes on its own stream; give it a moment to carry the new value
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    setState(() {
      _asking = false;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.livePing;
    // the same condition the connection button uses for "connected": the ping shows with it
    final connected = ref.watch(
      connectionNotifierProvider.select((s) => s.value is Connected || s.value is NoAvailableProxies),
    );
    if (!connected) return const SizedBox.shrink();
    final proxy = ref.watch(activeProxyNotifierProvider).value;
    if (proxy == null) return const SizedBox.shrink();

    final delay = proxy.urlTestDelay;
    final valid = ConnectionConst.isValidDelay(delay);
    final failed = !_asking && (_failed || delay >= ConnectionConst.maxDelay || delay < 0);
    final bold = theme.textTheme.titleSmall?.copyWith(fontSize: 15.5, fontWeight: FontWeight.w800);

    final Widget content;
    if (_asking) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.primary)),
          const Gap(8),
          Text(s.pinging, style: bold?.copyWith(color: scheme.primary)),
        ],
      );
    } else if (valid) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.wifi_rounded, size: 20, color: epicPingColor(context, delay)),
          const Gap(6),
          Text(s.label, style: bold),
          Text(
            '$delay ms',
            textDirection: TextDirection.ltr,
            style: bold?.copyWith(color: epicPingColor(context, delay)),
          ),
          const Gap(8),
          Icon(Icons.refresh_rounded, size: 18, color: scheme.onSurfaceVariant),
        ],
      );
    } else if (failed) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.wifi_off_rounded, size: 20, color: scheme.error),
          const Gap(6),
          Text(s.failed, style: bold?.copyWith(color: scheme.error)),
        ],
      );
    } else {
      // the core has not reported a delay of the active server yet
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.primary)),
          const Gap(8),
          Text(s.waiting, style: bold?.copyWith(color: scheme.primary)),
        ],
      );
    }

    final semantic = valid ? s.semanticWithDelay(delay: delay) : s.semanticNoPing;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Center(
        child: Semantics(
          button: true,
          label: semantic,
          onTap: _asking ? null : _ask,
          excludeSemantics: true,
          child: Material(
            color: scheme.surfaceContainerHigh,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _asking ? null : _ask,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Center(widthFactor: 1, child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
