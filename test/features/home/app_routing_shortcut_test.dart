import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/home/widget/app_routing_shortcut.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The shortcut at the bottom of the home page: the app list of App-based routing while it is on,
// and its switch in Settings → Routing while it is off, as the app list doesn't work turned off.
void main() {
  Future<void> pumpShortcut(WidgetTester tester, {required bool routingOn}) async {
    SharedPreferences.setMockInitialValues({'per_app_proxy_enabled': routingOn});
    final container = ProviderContainer(
      overrides: [
        translationsProvider.overrideWith((ref) => AppLocale.en.buildSync()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Center(child: AppRoutingShortcutButton())),
        ),
        GoRoute(
          name: 'appList',
          path: '/app-list',
          builder: (_, _) => const Text('the app list'),
        ),
        GoRoute(
          name: 'routingOptions',
          path: '/routing-options',
          builder: (_, _) => const Text('the routing page'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('goes straight to the app list while App-based routing is on', (tester) async {
    await pumpShortcut(tester, routingOn: true);
    expect(find.text('VPN apps'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('epic_app_routing_shortcut')));
    await tester.pumpAndSettle();

    expect(find.text('the app list'), findsOneWidget);
  });

  testWidgets('opens the routing page, where the switch is, while App-based routing is off', (tester) async {
    await pumpShortcut(tester, routingOn: false);

    await tester.tap(find.byKey(const ValueKey('epic_app_routing_shortcut')));
    await tester.pumpAndSettle();

    expect(find.text('the routing page'), findsOneWidget);
  });
}
