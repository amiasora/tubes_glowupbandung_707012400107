import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

import 'pemuat_google_maps.dart';

final ValueNotifier<String?> _galatOtentikasi = ValueNotifier<String?>(null);
final ValueNotifier<String?> _peringatanMaps = ValueNotifier<String?>(null);

ValueListenable<String?> get galatOtentikasi => _galatOtentikasi;

ValueListenable<String?> get peringatanMaps => _peringatanMaps;

Future<HasilPemuatanPeta>? _sedangMemuat;
String? _kodeGalatMapsTerakhir;

bool _googleMapsSudahTersedia() {
  try {
    final google = globalContext.getProperty<JSAny?>('google'.toJS);
    if (google == null || !google.isA<JSObject>()) return false;
    final maps = (google as JSObject).getProperty<JSAny?>('maps'.toJS);
    return maps != null && maps.isA<JSObject>();
  } catch (_) {
    return false;
  }
}

String _bacaRefererAman() {
  try {
    final loc = globalContext.getProperty<JSObject?>('location'.toJS);
    final origin = loc?.getProperty<JSString?>('origin'.toJS)?.toDart;
    if (origin != null && origin.isNotEmpty) return origin;
  } catch (_) {}
  return Uri.base.origin;
}

String _bacaKunciRuntime(String kunciDefine) {
  final dariDefine = kunciDefine.trim();
  if (dariDefine.isNotEmpty) return dariDefine;
  try {
    final globalKey =
        globalContext.getProperty<JSString?>('GUB_MAPS_WEB_API_KEY'.toJS)?.toDart;
    if (globalKey != null && globalKey.trim().isNotEmpty) {
      return globalKey.trim();
    }
  } catch (_) {}
  return '';
}

String _susunPesanGalatMaps(String referer, String? kodeGalat) {
  return switch (kodeGalat) {
    'BillingNotEnabledMapError' =>
      'Google Maps JavaScript API gagal (BillingNotEnabledMapError). '
          'Buka Google Cloud Console -> Billing lalu tautkan akun billing aktif '
          'pada project pemilik key GUB_MAPS_WEB_API_KEY.',
    'RefererNotAllowedMapError' =>
      'Google Maps JavaScript API menolak origin ini (RefererNotAllowedMapError). '
          'Buka Google Cloud Console -> APIs & Services -> Credentials -> '
          'Application restrictions (Websites) lalu tambahkan $referer/*.',
    'ApiNotActivatedMapError' || 'ApiTargetBlockedMapError' =>
      'Google Maps JavaScript API belum aktif atau dibatasi ($kodeGalat). '
          'Aktifkan Maps JavaScript API di APIs & Services -> Library dan '
          'pastikan diizinkan pada API restrictions key web.',
    'InvalidKeyMapError' =>
      'Kunci Maps JavaScript API tidak valid (InvalidKeyMapError). '
          'Periksa nilai --dart-define=GUB_MAPS_WEB_API_KEY pada perintah Flutter.',
    final kode? =>
      'Google Maps JavaScript API melaporkan galat ($kode) untuk referer '
          '$referer. Periksa Billing, Maps JavaScript API, dan HTTP Referrer ($referer/*).',
    null =>
      'Google Maps JavaScript API menolak autentikasi atau pembatasan '
          'key untuk referer $referer. Periksa status Maps JavaScript API, '
          'billing proyek, dan daftar HTTP Referrer ($referer/*).',
  };
}

void _pasangListenerAuthFailure(String referer) {
  globalContext.setProperty(
    'gm_authFailure'.toJS,
    (() {
      _galatOtentikasi.value = _susunPesanGalatMaps(
        referer,
        _kodeGalatMapsTerakhir,
      );
    }).toJS,
  );
  _pasangPemeriksaConsoleMaps(referer);
}

bool _consoleObserverTerpasang = false;

void _pasangPemeriksaConsoleMaps(String referer) {
  if (_consoleObserverTerpasang) return;
  _consoleObserverTerpasang = true;
  try {
    final consoleObj = globalContext.getProperty<JSObject?>('console'.toJS);
    final origError = consoleObj?.getProperty<JSFunction?>('error'.toJS);
    if (consoleObj == null || origError == null) return;
    final pola = RegExp(r'Google Maps JavaScript API error:\s*([A-Za-z0-9_]+)');
    consoleObj.setProperty(
      'error'.toJS,
      ((JSAny? a, [JSAny? b, JSAny? c]) {
        try {
          final teks = a?.dartify()?.toString() ?? '';
          final match = pola.firstMatch(teks);
          if (match != null) {
            final kode = match.group(1);
            if (kode != null && kode.isNotEmpty) {
              _kodeGalatMapsTerakhir = kode;
              final pesan = _susunPesanGalatMaps(referer, kode);
              _peringatanMaps.value = pesan;
              if (_galatOtentikasi.value != null) {
                _galatOtentikasi.value = pesan;
              }
            }
          }
        } catch (_) {}
        if (c != null) {
          origError.callAsFunction(consoleObj, a, b, c);
        } else if (b != null) {
          origError.callAsFunction(consoleObj, a, b);
        } else {
          origError.callAsFunction(consoleObj, a);
        }
      }).toJS,
    );
  } catch (_) {}
}

