import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/core/utils/exception_handler.dart';
import 'package:hiddify/features/app_update/data/github_release_parser.dart';
import 'package:hiddify/features/app_update/model/app_update_failure.dart';
import 'package:hiddify/features/app_update/model/remote_version_entity.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:version/version.dart';

abstract interface class AppUpdateRepository {
  TaskEither<AppUpdateFailure, RemoteVersionEntity> getLatestVersion({
    bool includePreReleases = false,
    Release release = Release.general,
  });
}

class AppUpdateRepositoryImpl with ExceptionHandler, InfraLogger implements AppUpdateRepository {
  AppUpdateRepositoryImpl({required this.fetch});

  /// Downloads a URL of GitHub in the core (fetchFromGithub); throws GithubUnreachable when no way
  /// reached it.
  final Future<FetchUrlResponse> Function(String url) fetch;

  @override
  TaskEither<AppUpdateFailure, RemoteVersionEntity> getLatestVersion({
    bool includePreReleases = false,
    Release release = Release.general,
  }) {
    return exceptionHandler(() async {
      if (!release.allowCustomUpdateChecker) {
        throw Exception("custom update checkers are not supported");
      }
      final response = await fetch(Constants.githubReleasesApiUrl);
      if (response.statusCode != 200) {
        loggy.warning("failed to fetch latest version info: HTTP ${response.statusCode}");
        return left(const AppUpdateFailure.unexpected());
      }
      final data = jsonDecode(utf8.decode(response.body));
      if (data is! List) {
        loggy.warning("latest version info is not a list of releases");
        return left(const AppUpdateFailure.unexpected());
      }

      final releases = [
        for (final json in data)
          if (GithubReleaseParser.parse((json as Map).cast<String, dynamic>()) case final parsed?)
            if (includePreReleases || !parsed.preRelease) parsed,
      ];
      if (releases.isEmpty) return left(const AppUpdateFailure.unexpected());
      // the newest by version, not by the order GitHub lists them in; builds of the same version
      // (6.2.1+60344 over 6.2.1+60212) are ordered by their build number
      final latest = releases.reduce((a, b) => _isNewer(b, a) ? b : a);
      return right(latest);
    }, AppUpdateFailure.unexpected);
  }

  static Version _version(RemoteVersionEntity release) => Version.parse(release.version);

  /// Whether [b] is a newer release than [a]: a higher version, or the same version with a higher
  /// build number (the `+60344` of the tag).
  static bool _isNewer(RemoteVersionEntity b, RemoteVersionEntity a) {
    final order = _version(b).compareTo(_version(a));
    if (order != 0) return order > 0;
    return buildNumberOf(b) > buildNumberOf(a);
  }

  /// The `+N` of a release tag as a number; 0 when it has none.
  static int buildNumberOf(RemoteVersionEntity release) => int.tryParse(release.buildNumber) ?? 0;
}
