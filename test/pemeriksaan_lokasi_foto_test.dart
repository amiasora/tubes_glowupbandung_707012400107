import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:tubes_glowupbandung_707012400107/db/database_helper.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/models/pemeriksaan_lokasi_foto.dart';
import 'package:tubes_glowupbandung_707012400107/models/verifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/services/analisis_lokasi_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_pemeriksaan_lokasi_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/pembuat_foto_berstempel.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/stempel_foto.dart';

Uint8List _buatJpg({
  int lebar = 180,
  int tinggi = 120,
  required int seed,
}) {
  final gambar = img.Image(width: lebar, height: tinggi);
  for (var y = 0; y < tinggi; y++) {
    for (var x = 0; x < lebar; x++) {
      final r = ((x * 3 + seed * 41) % 220) + 20;
      final g = ((y * 5 + seed * 67) % 210) + 25;
      final b = (((x + y) * 2 + seed * 29) % 200) + 30;
      gambar.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 88));
}

class _PemeriksaAntrean implements PemeriksaLokasiFoto {
  _PemeriksaAntrean(this._antrean);

  final List<HasilPemeriksaanLokasiFoto Function(SidikPemeriksaanLokasiFoto)>
  _antrean;
  int dipanggil = 0;
  Uint8List? bytesTerakhir;

