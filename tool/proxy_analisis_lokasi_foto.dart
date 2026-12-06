import 'dart:convert';
import 'dart:io';

/// Proxy backend lokal untuk layanan lokasi & visual Google pada Glow Up Bandung:
/// 1. `GET /health` — status kesiapan proxy dan kredensial server.
/// 2. `GET /api/reverse-geocode?lat=...&lng=...` — Google Geocoding API.
/// 3. `POST /api/periksa-lokasi-foto` — Google Cloud Vision API
///    (`LANDMARK_DETECTION` + `TEXT_DETECTION`) + Google Places API (New)
///    Text Search untuk kandidat teks lokasi di wilayah Bandung.
///
/// Kredensial backend hanya dibaca dari environment server dan tidak pernah
/// dikirim ke klien Flutter, URL, atau log:
/// - `GOOGLE_MAPS_BACKEND_API_KEY`: untuk Google Geocoding API dan Google Places API (New)
/// - `GOOGLE_CLOUD_VISION_API_KEY`: untuk Google Cloud Vision API
///   (jika salah satu tidak disetel dan proyek GCP yang sama digunakan, proxy
///   menggunakan key backend lain yang tersedia sambil tetap melaporkannya di `/health`).
///
/// Jalankan di PowerShell:
///   `$env:GOOGLE_CLOUD_VISION_API_KEY = "CONTOH_KEY_VISION"`
///   `$env:GOOGLE_MAPS_BACKEND_API_KEY = "CONTOH_KEY_MAPS_BACKEND"`
///   `dart run tool/proxy_analisis_lokasi_foto.dart`
Future<void> main(List<String> args) async {
  var host = Platform.environment['GUB_PROXY_HOST']?.trim() ?? '127.0.0.1';
  if (host.isEmpty) host = '127.0.0.1';

  var port = int.tryParse(Platform.environment['GUB_PROXY_PORT'] ?? '') ?? 8787;
  for (final arg in args) {
    if (arg.startsWith('--port=')) {
      port = int.tryParse(arg.substring('--port='.length)) ?? port;
    } else if (arg.startsWith('--host=')) {
      final h = arg.substring('--host='.length).trim();
      if (h.isNotEmpty) host = h;
    }
  }

  final server = await HttpServer.bind(host, port);
  stdout.writeln(
    'Proxy Lokasi & Vision Glow Up Bandung aktif di '
    'http://${server.address.address}:${server.port}',
  );
  stdout.writeln(
    'Status GOOGLE_CLOUD_VISION_API_KEY: '
    '${_bacaVisionKey().isNotEmpty ? 'TERSEDIA' : 'BELUM DISETEL'}',
  );
  stdout.writeln(
    'Status GOOGLE_MAPS_BACKEND_API_KEY: '
    '${_bacaMapsBackendKey().isNotEmpty ? 'TERSEDIA' : 'BELUM DISETEL'}',
  );
  stdout.writeln(
    'Endpoint: GET /health, GET /api/reverse-geocode, POST /api/periksa-lokasi-foto',
  );

  final httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);

  await for (final request in server) {
    await _tanganiRequest(request, httpClient);
  }
}

String _bacaVisionKey() =>
    Platform.environment['GOOGLE_CLOUD_VISION_API_KEY']?.trim() ?? '';

String _bacaMapsBackendKey() {
  final khusus =
      Platform.environment['GOOGLE_MAPS_BACKEND_API_KEY']?.trim() ?? '';
  if (khusus.isNotEmpty) return khusus;
  return Platform.environment['GOOGLE_CLOUD_VISION_API_KEY']?.trim() ?? '';
}

bool _punyaMapsBackendKeyKhusus() =>
    (Platform.environment['GOOGLE_MAPS_BACKEND_API_KEY']?.trim() ?? '')
        .isNotEmpty;

String _sanitasiPesan(String pesan, List<String> rahasia) {
  var bersih = pesan.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final nilai in rahasia) {
    if (nilai.isNotEmpty) {
      bersih = bersih.replaceAll(nilai, '[REDACTED]');
    }
  }
  bersih = bersih.replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{10,}'), '[REDACTED]');
  bersih = bersih.replaceAll(RegExp(r'key=[^&\s]+'), 'key=[REDACTED]');
  if (bersih.length > 320) {
    bersih = '${bersih.substring(0, 320)}…';
  }
  return bersih;
}

