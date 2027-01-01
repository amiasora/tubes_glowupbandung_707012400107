/// Konfigurasi tautan unduhan APK Android resmi Glow Up Bandung.
class ApkDownloadConfig {
  ApkDownloadConfig._();

  static const String defaultDownloadUrl =
      'https://gub.sikc.my.id/downloads/glowup-bandung.apk';

  /// Diambil dari versi build pada `pubspec.yaml` (`version: 1.0.0+1`).
  static const String defaultVersionLabel = 'v1.0.0 (Build 1)';

  /// Ukuran berkas `glowup-bandung.apk` rilis aktual (72.938.733 byte = 69,6 MB).
  static const String defaultSizeLabel = '69,6 MB';

  static const String downloadUrl = String.fromEnvironment(
    'GUB_APK_DOWNLOAD_URL',
    defaultValue: defaultDownloadUrl,
  );

  static const String versionLabel = String.fromEnvironment(
    'GUB_APK_VERSION_LABEL',
    defaultValue: defaultVersionLabel,
  );

  static const String sizeLabel = String.fromEnvironment(
    'GUB_APK_SIZE_LABEL',
    defaultValue: defaultSizeLabel,
  );

  static Uri get downloadUri => Uri.parse(downloadUrl);
}
