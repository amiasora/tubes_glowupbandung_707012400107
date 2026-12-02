import 'dart:convert';
import 'dart:io';

/// Proxy lokal untuk pemeriksaan lokasi foto jarak jauh (slot 1)
/// menggunakan Google Cloud Vision API (`LANDMARK_DETECTION` + `TEXT_DETECTION`)
/// dan geocoding Nominatim untuk petunjuk nama jalan/tempat spesifik di Bandung.
///
/// Jalankan di PowerShell:
///   `$env:GOOGLE_CLOUD_VISION_API_KEY = "API_KEY_ANDA"`
///   `dart run tool/proxy_analisis_lokasi_foto.dart`
///
/// Kunci API hanya dibaca dari environment server proxy dan tidak pernah
/// dikirim ke klien Flutter, URL, atau log.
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
  final keyTersedia = _bacaApiKey().isNotEmpty;
  stdout.writeln(
    'Proxy Analisis Lokasi Foto Glow Up Bandung aktif di '
    'http://${server.address.address}:${server.port}',
  );
  stdout.writeln(
    'Status GOOGLE_CLOUD_VISION_API_KEY: '
    '${keyTersedia ? 'TERSEDIA' : 'BELUM DISETEL'}',
  );
  stdout.writeln('Endpoint: GET /health, POST /api/periksa-lokasi-foto');

  final httpClient = HttpClient()..connectionTimeout = const Duration(seconds: 20);

  await for (final request in server) {
    await _tanganiRequest(request, httpClient);
  }
}

String _bacaApiKey() =>
    Platform.environment['GOOGLE_CLOUD_VISION_API_KEY']?.trim() ?? '';

String _sanitasiPesan(String pesan, String apiKey) {
  var bersih = pesan.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (apiKey.isNotEmpty) {
    bersih = bersih.replaceAll(apiKey, '[REDACTED]');
  }
  bersih = bersih.replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{10,}'), '[REDACTED]');
  if (bersih.length > 320) {
    bersih = '${bersih.substring(0, 320)}…';
  }
  return bersih;
}

void _logDiagnosis403(Object? errObj, String apiKey) {
  final baris = <String>[];
  if (errObj is Map && errObj['details'] is List) {
    for (final item in errObj['details'] as List) {
      if (item is! Map) continue;
      final reasonMentah = item['reason']?.toString().trim() ?? '';
      if (reasonMentah.isEmpty) continue;
      final bagian = <String>[
        'reason=${_sanitasiPesan(reasonMentah, apiKey)}',
      ];
      final meta = item['metadata'];
      if (meta is Map) {
        final service = meta['service']?.toString().trim() ?? '';
        final consumer = meta['consumer']?.toString().trim() ?? '';
        if (service.isNotEmpty) {
          bagian.add('service=${_sanitasiPesan(service, apiKey)}');
        }
        if (consumer.isNotEmpty) {
          bagian.add('consumer=${_sanitasiPesan(consumer, apiKey)}');
        }
      }
      baris.add('[Vision 403] ${bagian.join(' | ')}');
    }
  }
  if (baris.isEmpty) {
    stderr.writeln('[Vision 403] reason=(tidak tersedia)');
    return;
  }
  for (final item in baris) {
    stderr.writeln(item);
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
      'layanan': 'proxy-analisis-lokasi-foto-vision',
      'visionTerkonfigurasi': _bacaApiKey().isNotEmpty,
    });
    return;
  }

  if (request.method == 'POST' && path == '/api/periksa-lokasi-foto') {
    await _tanganiPeriksaLokasiFoto(request, httpClient);
    return;
  }

  await _kirimJson(request.response, HttpStatus.notFound, {
    'kode': 'ENDPOINT_TIDAK_DITEMUKAN',
    'pesan': 'Endpoint tidak ditemukan. Gunakan GET /health atau POST /api/periksa-lokasi-foto.',
  });
}

