import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the Telegram channel, one tap away under the destinations of the desktop
/// navigation rail, so it is in reach on every page. A tap opens the channel in the Telegram app
/// when it is installed, and on the web otherwise, like the About page's row and the invite
/// dialog.
///
/// [extended] is the rail's own state: a labelled button in the wide rail, and an icon with a
/// tooltip in the narrow one (a tablet, or a desktop window too slim to show the labels).
class TelegramChannelButton extends ConsumerWidget {
  const TelegramChannelButton({super.key, required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final label = t.pages.about.telegramChannel;
    Future<void> open() => UriUtils.tryLaunchAppOrWeb(
      Uri.parse(Constants.telegramChannelAppUrl),
      Uri.parse(Constants.telegramChannelUrl),
    );

    if (!extended) {
      return IconButton(
        key: const ValueKey('epic_telegram_channel_button'),
        tooltip: label,
        icon: const Icon(Icons.telegram),
        onPressed: () async {
          await open();
        },
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: TextButton.icon(
        key: const ValueKey('epic_telegram_channel_button'),
        style: TextButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: Theme.of(context).textTheme.titleSmall,
        ),
        onPressed: () async {
          await open();
        },
        icon: const Icon(Icons.telegram, size: 22),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