List<Map<String, String>> _ekstrakDiagnosisError(
  Object? errObj,
  List<String> rahasia,
) {
  final hasil = <Map<String, String>>[];
  if (errObj is Map && errObj['details'] is List) {
    for (final item in errObj['details'] as List) {
      if (item is! Map) continue;
      final reasonMentah = item['reason']?.toString().trim() ?? '';
      if (reasonMentah.isEmpty) continue;
      final entri = <String, String>{
        'reason': _sanitasiPesan(reasonMentah, rahasia),
      };
      final meta = item['metadata'];
      if (meta is Map) {
        final service = meta['service']?.toString().trim() ?? '';
        final consumer = meta['consumer']?.toString().trim() ?? '';
        if (service.isNotEmpty) {
          entri['service'] = _sanitasiPesan(service, rahasia);
        }
        if (consumer.isNotEmpty) {
          entri['consumer'] = _sanitasiPesan(consumer, rahasia);
        }
      }
      hasil.add(entri);
    }
  }
  return hasil;
}

void _logDiagnosisError(
  String labelLayanan,
  int statusHttp,
  Object? errObj,
  List<String> rahasia, {
  String? statusTeksFallback,
}) {
  final detailList = _ekstrakDiagnosisError(errObj, rahasia);
  if (detailList.isEmpty) {
    final fallback = (statusTeksFallback ?? '').trim();
    stderr.writeln(
      '[$labelLayanan $statusHttp] reason=${fallback.isEmpty ? '(tidak tersedia)' : _sanitasiPesan(fallback, rahasia)}',
    );
    return;
  }
  for (final entri in detailList) {
    final bagian = <String>[
      'reason=${entri['reason']}',
      if (entri['service'] != null) 'service=${entri['service']}',
      if (entri['consumer'] != null) 'consumer=${entri['consumer']}',
    ];
    stderr.writeln('[$labelLayanan $statusHttp] ${bagian.join(' | ')}');
  }
}

void _pasangHeaderCors(HttpResponse response) {
  response.headers
    ..set('Access-Control-Allow-Origin', '*')
    ..set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
    ..set('Access-Control-Allow-Headers', 'Content-Type, Accept')
    ..set('Cache-Control', 'no-store');
}

Future<void> _kirimJson(
  HttpResponse response,
  int statusCode,
  Map<String, Object?> payload,
) async {
  _pasangHeaderCors(response);
  response.statusCode = statusCode;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(payload));
  await response.close();
}

Future<void> _tanganiRequest(
  HttpRequest request,
  HttpClient httpClient,
) async {
  _pasangHeaderCors(request.response);

  if (request.method == 'OPTIONS') {
    request.response.statusCode = HttpStatus.noContent;
    await request.response.close();
    return;
  }

  final path = request.uri.path;
  if (request.method == 'GET' && path == '/health') {
    await _kirimJson(request.response, HttpStatus.ok, {
      'ok': true,
      'layanan': 'proxy-lokasi-dan-vision-google',
      'visionTerkonfigurasi': _bacaVisionKey().isNotEmpty,
      'mapsBackendTerkonfigurasi': _bacaMapsBackendKey().isNotEmpty,
      'mapsBackendKeyTerpisah': _punyaMapsBackendKeyKhusus(),
      'penyediaPencarianLokasi': 'Google Places API (New)',
      'penyediaReverseGeocode': 'Google Geocoding API',
    });
    return;
  }

  if (request.method == 'GET' && path == '/api/reverse-geocode') {
    await _tanganiReverseGeocode(request, httpClient);
    return;
  }

  if (request.method == 'POST' && path == '/api/periksa-lokasi-foto') {
    await _tanganiPeriksaLokasiFoto(request, httpClient);
    return;
  }

  await _kirimJson(request.response, HttpStatus.notFound, {
    'kode': 'ENDPOINT_TIDAK_DITEMUKAN',
    'pesan':
        'Endpoint tidak ditemukan. Gunakan GET /health, GET /api/reverse-geocode, atau POST /api/periksa-lokasi-foto.',
  });
}

