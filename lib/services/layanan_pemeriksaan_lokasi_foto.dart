import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/pemeriksaan_lokasi_foto.dart';
import 'analisis_lokasi_foto.dart';

/// Kontrak layanan pemeriksaan lokasi foto jarak jauh (slot 1).
abstract class PemeriksaLokasiFoto {
  Future<HasilPemeriksaanLokasiFoto> periksa({
    required Uint8List bytesFotoTanpaStempel,
    required String mimeType,
    required SidikPemeriksaanLokasiFoto sidik,
  });
}

/// Penyimpanan sesi sementara hasil pemeriksaan lokasi foto per laporan,
/// sehingga jika foto jarak jauh atau pin berubah, hasil sebelumnya langsung
/// ditandai sebagai perlu diperiksa ulang.
class RiwayatSesiPemeriksaanLokasiFoto {
  RiwayatSesiPemeriksaanLokasiFoto._();

  static final Map<int, HasilPemeriksaanLokasiFoto> _hasil = {};

  static HasilPemeriksaanLokasiFoto? ambil(int idLaporan) => _hasil[idLaporan];

  static void simpan(HasilPemeriksaanLokasiFoto hasil) {
    _hasil[hasil.sidik.idLaporan] = hasil;
  }

  static void hapus(int idLaporan) {
    _hasil.remove(idLaporan);
  }

  static void bersihkan() {
    _hasil.clear();
  }
}

/// Layanan pemeriksaan lokasi foto jarak jauh melalui server proxy lokal
/// (`tool/proxy_analisis_lokasi_foto.dart`) yang memanggil Google Cloud Vision API.
///
/// Aplikasi Flutter hanya menerima URL endpoint proxy melalui
/// `--dart-define=GUB_FOTO_LOKASI_PROXY_URL=http://127.0.0.1:8787`
/// dan tidak pernah menyimpan atau mengirim kunci API Google di klien.
class LayananPemeriksaanLokasiFotoVision implements PemeriksaLokasiFoto {
  LayananPemeriksaanLokasiFotoVision({
    String? proxyBaseUrl,
    http.Client? httpClient,
    DateTime Function()? sekarang,
    Duration batasWaktu = const Duration(seconds: 30),
  }) : _proxyBaseUrl = (proxyBaseUrl ?? _defaultProxyUrl).trim(),
       _httpClient = httpClient,
       _sekarang = sekarang ?? _waktuUtcSekarang,
       _batasWaktu = batasWaktu;

  static const String _defaultProxyUrl = String.fromEnvironment(
    'GUB_FOTO_LOKASI_PROXY_URL',
  );

  static final LayananPemeriksaanLokasiFotoVision instance =
      LayananPemeriksaanLokasiFotoVision();

  final String _proxyBaseUrl;
  final http.Client? _httpClient;
  final DateTime Function() _sekarang;
  final Duration _batasWaktu;

  static DateTime _waktuUtcSekarang() => DateTime.now().toUtc();

  Uri? _bangunEndpoint() {
    if (_proxyBaseUrl.isEmpty) return null;
    final parsed = Uri.tryParse(_proxyBaseUrl);
    if (parsed == null ||
        !parsed.hasScheme ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty) {
      return null;
    }
    if (parsed.path.endsWith('/api/periksa-lokasi-foto')) {
      return parsed;
    }
    final dasar = _proxyBaseUrl.endsWith('/')
        ? _proxyBaseUrl.substring(0, _proxyBaseUrl.length - 1)
        : _proxyBaseUrl;
    return Uri.parse('$dasar/api/periksa-lokasi-foto');
  }

