import 'package:flutter/foundation.dart';

import 'pemuat_google_maps_stub.dart'
    if (dart.library.js_interop) 'pemuat_google_maps_web.dart'
    as impl;

enum StatusPemuatanPeta {
  siap,
  belumDikonfigurasi,
  gagalMuat,
  modeUjiDesktop,
}

class HasilPemuatanPeta {
  const HasilPemuatanPeta({
    required this.status,
    this.pesan,
    this.refererSaatIni,
  });

  final StatusPemuatanPeta status;
  final String? pesan;
  final String? refererSaatIni;

  bool get bisaRenderGoogleMap => status == StatusPemuatanPeta.siap;
}

/// Memuat Google Maps JavaScript API pada Flutter Web (atau menentukan kesiapan
/// peta pada platform non-web) tanpa menaruh API key di kode sumber.
class PemuatGoogleMaps {
  PemuatGoogleMaps._();

  static const String namaVariabelWeb = 'GUB_MAPS_WEB_API_KEY';

  static const String _kunciWebDariDefine = String.fromEnvironment(
    namaVariabelWeb,
  );

  static ValueListenable<String?> get galatOtentikasi => impl.galatOtentikasi;

  static ValueListenable<String?> get peringatanMaps => impl.peringatanMaps;

  static Future<HasilPemuatanPeta> siapkan({bool paksaUlang = false}) =>
      impl.siapkanGoogleMapsImpl(
        kunciDefine: _kunciWebDariDefine,
        paksaUlang: paksaUlang,
      );
}