Future<void> _tanganiReverseGeocode(
  HttpRequest request,
  HttpClient httpClient,
) async {
  final apiKey = _bacaMapsBackendKey();
  if (apiKey.isEmpty) {
    await _kirimJson(request.response, HttpStatus.serviceUnavailable, {
      'kode': 'LAYANAN_BELUM_DIKONFIGURASI',
      'statusHttp': HttpStatus.serviceUnavailable,
      'pesan':
          'GOOGLE_MAPS_BACKEND_API_KEY belum disetel pada environment server proxy.',
    });
    return;
  }

  final lat = double.tryParse(request.uri.queryParameters['lat'] ?? '');
  final lng = double.tryParse(
    request.uri.queryParameters['lng'] ??
        request.uri.queryParameters['lon'] ??
        '',
  );
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat < -90 ||
      lat > 90 ||
      lng < -180 ||
      lng > 180) {
    await _kirimJson(request.response, HttpStatus.badRequest, {
      'kode': 'KOORDINAT_TIDAK_VALID',
      'statusHttp': HttpStatus.badRequest,
      'pesan': 'Parameter lat dan lng harus berupa koordinat WGS84 yang valid.',
    });
    return;
  }

  // Endpoint klasik Google Geocoding API (/maps/api/geocode/json) mewajibkan
  // parameter query `key`; seluruh pesan galat & log tetap menyensor nilai key.
  final geocodeUri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
    'latlng': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
    'language': 'id',
    'region': 'id',
    'key': apiKey,
  });

  int statusHttp;
  String bodyTeks;
  try {
    final req = await httpClient.getUrl(geocodeUri);
    req.headers.set('Accept', 'application/json');
    final res = await req.close().timeout(const Duration(seconds: 12));
    statusHttp = res.statusCode;
    bodyTeks = await utf8.decoder.bind(res).join();
  } catch (e) {
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_JARINGAN_GEOCODING',
      'statusHttp': HttpStatus.badGateway,
      'pesan':
          'Tidak dapat terhubung ke Google Geocoding API '
          '(${_sanitasiPesan(e.toString(), [apiKey])}).',
    });
    return;
  }

  Map<String, Object?> parsed;
  try {
    final decoded = jsonDecode(bodyTeks);
    parsed = decoded is Map<String, Object?> ? decoded : <String, Object?>{};
  } catch (_) {
    parsed = <String, Object?>{};
  }

  final apiStatus = parsed['status']?.toString() ?? '';
  final errMsg = parsed['error_message']?.toString();

  if (statusHttp < 200 ||
      statusHttp >= 300 ||
      (apiStatus != 'OK' && apiStatus != 'ZERO_RESULTS')) {
    final kodeEfektif = statusHttp == 200 && apiStatus == 'REQUEST_DENIED'
        ? HttpStatus.forbidden
        : statusHttp;
    if (kodeEfektif == HttpStatus.forbidden) {
      _logDiagnosisError(
        'Geocoding',
        kodeEfektif,
        parsed['error'],
        [apiKey],
        statusTeksFallback: apiStatus.isNotEmpty ? apiStatus : errMsg,
      );
    }
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_GEOCODING_API',
      'statusHttp': kodeEfektif,
      'statusPenyedia': apiStatus,
      'pesan':
          'Google Geocoding API gagal ($apiStatus): '
          '${_sanitasiPesan(errMsg ?? 'Permintaan ditolak atau gagal.', [apiKey])}',
    });
    return;
  }

  final results = parsed['results'];
  if (apiStatus == 'ZERO_RESULTS' || results is! List || results.isEmpty) {
    await _kirimJson(request.response, HttpStatus.ok, {
      'provider': 'Google Geocoding API',
      'status': 'ZERO_RESULTS',
      'hasil': null,
    });
    return;
  }

  final terbaik = _pilihHasilGeocodeTerbaik(results);
  await _kirimJson(request.response, HttpStatus.ok, {
    'provider': 'Google Geocoding API',
    'status': 'OK',
    'hasil': terbaik,
  });
}

