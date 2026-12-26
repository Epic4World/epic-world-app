import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hiddify/core/model/environment.dart';

part 'app_info_entity.freezed.dart';

@freezed
abstract class AppInfoEntity with _$AppInfoEntity {
  const AppInfoEntity._();

  const factory AppInfoEntity({
    required String name,
    required String version,
    required String buildNumber,
    required Release release,
    required String operatingSystem,
    required String operatingSystemVersion,
    required Environment environment,
  }) = _AppInfoEntity;

  String get userAgent => "HiddifyNext/$version ($operatingSystem) like ClashMeta v2ray sing-box";

  /// "6.2.1+60344": the version and build number of this copy, as the update dialog and About show it.
  String get presentVersion {
    final v = buildNumber.isEmpty ? version : "$version+$buildNumber";
    return environment == Environment.prod ? v : "$v ${environment.name}";
  }

  /// formats app info for sharing
  String format() =>
      '''
$name v$version ($buildNumber) [${environment.name}]
${release.name} release
$operatingSystem [$operatingSystemVersion]''';
}
