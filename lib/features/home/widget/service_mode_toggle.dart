import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World, Windows only: the connection mode on the home page, as two pills right under the
/// connect button, TUN (the VPN adapter) and the system proxy. A tap is saved at once in the
/// `service-mode` preference, so it is the one the next connection starts with; while connected,
/// the connection follows it (ConfigOptionNotifier stops and starts again when the TUN turns on
/// or off, which is what tells TUN and the system proxy apart).
///
/// The kill switch keeps the tunnel, so while it is on the system proxy pill is disabled with the
/// same tooltip the quick settings give it, and TUN shows as the mode in use whatever was saved.
class ServiceModeToggle extends ConsumerWidget {
  const ServiceModeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final mode = ref.watch(ConfigOptions.serviceMode);
    // the kill switch keeps VPN mode (ConfigOptions.killSwitch); plan for that in what is shown
    final killSwitch = ref.watch(ConfigOptions.killSwitch);
    final current = killSwitch ? ServiceMode.tun : mode;
    final labels = t.pages.home.serviceModeToggle;
    return SegmentedButton<ServiceMode>(
      showSelectedIcon: false,
      // a mode saved from the settings page may be one of these two or neither (proxy only):
      // then no pill is highlighted until the user picks one here
      emptySelectionAllowed: true,
      segments: [
        ButtonSegment<ServiceMode>(
          value: ServiceMode.tun,
          icon: const Icon(Icons.vpn_lock_rounded, size: 18),
          label: Text(labels.tun),
        ),
        ButtonSegment<ServiceMode>(
          value: ServiceMode.systemProxy,
          enabled: !killSwitch,
          icon: const Icon(Icons.language_rounded, size: 18),
          label: Text(labels.systemProxy),
          tooltip: killSwitch ? t.pages.killSwitch.modeLocked : null,
        ),
      ],
      selected: {
        if (current == ServiceMode.tun) ServiceMode.tun,
        if (current == ServiceMode.systemProxy) ServiceMode.systemProxy,
      },
      onSelectionChanged: (selection) {
        // tapping the highlighted pill drops it from the selection; there is nothing to switch to
        if (selection.isEmpty) return;
        ref.read(ConfigOptions.serviceMode.notifier).update(selection.first);
      },
    );
  }
}
