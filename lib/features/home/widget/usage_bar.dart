import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/utils/text_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: how much of the subscription's traffic is used, the way Happ shows it: a wide,
/// plain bar with the used and the total amount written over it and what is left under it.
///
/// The numbers come from the `subscription-userinfo` header the server sends with the
/// subscription ([SubscriptionInfo]); a subscription without that header (or a local config) has
/// no amounts and the bar stays hidden. It fills with the theme's orange and turns red near the
/// end; pressing "بروزرسانی اشتراک" fetches the header again, so the numbers catch up.
class SubscriptionUsageBar extends ConsumerWidget {
  const SubscriptionUsageBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = ref.watch(activeProfileProvider).value;
    final info = profile is RemoteProfileEntity ? profile.subInfo : null;
    if (info == null) return const SizedBox.shrink();

    final t = ref.watch(translationsProvider).requireValue;
    final s = t.pages.home.usageBar;
    final fa = t.$meta.locale.languageCode == 'fa';
    final used = info.consumption < 0 ? 0 : info.consumption;
    final total = info.total;
    final hasTotal = total > 0;
    final double fraction = hasTotal ? (used / total).clamp(0.0, 1.0).toDouble() : 0.0;
    // a small amount still shows a sliver of colour instead of an empty bar
    final double shown = !hasTotal || fraction <= 0 ? 0.0 : (fraction < 0.03 ? 0.03 : fraction);
    final int remaining = hasTotal ? (total - used < 0 ? 0 : total - used) : 0;
    final Color barColor = fraction >= 0.9 ? scheme.error : scheme.primary;

    var expired = false;
    String? expiryLabel;
    if (!info.hasNoExpiry) {
      final left = info.expire.difference(DateTime.now());
      if (left.isNegative || left == Duration.zero) {
        expiryLabel = s.expired;
        expired = true;
      } else if (left.inDays < 1) {
        expiryLabel = s.lessThanOneDay;
      } else if (left.inDays == 1) {
        expiryLabel = s.oneDay;
      } else {
        expiryLabel = s.daysLeft(days: localizeDigits('${left.inDays}', persian: fa));
      }
    }

    final captionStyle = theme.textTheme.titleSmall?.copyWith(
      fontSize: 14.5,
      fontWeight: FontWeight.w800,
      color: scheme.onSurface,
    );
    final valueStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w900,
      color: scheme.onSurface,
    );
    final hintStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.data_usage_rounded, size: 20, color: scheme.primary),
                const Gap(6),
                Expanded(
                  child: Text(s.used, maxLines: 1, overflow: TextOverflow.ellipsis, style: captionStyle),
                ),
                const Gap(8),
                Text(
                  hasTotal
                      ? s.usedOfTotal(
                          used: _formatBytes(used, persian: fa),
                          total: _formatBytes(total, persian: fa),
                        )
                      : _formatBytes(used, persian: fa),
                  maxLines: 1,
                  style: valueStyle,
                ),
              ],
            ),
            if (hasTotal) ...[
              const Gap(8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 16,
                  child: ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Align(
                      // Persian reads right to left, so the bar fills from the right
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        widthFactor: shown,
                        heightFactor: 1,
                        child: DecoratedBox(decoration: BoxDecoration(color: barColor)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const Gap(7),
            Row(
              children: [
                Expanded(
                  child: Text(
                    hasTotal ? s.remaining(amount: _formatBytes(remaining, persian: fa)) : s.noLimit,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: hintStyle,
                  ),
                ),
                if (expiryLabel != null) ...[
                  const Gap(8),
                  Text(expiryLabel, maxLines: 1, style: expired ? hintStyle?.copyWith(color: scheme.error) : hintStyle),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _units = ['B', 'KB', 'MB', 'GB', 'TB'];

/// A size in bytes written the way people read it: "2.3 GB", or "۲٫۳ GB" with Persian digits.
String _formatBytes(int bytes, {required bool persian}) {
  var value = (bytes < 0 ? 0 : bytes).toDouble();
  var unit = 0;
  while (value >= 1024 && unit < _units.length - 1) {
    value /= 1024;
    unit++;
  }
  final String text;
  if (unit == 0) {
    text = value.round().toString();
  } else if (value >= 100) {
    text = value.round().toString();
  } else if (value >= 10) {
    text = value.toStringAsFixed(1);
  } else {
    text = value.toStringAsFixed(2);
  }
  final formatted = persian ? text.replaceAll('.', '٫') : text;
  return '${localizeDigits(formatted, persian: persian)} ${_units[unit]}';
}