Map<String, Object?>? _pilihHasilGeocodeTerbaik(List<dynamic> results) {
  Map<String, Object?>? fallback;
  for (final item in results) {
    if (item is! Map) continue;
    final komponen = _ekstrakKomponenGeocode(item);
    fallback ??= komponen;
    if ((komponen['jalan'] as String?) != null) {
      return komponen;
    }
  }
  return fallback;
}

Map<String, Object?> _ekstrakKomponenGeocode(Map<dynamic, dynamic> item) {
  String? jalan;
  String? nomor;
  String? kelurahan;
  String? kecamatan;
  String? kabupatenKota;
  String? provinsi;
  String? kodeNegara;

  final comps = item['address_components'];
  if (comps is List) {
    for (final c in comps) {
      if (c is! Map) continue;
      final longName = c['long_name']?.toString().trim() ?? '';
      final shortName = c['short_name']?.toString().trim() ?? '';
      final types = c['types'] is List
          ? (c['types'] as List).map((t) => t.toString()).toSet()
          : const <String>{};
      if (longName.isEmpty) continue;
      if (types.contains('route')) jalan ??= longName;
      if (types.contains('street_number')) nomor ??= longName;
      if (types.contains('administrative_area_level_4') ||
          types.contains('sublocality_level_1') ||
          types.contains('sublocality')) {
        kelurahan ??= longName;
      }
      if (types.contains('administrative_area_level_3')) {
        kecamatan ??= longName;
      }
      if (types.contains('administrative_area_level_2')) {
        kabupatenKota ??= longName;
      }
      if (types.contains('administrative_area_level_1')) {
        provinsi ??= longName;
      }
      if (types.contains('country')) {
        kodeNegara ??= shortName.isNotEmpty ? shortName : longName;
      }
    }
  }

  return {
    'placeId': item['place_id']?.toString(),
    'formattedAddress': item['formatted_address']?.toString(),
    'jalan': jalan,
    'nomor': nomor,
    'kelurahan': kelurahan,
    'kecamatan': kecamatan,
    'kabupatenKota': kabupatenKota,
    'provinsi': provinsi,
    'kodeNegara': kodeNegara,
  };
}

