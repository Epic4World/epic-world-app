import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:version/version.dart';

part 'remote_version_entity.freezed.dart';

@Freezed()
abstract class RemoteVersionEntity with _$RemoteVersionEntity {
  const RemoteVersionEntity._();

  const factory RemoteVersionEntity({
    required String version,
    required String buildNumber,
    required String releaseTag,
    required bool preRelease,
    required String url,
    required DateTime publishedAt,
    required Environment flavor,
    @Default(<ReleaseAsset>[]) List<ReleaseAsset> assets,

    /// The "Change Logs" section of the release notes, in Markdown; null when they have none.
    String? changelog,
  }) = _RemoteVersionEntity;

  /// "6.2.1+60344": the version and, when the tag carries it, the build number.
  String get presentVersion {
    final v = buildNumber.isEmpty ? version : "$version+$buildNumber";
    return flavor == Environment.prod ? v : "$v ${flavor.name}";
  }

  /// The asset named [name], if the release has it.
  ReleaseAsset? asset(String name) => assets.where((e) => e.name == name).firstOrNull;

  /// Whether this release is newer than a copy at [currentVersion] + [currentBuild]: a higher
  /// version, or the same version with a higher build number.
  ///
  /// EPIC World builds all carry one version (`6.2.1`) and differ by the build number of their
  /// tag (`v6.2.1+60344` over `v6.2.1+60212`): the same version with a higher build is newer too.
  bool isNewerThan(String currentVersion, String currentBuild) {
    final order = Version.parse(version).compareTo(Version.parse(currentVersion));
    if (order != 0) return order > 0;
    return (int.tryParse(buildNumber) ?? 0) > (int.tryParse(currentBuild) ?? 0);
  }
}

/// A file of a release: an installer or a package.
class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, required this.size, this.digest});

  final String name;

  /// Where it downloads from.
  final String url;

  /// Bytes; 0 when the release does not say.
  final int size;

  /// GitHub's release-asset digest, such as `sha256:<hex>`.
  /// This trusts the HTTPS release metadata; it is not a publisher signature.
  final String? digest;

  @override
  bool operator ==(Object other) =>
      other is ReleaseAsset && other.name == name && other.url == url && other.size == size && other.digest == digest;

  @override
  int get hashCode => Object.hash(name, url, size, digest);
}