Future<HasilPemuatanPeta> siapkanGoogleMapsImpl({
  required String kunciDefine,
  bool paksaUlang = false,
}) {
  final referer = _bacaRefererAman();
  _pasangListenerAuthFailure(referer);

  if (paksaUlang) {
    _galatOtentikasi.value = null;
    _peringatanMaps.value = null;
    _kodeGalatMapsTerakhir = null;
    _sedangMemuat = null;
  }

  if (_galatOtentikasi.value != null) {
    return Future.value(
      HasilPemuatanPeta(
        status: StatusPemuatanPeta.gagalMuat,
        pesan: _galatOtentikasi.value,
        refererSaatIni: referer,
      ),
    );
  }

  if (_googleMapsSudahTersedia()) {
    return Future.value(
      HasilPemuatanPeta(
        status: StatusPemuatanPeta.siap,
        refererSaatIni: referer,
      ),
    );
  }

  final kunci = _bacaKunciRuntime(kunciDefine);
  if (kunci.isEmpty) {
    return Future.value(
      HasilPemuatanPeta(
        status: StatusPemuatanPeta.belumDikonfigurasi,
        pesan:
            'Kunci Maps JavaScript API belum dikonfigurasi. Jalankan Flutter '
            'Web dengan --dart-define=GUB_MAPS_WEB_API_KEY=<KEY_WEB_ANDA> '
            '(dibatasi HTTP Referrer $referer/* dan hanya Maps JavaScript API).',
        refererSaatIni: referer,
      ),
    );
  }

  return _sedangMemuat ??= _muatSkripMaps(kunci, referer).then((hasil) {
    if (hasil.status != StatusPemuatanPeta.siap) {
      _sedangMemuat = null;
    }
    return hasil;
  });
}

Future<HasilPemuatanPeta> _muatSkripMaps(String kunci, String referer) async {
  final doc = globalContext.getProperty<JSObject?>('document'.toJS);
  final head = doc?.getProperty<JSObject?>('head'.toJS);
  if (doc == null || head == null) {
    return HasilPemuatanPeta(
      status: StatusPemuatanPeta.gagalMuat,
      pesan: 'Dokumen browser tidak tersedia untuk memuat Google Maps.',
      refererSaatIni: referer,
    );
  }

  // Hapus skrip lama yang mungkin gagal sebelumnya.
  final lama = doc.callMethod<JSObject?>(
    'getElementById'.toJS,
    'gub-google-maps-js'.toJS,
  );
  if (lama != null) {
    lama.callMethod<JSAny?>('remove'.toJS);
  }

  final selesai = Completer<HasilPemuatanPeta>();
  final skrip = doc.callMethod<JSObject>('createElement'.toJS, 'script'.toJS);
  skrip.setProperty('id'.toJS, 'gub-google-maps-js'.toJS);
  skrip.setProperty('async'.toJS, true.toJS);
  skrip.setProperty('defer'.toJS, true.toJS);

  final uri = Uri.https('maps.googleapis.com', '/maps/api/js', {
    'key': kunci,
    'v': 'weekly',
    'language': 'id',
    'region': 'ID',
  });

  skrip.setProperty(
    'onload'.toJS,
    (() {
      if (selesai.isCompleted) return;
      if (_galatOtentikasi.value != null) {
        selesai.complete(
          HasilPemuatanPeta(
            status: StatusPemuatanPeta.gagalMuat,
            pesan: _galatOtentikasi.value,
            refererSaatIni: referer,
          ),
        );
      } else if (_googleMapsSudahTersedia()) {
        selesai.complete(
          HasilPemuatanPeta(
            status: StatusPemuatanPeta.siap,
            refererSaatIni: referer,
          ),
        );
      } else {
        selesai.complete(
          HasilPemuatanPeta(
            status: StatusPemuatanPeta.gagalMuat,
            pesan:
                'Skrip Google Maps JavaScript API termuat, tetapi objek '
                'google.maps tidak tersedia.',
            refererSaatIni: referer,
          ),
        );
      }
    }).toJS,
  );

  skrip.setProperty(
    'onerror'.toJS,
    (() {
      if (selesai.isCompleted) return;
      selesai.complete(
        HasilPemuatanPeta(
          status: StatusPemuatanPeta.gagalMuat,
          pesan:
              'Gagal memuat skrip Google Maps JavaScript API dari '
              'maps.googleapis.com. Periksa koneksi internet atau pemblokir iklan.',
          refererSaatIni: referer,
        ),
      );
    }).toJS,
  );

  skrip.setProperty('src'.toJS, uri.toString().toJS);
  head.callMethod<JSAny?>('appendChild'.toJS, skrip);

  return selesai.future.timeout(
    const Duration(seconds: 15),
    onTimeout: () => HasilPemuatanPeta(
      status: StatusPemuatanPeta.gagalMuat,
      pesan:
          'Pemuatan Google Maps JavaScript API melebihi batas waktu. '
          'Klik Coba muat peta untuk mengulang.',
      refererSaatIni: referer,
    ),
  );
}