Future<void> _tanganiPeriksaLokasiFoto(
  HttpRequest request,
  HttpClient httpClient,
) async {
  final visionKey = _bacaVisionKey();
  final mapsKey = _bacaMapsBackendKey();
  final rahasia = [visionKey, mapsKey];

  if (visionKey.isEmpty) {
    await _kirimJson(request.response, HttpStatus.serviceUnavailable, {
      'kode': 'LAYANAN_BELUM_DIKONFIGURASI',
      'statusHttp': HttpStatus.serviceUnavailable,
      'pesan':
          'GOOGLE_CLOUD_VISION_API_KEY belum disetel pada environment server proxy.',
    });
    return;
  }

  Map<String, Object?> body;
  try {
    final mentah = await utf8.decoder.bind(request).join();
    if (mentah.length > 16 * 1024 * 1024) {
      await _kirimJson(request.response, HttpStatus.requestEntityTooLarge, {
        'kode': 'PAYLOAD_TERLALU_BESAR',
        'statusHttp': HttpStatus.requestEntityTooLarge,
        'pesan': 'Ukuran foto melebihi batas pemeriksaan proxy.',
      });
      return;
    }
    final parsed = jsonDecode(mentah);
    if (parsed is! Map<String, Object?>) {
      throw const FormatException('Format JSON tidak valid.');
    }
    body = parsed;
  } catch (_) {
    await _kirimJson(request.response, HttpStatus.badRequest, {
      'kode': 'PERMINTAAN_TIDAK_VALID',
      'statusHttp': HttpStatus.badRequest,
      'pesan': 'Body JSON permintaan pemeriksaan foto tidak valid.',
    });
    return;
  }

  final imageBase64 = (body['imageBase64'] as String?)?.trim() ?? '';
  if (imageBase64.isEmpty) {
    await _kirimJson(request.response, HttpStatus.badRequest, {
      'kode': 'FOTO_KOSONG',
      'statusHttp': HttpStatus.badRequest,
      'pesan': 'Data foto base64 wajib diisi.',
    });
    return;
  }

  final kecamatanPin = (body['kecamatanPin'] as String?)?.trim();

  // Panggil Google Cloud Vision API menggunakan header X-Goog-Api-Key
  // agar kunci API tidak pernah berada di URL atau log.
  final visionUri = Uri.parse(
    'https://vision.googleapis.com/v1/images:annotate',
  );
  final visionPayload = jsonEncode({
    'requests': [
      {
        'image': {'content': imageBase64},
        'features': [
          {'type': 'LANDMARK_DETECTION', 'maxResults': 5},
          {'type': 'TEXT_DETECTION', 'maxResults': 10},
        ],
      },
    ],
  });

  int visionStatus;
  String visionBody;
  try {
    final req = await httpClient.postUrl(visionUri);
    req.headers.contentType = ContentType.json;
    req.headers.set('X-Goog-Api-Key', visionKey);
    req.add(utf8.encode(visionPayload));
    final res = await req.close().timeout(const Duration(seconds: 25));
    visionStatus = res.statusCode;
    visionBody = await utf8.decoder.bind(res).join();
  } catch (e) {
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_JARINGAN_VISION',
      'statusHttp': HttpStatus.badGateway,
      'pesan':
          'Tidak dapat terhubung ke Google Cloud Vision API '
          '(${_sanitasiPesan(e.toString(), rahasia)}).',
    });
    return;
  }

  Map<String, Object?> visionJson;
  try {
    final parsed = jsonDecode(visionBody);
    visionJson = parsed is Map<String, Object?> ? parsed : <String, Object?>{};
  } catch (_) {
    visionJson = <String, Object?>{};
  }

  if (visionStatus < 200 || visionStatus >= 300) {
    final errObj = visionJson['error'];
    final diagnosis = _ekstrakDiagnosisError(errObj, rahasia);
    if (visionStatus == HttpStatus.forbidden) {
      _logDiagnosisError('Vision', visionStatus, errObj, rahasia);
    }
    String detail = 'Permintaan ditolak oleh Google Cloud Vision API.';
    String? statusTeks;
    if (errObj is Map) {
      final msg = errObj['message']?.toString();
      statusTeks = errObj['status']?.toString();
      if (msg != null && msg.trim().isNotEmpty) {
        detail = _sanitasiPesan(msg, rahasia);
      }
    }
    final ringkasDiag = diagnosis.isEmpty
        ? null
        : diagnosis
              .map(
                (d) => [
                  d['reason'],
                  if (d['service'] != null) 'service=${d['service']}',
                ].whereType<String>().join(' '),
              )
              .join('; ');
    final prefix = statusTeks == null || statusTeks.isEmpty
        ? 'HTTP $visionStatus'
        : 'HTTP $visionStatus · $statusTeks';
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_VISION_API',
      'tahap': 'vision',
      'statusHttp': visionStatus,
      'alasanPenyedia': ?ringkasDiag,
      'pesan':
          'Google Cloud Vision menolak permintaan ($prefix): $detail'
          '${ringkasDiag == null ? '' : ' [$ringkasDiag]'}',
    });
    return;
  }

  final responses = visionJson['responses'];
  if (responses is! List || responses.isEmpty || responses.first is! Map) {
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'RESPONS_VISION_KOSONG',
      'statusHttp': visionStatus,
      'pesan': 'Respons Google Cloud Vision API tidak memuat hasil anotasi.',
    });
    return;
  }

  final pertama = responses.first as Map;
  if (pertama['error'] is Map) {
    final err = pertama['error'] as Map;
    final code = err['code'];
    final msg = _sanitasiPesan(
      err['message']?.toString() ?? 'Anotasi foto ditolak oleh Google Vision.',
      rahasia,
    );
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_VISION_API',
      'statusHttp': code is int ? code : HttpStatus.badGateway,
      'pesan':
          'Google Cloud Vision gagal memproses foto (kode ${code ?? '-'}): $msg',
    });
    return;
  }

  final landmarks = _ekstrakLandmarks(pertama['landmarkAnnotations']);
  final (:teksPenuh, :barisTeks) = _ekstrakTeks(pertama['textAnnotations']);

  // Cari kandidat lokasi pada konteks Bandung melalui Google Places API (New) Text Search.
  final kandidatFrasa = _ekstrakFrasaUntukPlaces(
    barisTeks,
    namaKecamatanPin: kecamatanPin,
  );
  final geocoding = <String, List<Map<String, Object?>>>{};
  String? catatanPlaces;
  for (final frasa in kandidatFrasa) {
    final hasilPlaces = await _cariTempatBandungPlacesNew(
      httpClient,
      frasa,
      mapsKey,
      rahasia,
    );
    geocoding[frasa] = hasilPlaces.kandidat;
    catatanPlaces ??= hasilPlaces.catatanGalat;
  }

  await _kirimJson(request.response, HttpStatus.ok, {
    'provider': 'Google Cloud Vision API',
    'atribusiGeocoding': kandidatFrasa.isNotEmpty
        ? 'Google Places API (New)'
        : null,
    'catatanPencarianLokasi': catatanPlaces,
    'landmarks': landmarks,
    'teksPenuh': teksPenuh,
    'barisTeks': barisTeks,
    'geocoding': geocoding,
  });
}