Future<void> _tanganiPeriksaLokasiFoto(
  HttpRequest request,
  HttpClient httpClient,
) async {
  final apiKey = _bacaApiKey();
  if (apiKey.isEmpty) {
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
  // agar kunci API tidak pernah berada di URL.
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
    req.headers.set('X-Goog-Api-Key', apiKey);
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
          '(${_sanitasiPesan(e.toString(), apiKey)}).',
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
    if (visionStatus == HttpStatus.forbidden) {
      _logDiagnosis403(errObj, apiKey);
    }
    String detail = 'Permintaan ditolak oleh Google Cloud Vision API.';
    String? statusTeks;
    if (errObj is Map) {
      final msg = errObj['message']?.toString();
      statusTeks = errObj['status']?.toString();
      if (msg != null && msg.trim().isNotEmpty) {
        detail = _sanitasiPesan(msg, apiKey);
      }
    }
    final prefix = statusTeks == null || statusTeks.isEmpty
        ? 'HTTP $visionStatus'
        : 'HTTP $visionStatus · $statusTeks';
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_VISION_API',
      'statusHttp': visionStatus,
      'pesan': 'Google Cloud Vision menolak permintaan ($prefix): $detail',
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
      apiKey,
    );
    await _kirimJson(request.response, HttpStatus.badGateway, {
      'kode': 'GALAT_VISION_API',
      'statusHttp': code is int ? code : HttpStatus.badGateway,
      'pesan': 'Google Cloud Vision gagal memproses foto (kode ${code ?? '-'}): $msg',
    });
    return;
  }

  final landmarks = _ekstrakLandmarks(pertama['landmarkAnnotations']);
  final (:teksPenuh, :barisTeks) = _ekstrakTeks(pertama['textAnnotations']);

  // Jalankan geocoding Nominatim untuk frasa teks lokasi yang cukup spesifik.
  final kandidatFrasa = _ekstrakFrasaUntukGeocode(
    barisTeks,
    namaKecamatanPin: kecamatanPin,
  );
  final geocoding = <String, List<Map<String, Object?>>>{};
  for (final frasa in kandidatFrasa) {
    geocoding[frasa] = await _geocodeBandung(httpClient, frasa);
  }

  await _kirimJson(request.response, HttpStatus.ok, {
    'provider': 'Google Cloud Vision API',
    'atribusiGeocoding': geocoding.isNotEmpty
        ? 'OpenStreetMap Nominatim'
        : null,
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
    final skor = (item['score'] is num) ? (item['score'] as num).toDouble() : null;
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

List<String> _ekstrakFrasaUntukGeocode(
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

Future<List<Map<String, Object?>>> _geocodeBandung(
  HttpClient httpClient,
  String frasa,
) async {
  try {
    final query = '$frasa, Bandung, Jawa Barat, Indonesia';
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'format': 'jsonv2',
      'limit': '3',
      'countrycodes': 'id',
      'viewbox': '107.45,-6.78,107.82,-7.12',
      'bounded': '1',
      'q': query,
    });
    final req = await httpClient.getUrl(uri);
    req.headers.set(
      'User-Agent',
      'GlowUpBandung/1.0 (proxy-analisis-lokasi-foto)',
    );
    req.headers.set('Accept-Language', 'id,en');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != HttpStatus.ok) return const [];
    final body = await utf8.decoder.bind(res).join();
    final parsed = jsonDecode(body);
    if (parsed is! List) return const [];
    final hasil = <Map<String, Object?>>[];
    for (final item in parsed) {
      if (item is! Map) continue;
      final lat = double.tryParse(item['lat']?.toString() ?? '');
      final lon = double.tryParse(item['lon']?.toString() ?? '');
      final nama = item['display_name']?.toString().trim() ?? '';
      if (lat == null || lon == null || nama.isEmpty) continue;
      hasil.add({
        'namaTampil': nama,
        'latitude': lat,
        'longitude': lon,
      });
    }
    return hasil;
  } catch (_) {
    return const [];
  }
}
