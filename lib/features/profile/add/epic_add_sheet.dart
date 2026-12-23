import 'dart:convert';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/failures.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/profile/add/profile_files.dart';
import 'package:hiddify/features/profile/add/widgets/fix_btns.dart';
import 'package:hiddify/features/profile/add/widgets/loading.dart';
import 'package:hiddify/features/profile/notifier/profile_notifier.dart';
import 'package:hiddify/features/qr_image/notifier/qr_image_notifier.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: adding a subscription, in the plainest way. A box for the link and one big "add"
/// button, then the three ways a beginner can still follow: the clipboard, a file, a QR code.
/// The upstream add sheet (options, manual entry, free configs, other device) stays in the code
/// but is no longer opened from here.
class EpicAddSheet extends HookConsumerWidget {
  const EpicAddSheet({super.key, this.url, this.files, this.paste = false});

  final String? url;
  final List<ProfileFile>? files;
  final bool paste;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = ref.watch(translationsProvider).requireValue;
    final addResult = ref.watch(addProfileNotifierProvider);
    final isLoading = addResult.isLoading;
    final controller = useTextEditingController();
    final isDesktop = PlatformUtils.isDesktop;

    ref.listen(addProfileNotifierProvider, (previous, next) {
      if (next case AsyncData(value: final _?)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted && context.canPop()) context.pop();
        });
      }
    });

    useMemoized(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!context.mounted) return;
      if (paste) {
        if (isLoading) return;
        await addFromClipboard(ref);
      } else if (url != null) {
        if (isLoading) return;
        await ref.read(addProfileNotifierProvider.notifier).addClipboard(url!);
      } else if (files != null) {
        if (isLoading) return;
        await ref.read(addProfileNotifierProvider.notifier).addFiles(files!);
      }
    });

    Future<void> addTyped() async {
      final raw = controller.text.trim();
      if (raw.isEmpty) return;
      await ref.read(addProfileNotifierProvider.notifier).addClipboard(raw);
    }

    Future<void> pickFiles() async {
      final picked = await pickProfileFiles();
      if (picked.isEmpty) return;
      final notifier = ref.read(addProfileNotifierProvider.notifier);
      final qrImage = ref.read(qrImageNotifierProvider.notifier);
      // every code of a QR image is added as a text file, in one addFiles with the other files
      final files = <ProfileFile>[];
      for (final file in picked) {
        final bytes = await file.readAsBytes();
        if (qrImageExtensions.contains(file.extension?.toLowerCase())) {
          for (final code in await qrImage.image(bytes)) {
            files.add((name: file.name, bytes: utf8.encode(code)));
          }
        } else {
          files.add((name: file.name, bytes: bytes));
        }
      }
      await notifier.addFiles(files);
    }

    Future<void> scanQr() async {
      final notifier = ref.read(addProfileNotifierProvider.notifier);
      if (isDesktop) {
        // a desktop has no camera: it reads a code on its screen
        for (final code in await ref.read(qrImageNotifierProvider.notifier).screen()) {
          await notifier.addClipboard(code);
        }
        return;
      }
      final cr = await ref.read(dialogNotifierProvider.notifier).showQrScanner();
      if (cr == null) return;
      await notifier.addClipboard(cr);
    }

    final Object? error = switch (addResult) {
      AsyncError(:final error) => error,
      _ => null,
    };

    final bigStyle = FilledButton.styleFrom(minimumSize: const Size.fromHeight(60));
    final labelStyle = theme.textTheme.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w700);

    return SafeArea(
      child: isLoading
          ? const ProfileLoading()
          : SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Image.asset('assets/images/logo.png', width: 36, height: 36),
                      const Gap(10),
                      Expanded(
                        child: Text(
                          t.pages.profiles.add,
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: t.common.close,
                        iconSize: 28,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const Gap(4),
                  Text(
                    t.pages.profiles.addSheet.addSheetHint,
                    style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const Gap(14),
                  TextField(
                    controller: controller,
                    enabled: !isLoading,
                    minLines: 1,
                    maxLines: 3,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => addTyped(),
                    style: theme.textTheme.bodyLarge,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                      labelText: t.pages.profiles.addSheet.addSheetLinkLabel,
                    ),
                  ),
                  const Gap(12),
                  FilledButton.icon(
                    key: const ValueKey('epic_add_sheet_submit'),
                    style: bigStyle,
                    onPressed: addTyped,
                    icon: const Icon(Icons.check_rounded, size: 26),
                    label: Text(t.common.add, style: labelStyle),
                  ),
                  const Gap(20),
                  Text(
                    t.pages.profiles.addSheet.addSheetOtherWays,
                    style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const Gap(10),
                  FilledButton.tonalIcon(
                    key: const ValueKey('epic_add_sheet_clipboard'),
                    style: bigStyle,
                    onPressed: () => addFromClipboard(ref),
                    icon: const Icon(Icons.content_paste_rounded, size: 26),
                    label: Text(t.common.clipboard, style: labelStyle),
                  ),
                  const Gap(10),
                  FilledButton.tonalIcon(
                    key: const ValueKey('epic_add_sheet_file'),
                    style: bigStyle,
                    onPressed: pickFiles,
                    icon: const Icon(Icons.insert_drive_file_rounded, size: 26),
                    label: Text(t.common.file, style: labelStyle),
                  ),
                  const Gap(10),
                  FilledButton.tonalIcon(
                    key: const ValueKey('epic_add_sheet_qr'),
                    style: bigStyle,
                    onPressed: scanQr,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 26),
                    label: Text(isDesktop ? t.pages.profiles.qrImage.button : t.common.qrCode, style: labelStyle),
                  ),
                  if (error != null) ...[
                    const Gap(12),
                    Text(
                      t.presentShortError(error),
                      key: const ValueKey('epic_add_sheet_error'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
