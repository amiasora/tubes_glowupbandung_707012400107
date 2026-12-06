import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_lokasi.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';

void main() {
  const braga = LatLng(-6.917474, 107.609810);
  const dayeuhkolot = LatLng(-6.973041, 107.629362);
  const proxyUrl = 'http://127.0.0.1:8787';

  MockClient pencariGoogle(
    Map<String, String> hasil, {
    void Function(Uri)? periksa,
  }) => MockClient((permintaan) async {
    periksa?.call(permintaan.url);

    return http.Response(
      jsonEncode({
        'provider': 'Google Geocoding API',
        'status': 'OK',
        'hasil': {
          'kodeNegara': 'ID',
          'provinsi': 'Jawa Barat',
          ...hasil,
        },
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  });

  test(
    'melengkapi nama jalan dari Google Geocoding sambil memakai kecamatan dari polygon',
    () async {
      final layanan = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: proxyUrl,
        jedaMinimal: Duration.zero,
        jaringan: pencariGoogle(
          {
            'kecamatan': 'Sumur Bandung',
            'kabupatenKota': 'Kota Bandung',
            'kelurahan': 'Braga',
            'jalan': 'Jalan Braga',
            'nomor': '58',
          },
          periksa: (url) {
            expect(url.path, '/api/reverse-geocode');
            expect(url.queryParameters['lat'], '-6.917474');
            expect(url.queryParameters['lng'], '107.609810');
          },
        ),
      );

      final lokal = await layanan.cari(braga);
      final hasil = await layanan.cariAlamatPeta(braga, lokal);

      expect(hasil?.alamat, contains('Jalan Braga, 58'));
      expect(hasil?.kecamatan, 'Sumur Bandung');
      expect((await layanan.batasWilayahLayanan()).length, 596);
    },
  );

  test(
    'menerima Kabupaten Bandung dan memakai cache sesi ber-TTL singkat',
    () async {
      var panggilan = 0;
      var waktuSekarang = DateTime.utc(2026, 12, 3, 10, 0);

      final layanan = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: proxyUrl,
        jedaMinimal: Duration.zero,
        ttlCacheSesi: const Duration(minutes: 5),
        sekarang: () => waktuSekarang,
        jaringan: pencariGoogle(
          {
            'kecamatan': 'Kecamatan Dayeuhkolot',
            'kabupatenKota': 'Kabupaten Bandung',
            'kelurahan': 'Sukapura',
            'jalan': 'Jalan Telekomunikasi',
          },
          periksa: (_) => panggilan++,
        ),
      );

      final lokal = await layanan.cari(dayeuhkolot);
      expect(lokal?.kabupatenKota, 'Kabupaten Bandung');

      final hasil = await layanan.cariAlamatPeta(dayeuhkolot, lokal);
      expect(hasil?.alamat, contains('Jalan Telekomunikasi'));
      expect(hasil?.alamat, contains('Kabupaten Bandung'));
      expect(hasil?.kecamatan, 'Dayeuhkolot');
      expect(hasil?.kelurahan, 'Sukapura');

      // Dalam masa TTL sesi: memakai hasil sesi tanpa panggilan jaringan ulang.
      expect(await layanan.cariAlamatPeta(dayeuhkolot, lokal), hasil);
      expect(panggilan, 1);

      // Setelah TTL sesi habis: tidak menyimpan cache jangka panjang.
      waktuSekarang = waktuSekarang.add(const Duration(minutes: 6));
      await layanan.cariAlamatPeta(dayeuhkolot, lokal);
      expect(panggilan, 2);
    },
  );

  test(
    'cakupan meliputi pinggiran tiga wilayah dan mengecualikan Cimahi',
    () async {
      final layanan = LayananLokasi(aset: _AsetUji());

      final kasus = [
        (const LatLng(-6.917474, 107.609810), 'Sumur Bandung', 'Kota Bandung'),
        (dayeuhkolot, 'Dayeuhkolot', 'Kabupaten Bandung'),
        (const LatLng(-7.1050, 107.4585), 'Ciwidey', 'Kabupaten Bandung'),
        (const LatLng(-6.8171, 107.6171), 'Lembang', 'Kabupaten Bandung Barat'),
        (
          const LatLng(-6.8423, 107.4785),
          'Padalarang',
          'Kabupaten Bandung Barat',
        ),
      ];

      for (final (titik, kecamatan, kabupatenKota) in kasus) {
        final lokasi = await layanan.cari(titik);
        expect(lokasi?.kecamatan, kecamatan);
        expect(lokasi?.kabupatenKota, kabupatenKota);
      }

      expect(await layanan.cari(const LatLng(-6.8720, 107.5420)), isNull);
      expect(await layanan.cari(const LatLng(-6.962957, 106.940032)), isNull);
    },
  );

  test(
    'alamat geocoder dari wilayah berbeda tidak mengganti alamat pin',
    () async {
      final layanan = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: proxyUrl,
        jedaMinimal: Duration.zero,
        jaringan: pencariGoogle({
          'kecamatan': 'Cimahi Tengah',
          'kabupatenKota': 'Kota Cimahi',
          'kelurahan': 'Cibabat',
          'jalan': 'Jalan yang berbeda wilayah',
        }),
      );

      final lokal = await layanan.cari(dayeuhkolot);
      expect(await layanan.cariAlamatPeta(dayeuhkolot, lokal), lokal);
    },
  );

  test(
    'kecamatan lokal tetap tersedia saat geocoder gagal, timeout, atau belum dikonfigurasi',
    () async {
      final gagalHttp = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: proxyUrl,
        jedaMinimal: Duration.zero,
        jaringan: MockClient((_) async => http.Response('Tidak tersedia', 503)),
      );

      final lokal = await gagalHttp.cari(braga);
      expect(lokal?.kecamatan, 'Sumur Bandung');
      expect(await gagalHttp.cariAlamatPeta(braga, lokal), lokal);

      final gagalTimeout = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: proxyUrl,
        jedaMinimal: Duration.zero,
        jaringan: MockClient((_) async => throw TimeoutException('Timeout')),
      );
      expect(await gagalTimeout.cariAlamatPeta(braga, lokal), lokal);

      var terpanggil = false;
      final belumKonfig = LayananLokasi(
        aset: _AsetUji(),
        geocoderUrl: '',
        jaringan: MockClient((_) async {
          terpanggil = true;
          return http.Response('{}', 200);
        }),
      );
      expect(belumKonfig.reverseGeocodeTerkonfigurasi, isFalse);
      expect(await belumKonfig.cariAlamatPeta(braga, lokal), lokal);
      expect(terpanggil, isFalse);
    },
  );

  test('respons geocoding usang diabaikan saat permintaan lebih baru masuk', () async {
    final selesaiPertama = Completer<http.Response>();
    var urutan = 0;

    final layanan = LayananLokasi(
      aset: _AsetUji(),
      geocoderUrl: proxyUrl,
      jedaMinimal: Duration.zero,
      jaringan: MockClient((permintaan) async {
        urutan++;
        if (urutan == 1) {
          return selesaiPertama.future;
        }
        return http.Response(
          jsonEncode({
            'provider': 'Google Geocoding API',
            'status': 'OK',
            'hasil': {
              'kodeNegara': 'ID',
              'provinsi': 'Jawa Barat',
              'kecamatan': 'Dayeuhkolot',
              'kabupatenKota': 'Kabupaten Bandung',
              'kelurahan': 'Sukapura',
              'jalan': 'Jalan Baru',
            },
          }),
          200,
        );
      }),
    );

    final lokalBraga = await layanan.cari(braga);
    final lokalDayeuh = await layanan.cari(dayeuhkolot);

    final f1 = layanan.cariAlamatPeta(braga, lokalBraga);
    final f2 = layanan.cariAlamatPeta(dayeuhkolot, lokalDayeuh);

    final hasil2 = await f2;
    expect(hasil2?.alamat, contains('Jalan Baru'));

    selesaiPertama.complete(
      http.Response(
        jsonEncode({
          'provider': 'Google Geocoding API',
          'status': 'OK',
          'hasil': {
            'kodeNegara': 'ID',
            'provinsi': 'Jawa Barat',
            'kecamatan': 'Sumur Bandung',
            'kabupatenKota': 'Kota Bandung',
            'kelurahan': 'Braga',
            'jalan': 'Jalan Usang',
          },
        }),
        200,
      ),
    );

    final hasil1 = await f1;
    // Permintaan pertama sudah usang sehingga tidak menimpa alamat lokal.
    expect(hasil1, lokalBraga);
  });

  test('kompresi JPEG, deteksi duplikat, dan perlindungan EXIF', () async {
    final besar = img.Image(width: 2000, height: 1000);
    img.fill(besar, color: img.ColorRgb8(160, 72, 40));

    final asli = img.encodeJpg(besar, quality: 98);
    final pertama = await PemeriksaanFoto.siapkan(
      namaBerkas: 'pertama.jpg',
      bytes: asli,
    );
    final kedua = await PemeriksaanFoto.siapkan(
      namaBerkas: 'salinan.jpg',
      bytes: asli,
    );

    expect(pertama.ukuranByte, lessThan(asli.length));
    expect(img.decodeJpg(pertama.dataFoto)?.width, 1600);

    besar.exif.exifIfd[0x9003] = '2026:11:13 20:27:34';
    final berExif = img.encodeJpg(besar);

    final ketiga = await PemeriksaanFoto.siapkan(
      namaBerkas: 'ber-metadata.jpg',
      bytes: berExif,
    );

    expect(ketiga.dataFoto, orderedEquals(berExif));
    expect(ketiga.hash, isNot(pertama.hash));

    final pasangan = await PemeriksaanFoto.bandingkan([
      pertama,
      kedua,
      ketiga,
    ]);
    expect(pasangan[0].identik, isTrue);

    await expectLater(
      PemeriksaanFoto.siapkan(
        namaBerkas: 'rusak.jpg',
        bytes: Uint8List.fromList([255, 216, 255, 217]),
      ),
      throwsFormatException,
    );
  });
}

class _AsetUji extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(await File(key).readAsBytes());
}
