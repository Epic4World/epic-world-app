import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/model/app_info_entity.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/app_update/data/app_update_data_providers.dart';
import 'package:hiddify/features/app_update/data/app_update_repository.dart';
import 'package:hiddify/features/app_update/data/github_release_parser.dart';
import 'package:hiddify/features/app_update/model/app_update_failure.dart';
import 'package:hiddify/features/app_update/model/remote_version_entity.dart';
import 'package:hiddify/features/app_update/notifier/app_update_notifier.dart';
import 'package:hiddify/features/app_update/notifier/app_update_state.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The copy these tests run as is EPIC World 6.2.1+60231; its releases are v6.2.1+602NN.
void main() {
  Future<ProviderContainer> containerWith(String tag) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        appInfoProvider.overrideWith(_AppInfo.new),
        appUpdateRepositoryProvider.overrideWithValue(_Releases(_release(tag))),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    await container.read(appInfoProvider.future);
    return container;
  }

  test('a newer build of the same version is offered as an update', () async {
    final container = await containerWith('v6.2.1+60232');
    final state = await container.read(appUpdateNotifierProvider.notifier).check();
    expect(state, isA<AppUpdateStateAvailable>());
    expect((state as AppUpdateStateAvailable).versionInfo.releaseTag, 'v6.2.1+60232');
  });

  test('the build already installed is the latest version, and the answer names the release', () async {
    final container = await containerWith('v6.2.1+60231');
    final state = await container.read(appUpdateNotifierProvider.notifier).check();
    expect(state, isA<AppUpdateStateNotAvailable>());
    expect((state as AppUpdateStateNotAvailable).versionInfo.presentVersion, '6.2.1+60231');
    expect(container.read(appUpdateNotifierProvider), state);
  });

  test('an older build than the installed one is not offered', () async {
    final container = await containerWith('v6.2.1+60230');
    final state = await container.read(appUpdateNotifierProvider.notifier).check();
    expect(state, isA<AppUpdateStateNotAvailable>());
    expect((state as AppUpdateStateNotAvailable).versionInfo.releaseTag, 'v6.2.1+60230');
  });

  test('a newer version is offered whatever its build number', () async {
    final container = await containerWith('v6.2.2');
    final state = await container.read(appUpdateNotifierProvider.notifier).check();
    expect(state, isA<AppUpdateStateAvailable>());
  });

  test('an older version is not offered, though its build number is higher', () async {
    final container = await containerWith('v6.2.0+99999');
    final state = await container.read(appUpdateNotifierProvider.notifier).check();
    expect(state, isA<AppUpdateStateNotAvailable>());
  });
}

Map<String, dynamic> _json(String tag) => {
  'tag_name': tag,
  'html_url': 'https://github.com/Epic4World/epic-world-app/releases/tag/$tag',
  'published_at': '2026-12-26T10:56:10Z',
  'assets': const [],
};

RemoteVersionEntity _release(String tag) => GithubReleaseParser.parse(_json(tag))!;

class _Releases implements AppUpdateRepository {
  _Releases(this.latest);

  final RemoteVersionEntity latest;

  @override
  TaskEither<AppUpdateFailure, RemoteVersionEntity> getLatestVersion({
    bool includePreReleases = false,
    Release release = Release.general,
  }) => TaskEither.right(latest);
}

class _AppInfo extends AppInfo {
  @override
  Future<AppInfoEntity> build() async => const AppInfoEntity(
    name: 'Hiddify',
    version: '6.2.1',
    buildNumber: '60231',
    release: Release.general,
    operatingSystem: 'android',
    operatingSystemVersion: '15',
    environment: Environment.prod,
  );
}