  @override
  Future<HasilPemeriksaanLokasiFoto> periksa({
    required Uint8List bytesFotoTanpaStempel,
    required String mimeType,
    required SidikPemeriksaanLokasiFoto sidik,
  }) async {
    dipanggil++;
    bytesTerakhir = bytesFotoTanpaStempel;
    final idx = (dipanggil - 1).clamp(0, _antrean.length - 1);
    return _antrean[idx](sidik);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sidikBraga = const SidikPemeriksaanLokasiFoto(
    idLaporan: 42,
    hashFotoJarakJauh: 'hash-slot-1-braga',
    latitudePin: -6.9175,
    longitudePin: 107.6096,
    kecamatanPin: 'Sumur Bandung',
    alamatPetaPin: 'Jl. Braga, Sumur Bandung, Kota Bandung',
  );

  final sidikGedungSate = const SidikPemeriksaanLokasiFoto(
    idLaporan: 43,
    hashFotoJarakJauh: 'hash-slot-1-gs',
    latitudePin: -6.9025,
    longitudePin: 107.6188,
    kecamatanPin: 'Bandung Wetan',
    alamatPetaPin: 'Jl. Diponegoro No. 22, Bandung Wetan, Kota Bandung',
  );

  group('Google Cloud Vision — Evaluasi & Layanan Proxy', () {
    test('1. Landmark & OCR geocoding dekat pin -> Terindikasi cocok', () async {
      final bytesAsli = _buatJpg(seed: 1);
      String? base64Terkirim;

      final client = MockClient((req) async {
        expect(req.url.path, '/api/periksa-lokasi-foto');
        final body = jsonDecode(req.body) as Map<String, Object?>;
        base64Terkirim = body['imageBase64'] as String?;
        return http.Response(
          jsonEncode({
            'provider': 'Google Cloud Vision API',
            'atribusiGeocoding': 'Google Places API (New)',
            'landmarks': [
              {
                'nama': 'Gedung Sate',
                'skor': 0.96,
                'latitude': -6.902472,
                'longitude': 107.618782,
              },
            ],
            'teksPenuh': 'JL. DIPONEGORO NO. 22',
            'barisTeks': ['JL. DIPONEGORO NO. 22'],
            'geocoding': {
              'JL. DIPONEGORO NO. 22': [
                {
                  'namaTampil': 'Jalan Diponegoro, Bandung Wetan, Kota Bandung',
                  'latitude': -6.9026,
                  'longitude': 107.6189,
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final layanan = LayananPemeriksaanLokasiFotoVision(
        proxyBaseUrl: 'http://127.0.0.1:8787',
        httpClient: client,
      );

      final hasil = await layanan.periksa(
        bytesFotoTanpaStempel: bytesAsli,
        mimeType: 'image/jpeg',
        sidik: sidikGedungSate,
      );

      expect(hasil.status, StatusKecocokanLokasiFoto.terindikasiCocok);
      expect(hasil.sumberAnalisis, 'Google Cloud Vision API');
      expect(hasil.atribusiGeocoding, 'Google Places API (New)');
      expect(hasil.petunjuk.any((p) => p.teks == 'Gedung Sate'), isTrue);
      // Pastikan byte yang dikirim ke Vision adalah citra asli tanpa stempel.
      expect(base64Terkirim, base64Encode(bytesAsli));
    });

    test('2. Petunjuk lokasi jauh dari pin -> Terindikasi tidak cocok', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'provider': 'Google Cloud Vision API',
            'atribusiGeocoding': 'Google Places API (New)',
            'landmarks': const [],
            'teksPenuh': 'PASAR BARU TRADE CENTER',
            'barisTeks': ['PASAR BARU TRADE CENTER'],
            'geocoding': {
              'PASAR BARU TRADE CENTER': [
                {
                  'namaTampil': 'Pasar Baru, Andir, Kota Bandung',
                  'latitude': -6.9179,
                  'longitude': 107.6038,
                },
              ],
            },
          }),
          200,
        );
      });

      final layanan = LayananPemeriksaanLokasiFotoVision(
        proxyBaseUrl: 'http://127.0.0.1:8787',
        httpClient: client,
      );

      final sidikGedebage = const SidikPemeriksaanLokasiFoto(
        idLaporan: 44,
        hashFotoJarakJauh: 'hash-gedebage',
        latitudePin: -6.9570,
        longitudePin: 107.6940,
        kecamatanPin: 'Gedebage',
      );

      final hasil = await layanan.periksa(
        bytesFotoTanpaStempel: _buatJpg(seed: 2),
        mimeType: 'image/jpeg',
        sidik: sidikGedebage,
      );

      expect(hasil.status, StatusKecocokanLokasiFoto.terindikasiTidakCocok);
      expect(hasil.alasan, contains('km'));
    });

    test(
      '3. Petunjuk tidak cukup (kosong, umum, hanya kecamatan, atau ambigu) -> Belum dapat dipastikan',
      () {
        final kosong = AnalisisLokasiFoto.evaluasiHasilVision(
          sidik: sidikBraga,
          landmarks: const [],
          barisTeks: const [],
          diperiksaAtUtc: DateTime.utc(2026, 12, 2, 5, 0),
        );
        expect(kosong.status, StatusKecocokanLokasiFoto.belumDapatDipastikan);

        final umumDanKecamatan = AnalisisLokasiFoto.evaluasiHasilVision(
          sidik: sidikBraga,
          landmarks: const [],
          barisTeks: const ['DILARANG BUANG SAMPAH', 'Sumur Bandung', 'Kecamatan Coblong'],
          diperiksaAtUtc: DateTime.utc(2026, 12, 2, 5, 0),
        );
        expect(
          umumDanKecamatan.status,
          StatusKecocokanLokasiFoto.belumDapatDipastikan,
        );

        final ambigu = AnalisisLokasiFoto.evaluasiHasilVision(
          sidik: sidikBraga,
          landmarks: const [],
          barisTeks: const ['Jl. Merdeka'],
          geocoding: {
            'Jl. Merdeka': const [
              KandidatGeocoding(
                namaTampil: 'Jl. Merdeka Utara, Bandung',
                latitude: -6.9110,
                longitude: 107.6100,
              ),
              KandidatGeocoding(
                namaTampil: 'Jl. Merdeka Timur, Bandung',
                latitude: -6.9420,
                longitude: 107.6520,
              ),
            ],
          },
          diperiksaAtUtc: DateTime.utc(2026, 12, 2, 5, 0),
        );
        expect(ambigu.status, StatusKecocokanLokasiFoto.belumDapatDipastikan);
      },
    );

    test(
      '4. Alamat proxy kosong atau proxy 503 -> Layanan belum dikonfigurasi',
      () async {
        final tanpaProxy = LayananPemeriksaanLokasiFotoVision(proxyBaseUrl: '');
        final hasil1 = await tanpaProxy.periksa(
          bytesFotoTanpaStempel: _buatJpg(seed: 3),
          mimeType: 'image/jpeg',
          sidik: sidikBraga,
        );
        expect(
          hasil1.status,
          StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
        );
        expect(hasil1.perluCobaLagi, isTrue);

        final proxyBelumKey = LayananPemeriksaanLokasiFotoVision(
          proxyBaseUrl: 'http://127.0.0.1:8787',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'kode': 'LAYANAN_BELUM_DIKONFIGURASI',
                'statusHttp': 503,
                'pesan': 'GOOGLE_CLOUD_VISION_API_KEY belum disetel.',
              }),
              503,
            ),
          ),
        );
        final hasil2 = await proxyBelumKey.periksa(
          bytesFotoTanpaStempel: _buatJpg(seed: 3),
          mimeType: 'image/jpeg',
          sidik: sidikBraga,
        );
        expect(
          hasil2.status,
          StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
        );
        expect(hasil2.kodeStatusHttp, 503);
      },
    );

    test(
      '5. Galat API Google (HTTP 403 / 429) -> Pemeriksaan gagal dengan kode status aman tanpa membocorkan key',
      () async {
        final layanan = LayananPemeriksaanLokasiFotoVision(
          proxyBaseUrl: 'http://127.0.0.1:8787',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'kode': 'GALAT_VISION_API',
                'statusHttp': 403,
                'pesan':
                    'Google Cloud Vision menolak permintaan (HTTP 403 · PERMISSION_DENIED): Billing belum aktif untuk AIzaSyDummyKey1234567890.',
              }),
              502,
            ),
          ),
        );

        final hasil = await layanan.periksa(
          bytesFotoTanpaStempel: _buatJpg(seed: 4),
          mimeType: 'image/jpeg',
          sidik: sidikBraga,
        );

        expect(hasil.status, StatusKecocokanLokasiFoto.gagalMemeriksa);
        expect(hasil.kodeStatusHttp, 403);
        expect(hasil.ringkasan, contains('403'));
        expect(hasil.alasan, isNot(contains('AIzaSy')));
      },
    );

    test('6. Tidak ada lagi referensi Tesseract, Photon, Nominatim, Stadia, atau flutter_map di kode produksi', () {
      final indexHtml = File('web/index.html').readAsStringSync();
      expect(indexHtml.contains('tesseract'), isFalse);
      expect(indexHtml.contains('gub_ocr_bridge'), isFalse);
      final proxy = File('tool/proxy_analisis_lokasi_foto.dart').readAsStringSync();
      expect(proxy.contains('nominatim.openstreetmap.org'), isFalse);
      expect(proxy.contains('places.googleapis.com/v1/places:searchText'), isTrue);
      expect(proxy.contains('maps.googleapis.com'), isTrue);
      expect(proxy.contains("'key': apiKey"), isTrue);
      final layananLokasi = File('lib/services/layanan_lokasi.dart').readAsStringSync();
      expect(layananLokasi.contains('photon.komoot.io'), isFalse);
      final peta = File('lib/pages/pilih_lokasi_laporan.dart').readAsStringSync();
      expect(peta.contains('flutter_map'), isFalse);
      expect(peta.contains('stadiamaps'), isFalse);
      expect(peta.contains('openstreetmap'), isFalse);
    });

    test('7. Catatan kegagalan Google Places API (New) diteruskan aman saat OCR Vision berhasil', () async {
      final layanan = LayananPemeriksaanLokasiFotoVision(
        proxyBaseUrl: 'http://127.0.0.1:8787',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'provider': 'Google Cloud Vision API',
              'atribusiGeocoding': 'Google Places API (New)',
              'catatanPencarianLokasi':
                  'Google Places API (New) gagal (HTTP 403): API belum diaktifkan.',
              'landmarks': const [],
              'barisTeks': ['JL. BRAGA NO. 58'],
              'geocoding': <String, Object?>{},
            }),
            200,
          ),
        ),
      );

      final hasil = await layanan.periksa(
        bytesFotoTanpaStempel: _buatJpg(seed: 5),
        mimeType: 'image/jpeg',
        sidik: sidikBraga,
      );

      expect(hasil.status, StatusKecocokanLokasiFoto.belumDapatDipastikan);
      expect(hasil.atribusiGeocoding, 'Google Places API (New)');
      expect(hasil.catatanPencarianLokasi, contains('Google Places API (New)'));
    });
  });

  group('Foto Bukti Berstempel & Generator PNG Unduhan', () {
    test(
      'Potret, lanskap, GPS tidak tersedia, galeri/lama, dan draf tanpa GUB; citra asli tetap tanpa stempel',
      () async {
        // 1. Foto lanskap dari kamera dengan GPS + alamat panjang + GUB
        final bytesLanskap = _buatJpg(lebar: 800, tinggi: 420, seed: 10);
        final fotoLanskap = FotoLaporan.baru(
          namaBerkas: 'slot1_lanskap.jpg',
          bytes: bytesLanskap,
          metadata: MetadataPengambilan.kamera(
            slot: 1,
            diambilAtUtc: DateTime.utc(2026, 12, 2, 1, 30),
            latitude: -6.917464,
            longitude: 107.609810,
            akurasiMeter: 7,
            keteranganLokasi:
                'Jl. Braga No. 58, Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
          ),
        );

        final hasilLanskap = await PembuatFotoBerstempel.buat(
          foto: fotoLanskap,
          kodeLaporan: 'GUB-000042',
        );
        expect(hasilLanskap.namaBerkas, 'bukti_GUB-000042_slot1.png');
        expect(hasilLanskap.lebar, 800);
        expect(hasilLanskap.tinggiFoto, 420);
        expect(hasilLanskap.tinggiPanel, greaterThan(60));
        expect(hasilLanskap.tinggi, 420 + hasilLanskap.tinggiPanel);
        expect(hasilLanskap.barisMetadata.first, contains('GUB-000042'));
        expect(hasilLanskap.barisMetadata.first, contains('02/12/2026 08:30 WIB'));
        expect(
          hasilLanskap.barisMetadata.join('\n'),
          contains('-6.917464, 107.609810'),
        );
        expect(
          hasilLanskap.barisMetadata.join('\n'),
          contains('Jl. Braga No. 58'),
        );

        // Pastikan hasil adalah PNG valid yang lebih tinggi dari foto asli (panel di bawah foto)
        final decoded = img.decodePng(hasilLanskap.bytesPng);
        expect(decoded, isNotNull);
        expect(decoded!.width, 800);
        expect(decoded.height, greaterThan(420));

        // Pastikan citra asli di FotoLaporan tetap tidak berubah (tanpa stempel)
        expect(fotoLanskap.dataFoto, orderedEquals(bytesLanskap));

        // 2. Foto potret sempit dengan alamat panjang -> panel mengembang vertikal
        final bytesPotret = _buatJpg(lebar: 360, tinggi: 640, seed: 11);
        final fotoPotret = FotoLaporan.baru(
          namaBerkas: 'slot2_potret.jpg',
          bytes: bytesPotret,
          metadata: MetadataPengambilan.kamera(
            slot: 2,
            diambilAtUtc: DateTime.utc(2026, 12, 2, 1, 35),
            latitude: -6.902500,
            longitude: 107.618800,
            keteranganLokasi:
                'Area Depan Gedung Sate, Jalan Diponegoro Nomor 22, Citarum, Bandung Wetan, Kota Bandung',
          ),
        );
        final hasilPotret = await PembuatFotoBerstempel.buat(
          foto: fotoPotret,
          kodeLaporan: 'GUB-000042',
        );
        expect(hasilPotret.lebar, greaterThanOrEqualTo(480));
        expect(hasilPotret.tinggiFoto, 640);
        expect(hasilPotret.tinggiPanel, greaterThan(80));

        // 3. Kamera tanpa GPS -> "Lokasi pengambilan belum tersedia"
        final fotoTanpaGps = FotoLaporan.baru(
          namaBerkas: 'slot3_tanpa_gps.jpg',
          bytes: _buatJpg(seed: 12),
          metadata: MetadataPengambilan.kamera(
            slot: 3,
            diambilAtUtc: DateTime.utc(2026, 12, 2, 1, 40),
          ),
        );
        final barisTanpaGps = KeteranganFoto.dari(
          fotoTanpaGps,
        ).barisStempel(kodeLaporan: 'GUB-000042');
        expect(barisTanpaGps, contains('Lokasi pengambilan belum tersedia'));

        // 4. Kamera dengan GPS tetapi tanpa alamat -> tetap tampilkan koordinat
        final fotoGpsSaja = FotoLaporan.baru(
          namaBerkas: 'selesai.jpg',
          bytes: _buatJpg(seed: 13),
          metadata: MetadataPengambilan.kamera(
            slot: 1,
            diambilAtUtc: DateTime.utc(2026, 12, 2, 2, 0),
            latitude: -6.914200,
            longitude: 107.613400,
          ),
        );
        final barisGpsSaja = KeteranganFoto.dari(
          fotoGpsSaja,
        ).barisStempel(kodeLaporan: 'GUB-000042');
        expect(barisGpsSaja.length, 2);
        expect(barisGpsSaja[1], contains('-6.914200, 107.613400'));

        // 5. Draf Warga (kodeLaporan == null) -> tidak ada nomor GUB
        final barisDraf = KeteranganFoto.dari(
          fotoLanskap,
        ).barisStempel(kodeLaporan: null);
        expect(barisDraf.first, isNot(contains('GUB-')));
        expect(barisDraf.first, contains('02/12/2026 08:30 WIB'));

        // 6. Galeri & laporan lama -> hanya tampilkan metadata sebenarnya
        final fotoGaleri = FotoLaporan.baru(
          namaBerkas: 'galeri.jpg',
          bytes: _buatJpg(seed: 14),
          metadata: MetadataPengambilan.galeri(slot: 1),
        );
        final barisGaleri = KeteranganFoto.dari(
          fotoGaleri,
        ).barisStempel(kodeLaporan: 'GUB-000042');
        expect(barisGaleri.first, 'GUB-000042 · Galeri');
        expect(barisGaleri.join(' '), contains('tidak tercatat'));

        final fotoLama = FotoLaporan.baru(
          namaBerkas: 'lama.jpg',
          bytes: _buatJpg(seed: 15),
        );
        final barisLama = KeteranganFoto.dari(
          fotoLama,
        ).barisStempel(kodeLaporan: 'GUB-000001');
        expect(barisLama.first, 'GUB-000001 · Foto laporan lama');

        // 7. Pastikan deteksi kemiripan tetap memakai citra tanpa stempel
        final pasangan = await PemeriksaanFoto.bandingkan([
          fotoLanskap,
          fotoPotret,
          fotoTanpaGps,
        ]);
        expect(pasangan.length, 3);
      },
    );

    testWidgets(
      'TombolUnduhFotoBukti merender PNG berstempel dan memanggil pengunduh',
      (tester) async {
        Uint8List? bytesDiunduh;
        String? namaDiunduh;

        final foto = FotoLaporan.baru(
          namaBerkas: 'bukti_selesai.jpg',
          bytes: _buatJpg(lebar: 640, tinggi: 360, seed: 21),
          metadata: MetadataPengambilan.kamera(
            slot: 1,
            diambilAtUtc: DateTime.utc(2026, 12, 2, 3, 15),
            latitude: -6.915000,
            longitude: 107.612000,
            keteranganLokasi: 'Jl. Asia Afrika, Sumur Bandung',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  FotoBuktiBerstempel(
                    foto: foto,
                    kodeLaporan: 'GUB-000099',
                    tinggi: 180,
                    lengkap: true,
                  ),
                  TombolUnduhFotoBukti(
                    foto: foto,
                    kodeLaporan: 'GUB-000099',
                    labelTambahan: 'selesai',
                    pengunduh: ({
                      required bytes,
                      required namaBerkas,
                      mimeType = 'image/png',
                    }) async {
                      bytesDiunduh = bytes;
                      namaDiunduh = namaBerkas;
                      return (namaBerkas: namaBerkas, jalurFile: null);
                    },
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.textContaining('GUB-000099'), findsOneWidget);
        expect(find.text('Unduh Foto Bukti'), findsOneWidget);

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const ValueKey('unduh-foto-bukti')));
          await tester.pump();
          for (var i = 0; i < 40 && bytesDiunduh == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pump();

        expect(namaDiunduh, 'bukti_GUB-000099_selesai.png');
        expect(bytesDiunduh, isNotNull);
        final decoded = img.decodePng(bytesDiunduh!);
        expect(decoded, isNotNull);
        expect(decoded!.width, 640);
        expect(decoded.height, greaterThan(360));
      },
    );
  });

  group('UI PemeriksaanAdmin (Vision + Keputusan Admin tanpa Kesimpulan)', () {
    late Directory folderUji;
    late DatabaseHelper database;
    late AkunAktif admin;
    late int idKategori;
    late int idJenis;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      folderUji = await Directory.systemTemp.createTemp('gub_vision_final_');
      await databaseFactory.setDatabasesPath(folderUji.path);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => folderUji.path,
          );
      database = DatabaseHelper.instance;
      await database.database;

      final kategori = await database.ambilKategoriAktif();
      final jenis = await database.ambilJenisSampahAktif();
      idKategori = kategori.first.idKategori;
      idJenis = jenis.first.idJenis;

      final akunAdmin = await SesiAkun.periksaKredensial(
        email: 'admin@glowup.test',
        kataSandi: SesiAkun.kataSandiDemo,
      );
      admin = akunAdmin!;
    });

    setUp(() {
      SesiAkun.aktifkan(admin);
      RiwayatSesiPemeriksaanLokasiFoto.bersihkan();
    });

    tearDownAll(() async {
      SesiAkun.keluar();
      final db = await database.database;
      await db.close();
      try {
        if (folderUji.existsSync()) {
          await folderUji.delete(recursive: true);
        }
      } catch (_) {}
    });

    testWidgets(
      'Vision: Belum dikonfigurasi -> Coba lagi -> Galat HTTP 403 -> Coba lagi -> Cocok (Gedung Sate), simpan Keputusan Admin tanpa Kesimpulan',
      (tester) async {
        final waktu = DateTime.utc(2026, 12, 2, 4, 0);
        final bytesSlot1 = _buatJpg(seed: 31);
        late final LaporanSampah laporan;

        await tester.runAsync(() async {
          laporan = await database.tambahLaporan(
            LaporanSampah(
              idWarga: 1,
              idKategori: idKategori,
              deskripsiLaporan: 'Tumpukan sampah dekat Gedung Sate.',
              deskripsiLokasi: 'Jl. Diponegoro No. 22',
              kecamatan: 'Bandung Wetan',
              latitude: -6.9025,
              longitude: 107.6188,
              alamatPeta: 'Jl. Diponegoro No. 22, Bandung Wetan, Kota Bandung',
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktu,
              dibuatAtUtc: waktu,
              kunciKirim: 'uji-vision-ui-1',
            ),
            idJenisSampah: [idJenis],
            foto: [
              FotoLaporan.baru(
                namaBerkas: 'slot1_gs.jpg',
                bytes: bytesSlot1,
                metadata: MetadataPengambilan.kamera(
                  slot: 1,
                  diambilAtUtc: waktu,
                  latitude: -6.9026,
                  longitude: 107.6189,
                  akurasiMeter: 6,
                  keteranganLokasi: 'Citarum, Bandung Wetan',
                ),
              ),
              FotoLaporan.baru(
                namaBerkas: 'slot2.jpg',
                bytes: _buatJpg(seed: 32),
                metadata: MetadataPengambilan.kamera(
                  slot: 2,
                  diambilAtUtc: waktu,
                ),
              ),
              FotoLaporan.baru(
                namaBerkas: 'slot3.jpg',
                bytes: _buatJpg(seed: 33),
                metadata: MetadataPengambilan.kamera(
                  slot: 3,
                  diambilAtUtc: waktu,
                ),
              ),
            ],
          );
        });

        final pemeriksa = _PemeriksaAntrean([
          (sidik) => HasilPemeriksaanLokasiFoto(
            status: StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
            ringkasan: 'Alamat proxy Google Cloud Vision belum dikonfigurasi.',
            alasan: 'Setel GUB_FOTO_LOKASI_PROXY_URL.',
            sidik: sidik,
            diperiksaAtUtc: DateTime.utc(2026, 12, 2, 4, 1),
            sumberAnalisis: 'Google Cloud Vision API',
          ),
          (sidik) => HasilPemeriksaanLokasiFoto(
            status: StatusKecocokanLokasiFoto.gagalMemeriksa,
            ringkasan: 'Pemeriksaan Google Cloud Vision gagal (HTTP 403).',
            alasan: 'Google Cloud Vision menolak permintaan (HTTP 403).',
            sidik: sidik,
            diperiksaAtUtc: DateTime.utc(2026, 12, 2, 4, 2),
            sumberAnalisis: 'Google Cloud Vision API',
            kodeStatusHttp: 403,
          ),
          (sidik) => AnalisisLokasiFoto.evaluasiHasilVision(
            sidik: sidik,
            landmarks: const [
              LandmarkVision(
                nama: 'Gedung Sate',
                skor: 0.95,
                latitude: -6.902472,
                longitude: 107.618782,
              ),
            ],
            barisTeks: const ['JL. DIPONEGORO NO. 22'],
            diperiksaAtUtc: DateTime.utc(2026, 12, 2, 4, 3),
          ),
        ]);

        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1366, 900);
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PemeriksaanAdmin(
                    akun: admin,
                    idLaporan: laporan.idLaporan!,
                    onBerubah: () {},
                    pemeriksaLokasiFoto: pemeriksa,
                  ),
                ),
              ),
            ),
          );
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Pemeriksaan Lokasi Foto').evaluate().isNotEmpty) {
              break;
            }
          }
        });

        expect(find.text('Keputusan Admin'), findsOneWidget);
        expect(find.text('Kesimpulan'), findsNothing);

        // 1. Klik Periksa -> Layanan belum dikonfigurasi
        final tombolPeriksa = find.byKey(
          const ValueKey('tombol-periksa-lokasi-foto'),
        );
        await tester.ensureVisible(tombolPeriksa);
        await tester.tap(tombolPeriksa);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Layanan belum dikonfigurasi'), findsOneWidget);
        expect(pemeriksa.bytesTerakhir, orderedEquals(bytesSlot1));

        // 2. Klik Coba lagi -> Pemeriksaan gagal (HTTP 403)
        final tombolCoba = find.byKey(const ValueKey('coba-lagi-lokasi-foto'));
        await tester.ensureVisible(tombolCoba);
        await tester.tap(tombolCoba);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Pemeriksaan gagal'), findsOneWidget);
        expect(find.text('HTTP 403'), findsOneWidget);

        // 3. Klik Coba lagi -> Terindikasi cocok (Gedung Sate)
        await tester.ensureVisible(tombolCoba);
        await tester.tap(tombolCoba);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Terindikasi cocok'), findsOneWidget);
        expect(find.textContaining('Gedung Sate'), findsWidgets);

        // 4. Simpan Keputusan Admin = Sesuai tanpa Kesimpulan
        final dropdown = find.byType(DropdownButtonFormField<HasilVerifikasi>);
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Sesuai').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final simpan = find.text('Simpan Keputusan');
        await tester.ensureVisible(simpan);
        await tester.runAsync(() async {
          await tester.tap(simpan);
          await tester.pump();
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Jadwalkan Pengangkutan').evaluate().isNotEmpty) {
              break;
            }
          }
        });
        expect(find.text('Jadwalkan Pengangkutan'), findsOneWidget);
      },
    );

    testWidgets(
      'Hasil pemeriksaan foto: kegagalan pemrosesan tampil jelas dengan Coba bandingkan lagi, dan Keputusan Admin tetap dapat disimpan ke SQLite',
      (tester) async {
        final waktu = DateTime.utc(2026, 12, 3, 5, 0);
        late final LaporanSampah laporan;

        await tester.runAsync(() async {
          laporan = await database.tambahLaporan(
            LaporanSampah(
              idWarga: 1,
              idKategori: idKategori,
              deskripsiLaporan: 'Uji kegagalan perbandingan foto.',
              deskripsiLokasi: 'Jl. Braga No. 58',
              kecamatan: 'Sumur Bandung',
              latitude: -6.917474,
              longitude: 107.609810,
              alamatPeta: 'Jl. Braga No. 58, Sumur Bandung, Kota Bandung',
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktu,
              dibuatAtUtc: waktu,
              kunciKirim: 'uji-banding-foto-galat-1',
            ),
            idJenisSampah: [idJenis],
            foto: [
              FotoLaporan.baru(
                namaBerkas: 'slot1.jpg',
                bytes: _buatJpg(seed: 41),
                metadata: MetadataPengambilan.kamera(slot: 1, diambilAtUtc: waktu),
              ),
              FotoLaporan.baru(
                namaBerkas: 'slot2.jpg',
                bytes: _buatJpg(seed: 42),
                metadata: MetadataPengambilan.kamera(slot: 2, diambilAtUtc: waktu),
              ),
              FotoLaporan.baru(
                namaBerkas: 'slot3.jpg',
                bytes: _buatJpg(seed: 43),
                metadata: MetadataPengambilan.kamera(slot: 3, diambilAtUtc: waktu),
              ),
            ],
          );
        });

        var percobaanBanding = 0;
        Future<List<PasanganFoto>> pembandingUji(List<FotoLaporan> daftar) async {
          percobaanBanding++;
          if (percobaanBanding == 1) {
            throw const FormatException(
              'Worker pemrosesan gambar gagal membaca salah satu foto.',
            );
          }
          return PemeriksaanFoto.bandingkan(daftar);
        }

        final pemeriksaGagal = _PemeriksaAntrean([
          (sidik) => HasilPemeriksaanLokasiFoto(
            status: StatusKecocokanLokasiFoto.gagalMemeriksa,
            ringkasan: 'Pemeriksaan Google Cloud Vision gagal (HTTP 502).',
            alasan: 'Proxy mengembalikan galat layanan.',
            sidik: sidik,
            diperiksaAtUtc: DateTime.utc(2026, 12, 3, 5, 1),
            sumberAnalisis: 'Google Cloud Vision API',
            kodeStatusHttp: 502,
          ),
        ]);

        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1366, 900);
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PemeriksaanAdmin(
                    akun: admin,
                    idLaporan: laporan.idLaporan!,
                    onBerubah: () {},
                    pemeriksaLokasiFoto: pemeriksaGagal,
                    pembandingFoto: pembandingUji,
                  ),
                ),
              ),
            ),
          );
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Perbandingan foto gagal diproses').evaluate().isNotEmpty) {
              break;
            }
          }
        });

        // Kegagalan tidak lagi ditelan menjadi "Perbandingan foto tidak tersedia."
        expect(find.text('Perbandingan foto gagal diproses'), findsOneWidget);
        expect(find.textContaining('Worker pemrosesan gambar gagal'), findsOneWidget);
        expect(find.text('Perbandingan foto tidak tersedia.'), findsNothing);

        // Klik Coba bandingkan lagi -> berhasil menampilkan 3 pasangan SHA-256 / dHash
        final tombolUlangBanding = find.byKey(
          const ValueKey('coba-lagi-banding-foto'),
        );
        await tester.ensureVisible(tombolUlangBanding);
        await tester.runAsync(() async {
          await tester.tap(tombolUlangBanding);
          await tester.pump();
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.textContaining('Foto 1 dan 2').evaluate().isNotEmpty) {
              break;
            }
          }
        });
        expect(find.textContaining('Foto 1 dan 2'), findsOneWidget);
        expect(find.textContaining('Foto 2 dan 3'), findsOneWidget);
        expect(percobaanBanding, 2);

        // Meski Pemeriksaan Lokasi Foto gagal, Keputusan Admin tetap bisa disimpan ke SQLite
        final tombolPeriksa = find.byKey(
          const ValueKey('tombol-periksa-lokasi-foto'),
        );
        await tester.ensureVisible(tombolPeriksa);
        await tester.tap(tombolPeriksa);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Pemeriksaan gagal'), findsOneWidget);

        final dropdown = find.byType(DropdownButtonFormField<HasilVerifikasi>);
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Sesuai').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final simpan = find.text('Simpan Keputusan');
        await tester.ensureVisible(simpan);
        await tester.runAsync(() async {
          await tester.tap(simpan);
          await tester.pump();
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Jadwalkan Pengangkutan').evaluate().isNotEmpty) {
              break;
            }
          }
        });
        expect(find.text('Jadwalkan Pengangkutan'), findsOneWidget);

        // Verifikasi benar-benar tersimpan di SQLite
        late final BahanPemeriksaan? bahanTersimpan;
        await tester.runAsync(() async {
          bahanTersimpan = await database.ambilBahanPemeriksaan(
            idAdmin: admin.id,
            idLaporan: laporan.idLaporan!,
          );
        });
        expect(
          bahanTersimpan?.laporan.statusPenanganan,
          StatusPenanganan.diterima,
        );
      },
    );
  });
}