  @override
  Future<HasilPemeriksaanLokasiFoto> periksa({
    required Uint8List bytesFotoTanpaStempel,
    required String mimeType,
    required SidikPemeriksaanLokasiFoto sidik,
  }) async {
    final waktu = _sekarang().toUtc();
    final endpoint = _bangunEndpoint();
    if (endpoint == null) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
        ringkasan: 'Alamat proxy Google Cloud Vision belum dikonfigurasi.',
        alasan:
            'Jalankan server proxy (dart run tool/proxy_analisis_lokasi_foto.dart) '
            'dengan GOOGLE_CLOUD_VISION_API_KEY di environment, lalu jalankan '
            'Flutter dengan --dart-define=GUB_FOTO_LOKASI_PROXY_URL=http://127.0.0.1:8787.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
      );
    }

    final client = _httpClient ?? http.Client();
    final tutupSetelah = _httpClient == null;
    try {
      final respons = await client
          .post(
            endpoint,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'imageBase64': base64Encode(bytesFotoTanpaStempel),
              'mimeType': mimeType,
              'kecamatanPin': sidik.kecamatanPin,
              'latitudePin': sidik.latitudePin,
              'longitudePin': sidik.longitudePin,
            }),
          )
          .timeout(_batasWaktu);

      Map<String, Object?> payload;
      try {
        final parsed = jsonDecode(respons.body);
        payload = parsed is Map<String, Object?> ? parsed : <String, Object?>{};
      } catch (_) {
        payload = <String, Object?>{};
      }

      final kodeGalat = payload['kode']?.toString();
      final statusHttpDilaporkan = payload['statusHttp'] is int
          ? payload['statusHttp'] as int
          : respons.statusCode;
      final pesanAman = bersihkanPesan(payload['pesan']?.toString());

      if (respons.statusCode == 503 &&
          kodeGalat == 'LAYANAN_BELUM_DIKONFIGURASI') {
        return HasilPemeriksaanLokasiFoto(
          status: StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
          ringkasan: 'Google Cloud Vision API belum dikonfigurasi pada server proxy.',
          alasan:
              pesanAman ??
              'Setel environment GOOGLE_CLOUD_VISION_API_KEY pada terminal '
                  'proxy, lalu coba lagi.',
          sidik: sidik,
          diperiksaAtUtc: waktu,
          sumberAnalisis: 'Google Cloud Vision API',
          kodeStatusHttp: statusHttpDilaporkan,
        );
      }

      if (respons.statusCode < 200 || respons.statusCode >= 300) {
        return HasilPemeriksaanLokasiFoto(
          status: StatusKecocokanLokasiFoto.gagalMemeriksa,
          ringkasan:
              'Pemeriksaan Google Cloud Vision gagal (HTTP $statusHttpDilaporkan).',
          alasan:
              pesanAman ??
              'Layanan mengembalikan kode respons HTTP $statusHttpDilaporkan. '
                  'Coba lagi atau periksa foto secara manual.',
          sidik: sidik,
          diperiksaAtUtc: waktu,
          sumberAnalisis: 'Google Cloud Vision API',
          kodeStatusHttp: statusHttpDilaporkan,
        );
      }

      return evaluasiPayloadVision(
        payload: payload,
        sidik: sidik,
        diperiksaAtUtc: waktu,
      );
    } on TimeoutException {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan: 'Permintaan ke layanan pemeriksaan foto melebihi batas waktu.',
        alasan:
            'Server proxy tidak merespons tepat waktu. Pastikan proxy lokal '
            'dan koneksi ke Google Cloud Vision aktif, lalu coba lagi.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
      );
    } catch (_) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan: 'Tidak dapat menghubungi server proxy pemeriksaan foto.',
        alasan:
            'Pastikan proxy berjalan di ${endpoint.origin} '
            '(dart run tool/proxy_analisis_lokasi_foto.dart), lalu klik Coba lagi.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
      );
    } finally {
      if (tutupSetelah) client.close();
    }
  }

  /// Parser bersama untuk respons JSON 200 analisis lokasi foto (baik dari
  /// proxy lokal maupun Laravel gub-api) yang diteruskan ke mesin pencocokan
  /// [AnalisisLokasiFoto.evaluasiHasilVision].
  static HasilPemeriksaanLokasiFoto evaluasiPayloadVision({
    required Map<String, Object?> payload,
    required SidikPemeriksaanLokasiFoto sidik,
    required DateTime diperiksaAtUtc,
  }) {
    final sumber =
        payload['data'] is Map &&
            !payload.containsKey('landmarks') &&
            !payload.containsKey('barisTeks') &&
            !payload.containsKey('teksPenuh')
        ? (payload['data'] as Map).cast<String, Object?>()
        : payload;

    final landmarks = <LandmarkVision>[];
    final rawLandmarks = sumber['landmarks'];
    if (rawLandmarks is List) {
      for (final item in rawLandmarks) {
        if (item is! Map) continue;
        final nama = item['nama']?.toString().trim() ?? '';
        if (nama.isEmpty) continue;
        landmarks.add(
          LandmarkVision(
            nama: nama,
            skor: item['skor'] is num ? (item['skor'] as num).toDouble() : null,
            latitude: item['latitude'] is num
                ? (item['latitude'] as num).toDouble()
                : null,
            longitude: item['longitude'] is num
                ? (item['longitude'] as num).toDouble()
                : null,
          ),
        );
      }
    }

    final barisTeks = <String>[];
    final rawBaris = sumber['barisTeks'];
    if (rawBaris is List) {
      for (final item in rawBaris) {
        final t = item?.toString().trim() ?? '';
        if (t.isNotEmpty) barisTeks.add(t);
      }
    } else if (sumber['teksPenuh'] is String) {
      final teks = (sumber['teksPenuh'] as String).trim();
      if (teks.isNotEmpty) {
        barisTeks.addAll(
          teks
              .split(RegExp(r'\r?\n'))
              .map((b) => b.trim())
              .where((b) => b.isNotEmpty),
        );
      }
    }

    final geocoding = <String, List<KandidatGeocoding>>{};
    final rawGeo = sumber['geocoding'];
    if (rawGeo is Map) {
      for (final entry in rawGeo.entries) {
        final kunci = entry.key.toString();
        final daftar = <KandidatGeocoding>[];
        if (entry.value is List) {
          for (final item in entry.value as List) {
            if (item is! Map) continue;
            final nama = item['namaTampil']?.toString().trim() ?? '';
            final lat = item['latitude'];
            final lon = item['longitude'];
            if (nama.isNotEmpty && lat is num && lon is num) {
              daftar.add(
                KandidatGeocoding(
                  namaTampil: nama,
                  latitude: lat.toDouble(),
                  longitude: lon.toDouble(),
                ),
              );
            }
          }
        }
        geocoding[kunci] = daftar;
      }
    }

    return AnalisisLokasiFoto.evaluasiHasilVision(
      sidik: sidik,
      landmarks: landmarks,
      barisTeks: barisTeks,
      geocoding: geocoding,
      diperiksaAtUtc: diperiksaAtUtc,
      sumberAnalisis:
          sumber['provider']?.toString() ?? 'Google Cloud Vision API',
      atribusiGeocoding: sumber['atribusiGeocoding']?.toString(),
      catatanPencarianLokasi: bersihkanPesan(
        sumber['catatanPencarianLokasi']?.toString(),
      ),
    );
  }

  static String? bersihkanPesan(String? mentah) {
    if (mentah == null) return null;
    final bersih = mentah
        .replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{10,}'), '[REDACTED]')
        .replaceAll(RegExp(r'Bearer\s+\S+', caseSensitive: false), 'Bearer [REDACTED]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (bersih.isEmpty) return null;
    return bersih.length > 320 ? '${bersih.substring(0, 320)}…' : bersih;
  }
}
