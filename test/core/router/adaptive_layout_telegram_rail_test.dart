import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/router/adaptive_layout/my_adaptive_layout.dart';
import 'package:hiddify/features/about/widget/telegram_channel_button.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hiddify/features/stats/widget/side_bar_stats_overview.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// EPIC World: the Telegram channel button sits under the destinations of the desktop rail
// (below Settings) and above the stats at its foot; a rail too slim for labels shows it as an
// icon instead, and the stats stay off that slim rail.
void main() {
  const telegramKey = ValueKey('epic_telegram_channel_button');

  Future<(Translations, ProviderContainer)> pumpShell(WidgetTester tester, {required Size size}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    StatefulShellBranch branch(String path) => StatefulShellBranch(
      routes: [
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(
            body: Center(
              child: ElevatedButton(onPressed: () {}, child: Text('page $path')),
            ),
          ),
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) =>
              MyAdaptiveLayout(navigationShell: shell, isMobileBreakpoint: false, showProfilesAction: false),
          branches: [
            branch('/home'),
            branch('/routing'),
            branch('/settings'),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    final container = ProviderContainer(
      overrides: [
        translationsProvider.overrideWith((ref) => AppLocale.en.build()),
        statsNotifierProvider.overrideWith(_IdleStats.new),
      ],
    );
    addTearDown(container.dispose);
    final t = await container.read(translationsProvider.future);
    await container.read(sharedPreferencesProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return (t, container);
  }

  testWidgets('the wide rail shows the Telegram channel under Settings and above the stats', (tester) async {
    final (t, _) = await pumpShell(tester, size: const Size(1400, 900));
    expect(tester.takeException(), isNull);

    final button = find.byKey(telegramKey);
    expect(button, findsOne);
    expect(find.text(t.pages.about.telegramChannel), findsOne);
    expect(find.byType(TextButton), findsWidgets);
    expect(tester.widget<TextButton>(button).onPressed, isNotNull);

    // It is the labelled wide-rail button, tall enough to tap.
    final buttonRect = tester.getRect(button);
    expect(buttonRect.height, greaterThanOrEqualTo(48));
    expect(buttonRect.width, greaterThan(100));

    // Under the Settings destination, at the top of the rail's foot.
    final settingsRect = tester.getRect(find.text(t.pages.settings.title));
    expect(buttonRect.top, greaterThanOrEqualTo(settingsRect.bottom));

    // The stats keep the very bottom, below the channel button.
    final stats = find.byType(SideBarStatsOverview);
    expect(stats, findsOne);
    expect(tester.getRect(stats).top, greaterThanOrEqualTo(buttonRect.bottom));
    expect(find.descendant(of: stats, matching: find.text(t.common.showMore)), findsWidgets);
  });

  testWidgets('a slim rail shows the channel as an icon button instead of the stats', (tester) async {
    final (t, _) = await pumpShell(tester, size: const Size(700, 800));
    expect(tester.takeException(), isNull);

    final button = find.byKey(telegramKey);
    expect(button, findsOne);
    expect(tester.widget(button), isA<IconButton>());
    expect(tester.widget<IconButton>(button).onPressed, isNotNull);
    expect(tester.widget<IconButton>(button).tooltip, t.pages.about.telegramChannel);
    expect(tester.widget<TelegramChannelButton>(find.byType(TelegramChannelButton)).extended, isFalse);
    expect(find.byType(SideBarStatsOverview), findsNothing);
  });

  testWidgets('narrowing the window swaps the wide button for the icon without an error', (tester) async {
    await pumpShell(tester, size: const Size(1400, 900));
    expect(tester.widget<TelegramChannelButton>(find.byType(TelegramChannelButton)).extended, isTrue);

    tester.view.physicalSize = const Size(700, 800);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<TelegramChannelButton>(find.byType(TelegramChannelButton)).extended, isFalse);
    expect(find.byType(SideBarStatsOverview), findsNothing);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<TelegramChannelButton>(find.byType(TelegramChannelButton)).extended, isTrue);
    expect(find.byType(SideBarStatsOverview), findsOne);
  });
}

/// The stats stream without the core: a single idle reading, so the rail's stats card renders.
class _IdleStats extends StatsNotifier {
  @override
  Stream<SystemInfo> build() => Stream.value(SystemInfo.create());
}
