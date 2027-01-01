import 'package:flutter/foundation.dart' show kReleaseMode;

class GubApiConfig {
  GubApiConfig._();

  static const String envBaseUrlKey = 'GUB_API_BASE_URL';
  static const String defaultBaseUrl = 'http://127.0.0.1:8014';

  static const String _envBaseUrl = String.fromEnvironment(
    envBaseUrlKey,
    defaultValue: defaultBaseUrl,
  );

  static String? _overrideBaseUrl;

  static String get baseUrl => _normalisasi(
    kReleaseMode ? _envBaseUrl : (_overrideBaseUrl ?? _envBaseUrl),
  );

  static void setBaseUrl(String? url) {
    if (kReleaseMode) return;
    final bersih = url?.trim();
    if (bersih == null || bersih.isEmpty) {
      _overrideBaseUrl = null;
      return;
    }
    _overrideBaseUrl = _normalisasi(bersih);
  }

  static void resetBaseUrl() {
    _overrideBaseUrl = null;
  }

  static String _normalisasi(String mentah) {
    var hasil = mentah.trim();
    if (hasil.isEmpty) hasil = defaultBaseUrl;
    while (hasil.endsWith('/')) {
      hasil = hasil.substring(0, hasil.length - 1);
    }
    return hasil;
  }

  static Uri buildUri(
    String path, {
    String? baseUrlOverride,
    Map<String, String>? queryParameters,
  }) {
    final dasar = _normalisasi(baseUrlOverride ?? baseUrl);
    final jalur = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$dasar$jalur');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        ...queryParameters,
      },
    );
  }

  /// Menyelesaikan URL media dari respons API (absolut atau relatif) tanpa
  /// menaruh token ke query string.
  static Uri resolveMediaUri(
    String urlOrPath, {
    String? baseUrlOverride,
  }) {
    final bersih = urlOrPath.trim();
    final parsed = Uri.tryParse(bersih);
    if (parsed != null &&
        parsed.hasScheme &&
        (parsed.scheme == 'http' || parsed.scheme == 'https') &&
        parsed.host.isNotEmpty) {
      return parsed;
    }
    return buildUri(bersih, baseUrlOverride: baseUrlOverride);
  }
}