List<Map<String, Object?>> _ekstrakLandmarks(Object? raw) {
  if (raw is! List) return const [];
  final hasil = <Map<String, Object?>>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final nama = item['description']?.toString().trim() ?? '';
    if (nama.isEmpty) continue;
    final skor = (item['score'] is num)
        ? (item['score'] as num).toDouble()
        : null;
    double? lat;
    double? lon;
    final locations = item['locations'];
    if (locations is List) {
      for (final loc in locations) {
        if (loc is Map && loc['latLng'] is Map) {
          final ll = loc['latLng'] as Map;
          if (ll['latitude'] is num && ll['longitude'] is num) {
            lat = (ll['latitude'] as num).toDouble();
            lon = (ll['longitude'] as num).toDouble();
            break;
          }
        }
      }
    }
    hasil.add({
      'nama': nama,
      'skor': skor,
      'latitude': lat,
      'longitude': lon,
    });
  }
  return hasil;
}

({String teksPenuh, List<String> barisTeks}) _ekstrakTeks(Object? raw) {
  if (raw is! List || raw.isEmpty) {
    return (teksPenuh: '', barisTeks: const <String>[]);
  }
  final pertama = raw.first;
  if (pertama is! Map) {
    return (teksPenuh: '', barisTeks: const <String>[]);
  }
  final teksPenuh = pertama['description']?.toString().trim() ?? '';
  if (teksPenuh.isEmpty) {
    return (teksPenuh: '', barisTeks: const <String>[]);
  }
  final baris = teksPenuh
      .split(RegExp(r'\r?\n'))
      .map((b) => b.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((b) => b.isNotEmpty)
      .toList(growable: false);
  return (teksPenuh: teksPenuh, barisTeks: baris);
}

final RegExp _polaPenandaLokasi = RegExp(
  r'\b('
  r'jl\.?|jln\.?|jalan|gg\.?|gang|'
  r'pasar|stasiun|terminal|alun[\s-]?alun|taman|lapangan|'
  r'rs\.?|rsud|rumah\s+sakit|puskesmas|'
  r'sdn|smpn|sman|smkn|universitas|institut|politeknik|'
  r'polsek|polres|koramil|kantor\s+pos|balai\s+kota|'
  r'masjid\s+(raya|agung)|gedung|monumen|museum|plaza|mall|mal|'
  r'jembatan|flyover|gerbang\s+tol|bunderan|bundaran|simpang'
  r')\b',
  caseSensitive: false,
);

List<String> _ekstrakFrasaUntukPlaces(
  List<String> barisTeks, {
  String? namaKecamatanPin,
}) {
  final hasil = <String>[];
  final sudah = <String>{};
  final normKec = (namaKecamatanPin ?? '').toLowerCase().trim();

  for (final mentah in barisTeks) {
    final bersih = mentah
        .replaceAll(RegExp(r'^[\s\-:•.,]+|[\s\-:•.,]+$'), '')
        .trim();
    if (bersih.length < 4) continue;
    final norm = bersih
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (norm.length < 4 || norm == normKec || !sudah.add(norm)) continue;
    if (_polaPenandaLokasi.hasMatch(bersih) && norm.split(' ').length >= 2) {
      hasil.add(bersih);
      if (hasil.length >= 3) break;
    }
  }
  return hasil;
}

/// Mencari kandidat lokasi dari teks OCR menggunakan Google Places API (New)
/// Text Search dengan pembatasan wilayah Bandung Raya dan field mask minimal.
Future<({List<Map<String, Object?>> kandidat, String? catatanGalat})>
_cariTempatBandungPlacesNew(
  HttpClient httpClient,
  String frasa,
  String apiKey,
  List<String> rahasia,
) async {
  if (apiKey.isEmpty) {
    return (
      kandidat: const <Map<String, Object?>>[],
      catatanGalat:
          'GOOGLE_MAPS_BACKEND_API_KEY belum disetel untuk Google Places API (New).',
    );
  }
  try {
    final uri = Uri.parse('https://places.googleapis.com/v1/places:searchText');
    final payload = jsonEncode({
      'textQuery': '$frasa, Bandung, Jawa Barat',
      'languageCode': 'id',
      'regionCode': 'ID',
      'maxResultCount': 3,
      'locationRestriction': {
        'rectangle': {
          'low': {'latitude': -7.12, 'longitude': 107.45},
          'high': {'latitude': -6.78, 'longitude': 107.82},
        },
      },
    });

    final req = await httpClient.postUrl(uri);
    req.headers.contentType = ContentType.json;
    req.headers.set('X-Goog-Api-Key', apiKey);
    // Minta hanya field yang benar-benar dipakai aplikasi.
    req.headers.set(
      'X-Goog-FieldMask',
      'places.id,places.displayName,places.formattedAddress,places.location',
    );
    req.add(utf8.encode(payload));

    final res = await req.close().timeout(const Duration(seconds: 12));
    final body = await utf8.decoder.bind(res).join();

    Map<String, Object?> parsed;
    try {
      final decoded = jsonDecode(body);
      parsed = decoded is Map<String, Object?> ? decoded : <String, Object?>{};
    } catch (_) {
      parsed = <String, Object?>{};
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final diagnosis = _ekstrakDiagnosisError(parsed['error'], rahasia);
      if (res.statusCode == HttpStatus.forbidden) {
        _logDiagnosisError('Places', res.statusCode, parsed['error'], rahasia);
      }
      final errMsg = parsed['error'] is Map
          ? (parsed['error'] as Map)['message']?.toString()
          : null;
      final ringkasDiag = diagnosis.isEmpty
          ? null
          : diagnosis.map((d) => d['reason']).whereType<String>().join('; ');
      return (
        kandidat: const <Map<String, Object?>>[],
        catatanGalat:
            'Google Places API (New) mengembalikan HTTP ${res.statusCode}'
            '${errMsg == null ? '' : ': ${_sanitasiPesan(errMsg, rahasia)}'}'
            '${ringkasDiag == null ? '' : ' [$ringkasDiag]'}',
      );
    }

    final places = parsed['places'];
    if (places is! List) {
      return (kandidat: const <Map<String, Object?>>[], catatanGalat: null);
    }

    final hasil = <Map<String, Object?>>[];
    for (final item in places) {
      if (item is! Map) continue;
      final loc = item['location'];
      if (loc is! Map) continue;
      final lat = loc['latitude'];
      final lon = loc['longitude'];
      if (lat is! num || lon is! num) continue;

      final displayNameObj = item['displayName'];
      final displayName = displayNameObj is Map
          ? displayNameObj['text']?.toString().trim() ?? ''
          : '';
      final formatted = item['formattedAddress']?.toString().trim() ?? '';
      final namaTampil = [
        if (displayName.isNotEmpty) displayName,
        if (formatted.isNotEmpty && !formatted.startsWith(displayName))
          formatted,
      ].join(' — ');
      if (namaTampil.isEmpty) continue;

      hasil.add({
        'placeId': item['id']?.toString(),
        'namaTampil': namaTampil,
        'latitude': lat.toDouble(),
        'longitude': lon.toDouble(),
      });
    }
    return (kandidat: hasil, catatanGalat: null);
  } catch (e) {
    return (
      kandidat: const <Map<String, Object?>>[],
      catatanGalat:
          'Pencarian Google Places API (New) gagal (${_sanitasiPesan(e.toString(), rahasia)}).',
    );
  }
}
