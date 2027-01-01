import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/pemeriksaan_lokasi_foto.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_pemeriksaan_lokasi_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

Uint8List _buatPngUji(int r, int g, int b) {
  final gambar = img.Image(width: 24, height: 24);
  for (var y = 0; y < 24; y++) {
    for (var x = 0; x < 24; x++) {
      gambar.setPixelRgb(x, y, (r + x * 4) % 256, (g + y * 4) % 256, b);
    }
  }
  return Uint8List.fromList(img.encodePng(gambar));
}

SidikPemeriksaanLokasiFoto _sidikUji() => SidikPemeriksaanLokasiFoto(
  idLaporan: 15,
  hashFotoJarakJauh: 'a' * 64,
  latitudePin: -6.917474,
  longitudePin: 107.609810,
  kecamatanPin: 'Sumur Bandung',
  alamatPetaPin: 'Braga, Kec. Sumur Bandung, Kota Bandung',
);

Map<String, Object?> _detailAdminJson({required String kode}) => {
  'data': {
    'id': 15,
    'kode_laporan': kode,
    'status': 'Baru',
    'versi': 1,
    'kategori_id': 1,
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'deskripsi': 'Tumpukan sampah di pinggir jalan Braga untuk uji Vision API.',
    'kecamatan': 'Sumur Bandung',
    'alamat': 'Braga, Kec. Sumur Bandung, Kota Bandung',
    'patokan': 'Depan persimpangan Braga',
    'latitude': -6.917474,
    'longitude': 107.609810,
    'metode_lokasi': 'peta',
    'waktu_konfirmasi_lokasi_utc': '2026-12-23T13:15:00Z',
    'dibuat_pada_utc': '2026-12-23T13:15:00Z',
    'warga': {'id': 3, 'name': 'Warga Demo GUB'},
    'jenis_sampah': [
      {'id': 1, 'nama': 'Sisa makanan'},
    ],
    'foto': [
      {
        'slot': 1,
        'nama_berkas': 'slot1.png',
        'mime_type': 'image/png',
        'url': 'https://gub.sikc.my.id/api/admin/laporan/$kode/foto/1',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 2,
        'nama_berkas': 'slot2.png',
        'mime_type': 'image/png',
        'url': 'https://gub.sikc.my.id/api/admin/laporan/$kode/foto/2',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 3,
        'nama_berkas': 'slot3.png',
        'mime_type': 'image/png',
        'url': 'https://gub.sikc.my.id/api/admin/laporan/$kode/foto/3',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
    ],
  },
};

void main() {
  tearDown(() {
    SesiAkun.keluar();
    RiwayatSesiPemeriksaanLokasiFoto.bersihkan();
  });

  test(
    'GubApiService.analisisLokasiFotoAdmin mengirim POST kosong dengan Bearer token ke endpoint Laravel dan menampilkan hasil Vision parsial saat Places belum dikonfigurasi',
    () async {
      http.Request? requestTerkirim;
      final api = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient((req) async {
          requestTerkirim = req;
          return http.Response(
            jsonEncode({
              'provider': 'Google Cloud Vision API',
              'atribusiGeocoding': null,
              'catatanPencarianLokasi':
                  'GOOGLE_MAPS_BACKEND_API_KEY belum disetel untuk Google Places API (New).',
              'landmarks': [
                {
                  'nama': 'Gedung Merdeka',
                  'skor': 0.91,
                  'latitude': -6.921088,
                  'longitude': 107.609585,
                },
              ],
              'teksPenuh': 'JL. BRAGA\nKOTA BANDUNG',
              'barisTeks': ['JL. BRAGA', 'KOTA BANDUNG'],
              'geocoding': {'JL. BRAGA': <Object?>[]},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final hasil = await api.analisisLokasiFotoAdmin(
        token: 'tok-admin-vps',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
        diperiksaAtUtc: DateTime.utc(2026, 12, 29, 10, 0),
      );

      expect(requestTerkirim, isNotNull);
      expect(requestTerkirim!.method, 'POST');
      expect(
        requestTerkirim!.url.toString(),
        'https://gub.sikc.my.id/api/admin/laporan/GUB-000015/analisis-lokasi-foto',
      );
      expect(
        requestTerkirim!.headers['Authorization'],
        'Bearer tok-admin-vps',
      );
      expect(requestTerkirim!.headers['Accept'], 'application/json');
      expect(requestTerkirim!.bodyBytes, isEmpty);

      // Hasil Vision tetap terpakai (Gedung Merdeka ~402 m dari pin -> Terindikasi cocok)
      // dan catatan parsial Places tetap tampil.
      expect(hasil.status, StatusKecocokanLokasiFoto.terindikasiCocok);
      expect(hasil.sumberAnalisis, 'Google Cloud Vision API');
      expect(hasil.atribusiGeocoding, isNull);
      expect(
        hasil.catatanPencarianLokasi,
        contains('GOOGLE_MAPS_BACKEND_API_KEY belum disetel'),
      );
      expect(hasil.teksMentahOcr, contains('JL. BRAGA'));
    },
  );

  test(
    'GubApiService.analisisLokasiFotoAdmin menangani 401, 403, 404, 503 (LAYANAN_BELUM_DIKONFIGURASI), dan 502 sesuai kontrak',
    () async {
      // 401 -> melempar ApiException unauthenticated
      final api401 = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'kode': 'UNAUTHENTICATED',
              'statusHttp': 401,
              'pesan': 'Token tidak valid.',
            }),
            401,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      await expectLater(
        () => api401.analisisLokasiFotoAdmin(
          token: 'tok-expired',
          kodeLaporan: 'GUB-000015',
          sidik: _sidikUji(),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.isUnauthenticated, '401', isTrue),
        ),
      );

      // 403 -> gagalMemeriksa + kodeStatusHttp 403
      final api403 = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'kode': 'FORBIDDEN',
              'statusHttp': 403,
              'pesan': 'Hanya admin yang diizinkan.',
            }),
            403,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final res403 = await api403.analisisLokasiFotoAdmin(
        token: 'tok-warga',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
      );
      expect(res403.status, StatusKecocokanLokasiFoto.gagalMemeriksa);
      expect(res403.kodeStatusHttp, 403);
      expect(res403.alasan, 'Hanya admin yang diizinkan.');

      // 404 -> gagalMemeriksa + kodeStatusHttp 404
      final api404 = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'kode': 'FOTO_SLOT_1_TIDAK_DITEMUKAN',
              'statusHttp': 404,
              'pesan': 'Foto slot 1 tidak ditemukan di penyimpanan privat.',
            }),
            404,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final res404 = await api404.analisisLokasiFotoAdmin(
        token: 'tok-admin',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
      );
      expect(res404.status, StatusKecocokanLokasiFoto.gagalMemeriksa);
      expect(res404.kodeStatusHttp, 404);
      expect(res404.alasan, contains('penyimpanan privat'));

      // 503 LAYANAN_BELUM_DIKONFIGURASI -> layananBelumDikonfigurasi
      final api503 = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'kode': 'LAYANAN_BELUM_DIKONFIGURASI',
              'statusHttp': 503,
              'pesan': 'GOOGLE_CLOUD_VISION_API_KEY belum disetel di server.',
            }),
            503,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final res503 = await api503.analisisLokasiFotoAdmin(
        token: 'tok-admin',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
      );
      expect(
        res503.status,
        StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
      );
      expect(res503.kodeStatusHttp, 503);

      // 502 -> gagalMemeriksa membawa statusHttp upstream & menyensor kunci API
      final api502 = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'kode': 'GALAT_VISION_API',
              'statusHttp': 502,
              'pesan':
                  'Vision gagal dengan kunci AIzaSyDummyKey1234567890 pada server.',
            }),
            502,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final res502 = await api502.analisisLokasiFotoAdmin(
        token: 'tok-admin',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
      );
      expect(res502.status, StatusKecocokanLokasiFoto.gagalMemeriksa);
      expect(res502.kodeStatusHttp, 502);
      expect(res502.alasan, isNot(contains('AIzaSyDummyKey')));
      expect(res502.alasan, contains('[REDACTED]'));

      // Cubit 401 -> sesiDitolak = true & kembalikan null (memicu tanganiSesiBerakhir)
      final cubit401 = AdminLaporanCubit(apiService: api401);
      final hasilCubit401 = await cubit401.analisisLokasiFoto(
        token: 'tok-expired',
        kodeLaporan: 'GUB-000015',
        sidik: _sidikUji(),
      );
      expect(hasilCubit401, isNull);
      expect(cubit401.state.sesiDitolak, isTrue);
      expect(cubit401.state.statusCodeDetail, 401);
      await cubit401.close();
    },
  );

  testWidgets(
    'UI PemeriksaanAdmin mode API memanggil endpoint Laravel meski GUB_FOTO_LOKASI_PROXY_URL kosong dan menampilkan hasil parsial Vision + catatan Places',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-live-7e',
      );
      SesiAkun.aktifkan(akun);

      final png1 = _buatPngUji(10, 80, 150);
      final png2 = _buatPngUji(150, 30, 80);
      final png3 = _buatPngUji(60, 190, 40);
      http.Request? requestVision;

      final api = GubApiService(
        baseUrl: 'https://gub.sikc.my.id',
        client: MockClient((req) async {
          if (req.method == 'GET' && req.url.path == '/api/admin/laporan/GUB-000015') {
            return http.Response(
              jsonEncode(_detailAdminJson(kode: 'GUB-000015')),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/foto/1')) {
            return http.Response.bytes(
              png1,
              200,
              headers: {'content-type': 'image/png'},
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/foto/2')) {
            return http.Response.bytes(
              png2,
              200,
              headers: {'content-type': 'image/png'},
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/foto/3')) {
            return http.Response.bytes(
              png3,
              200,
              headers: {'content-type': 'image/png'},
            );
          }
          if (req.method == 'POST' &&
              req.url.path ==
                  '/api/admin/laporan/GUB-000015/analisis-lokasi-foto') {
            requestVision = req;
            return http.Response(
              jsonEncode({
                'provider': 'Google Cloud Vision API',
                'atribusiGeocoding': null,
                'catatanPencarianLokasi':
                    'Places belum aktif di server; hasil Vision tetap ditampilkan.',
                'landmarks': [
                  {
                    'nama': 'Gedung Merdeka',
                    'skor': 0.88,
                    'latitude': -6.921088,
                    'longitude': 107.609585,
                  },
                ],
                'teksPenuh': 'JL. BRAGA',
                'barisTeks': ['JL. BRAGA'],
                'geocoding': {'JL. BRAGA': <Object?>[]},
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('Not found: ${req.url}', 404);
        }),
      );

      final adminCubit = AdminLaporanCubit(apiService: api);
      await tester.pumpWidget(
        BlocProvider<AdminLaporanCubit>.value(
          value: adminCubit,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PemeriksaanAdmin(
                  akun: akun,
                  idLaporan: 15,
                  kodeLaporan: 'GUB-000015',
                  onBerubah: () {},
                  pembandingFoto: (_) async => const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tombol = find.byKey(const ValueKey('tombol-periksa-lokasi-foto'));
      expect(tombol, findsOneWidget);
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();

      expect(requestVision, isNotNull);
      expect(
        requestVision!.url.toString(),
        'https://gub.sikc.my.id/api/admin/laporan/GUB-000015/analisis-lokasi-foto',
      );
      expect(
        requestVision!.headers['Authorization'],
        'Bearer tok-admin-live-7e',
      );
      expect(requestVision!.bodyBytes, isEmpty);

      expect(find.text('Hasil analisis visual & pencocokan'), findsOneWidget);
      expect(find.text('Terindikasi cocok'), findsOneWidget);
      expect(find.textContaining('Gedung Merdeka'), findsWidgets);
      expect(
        find.textContaining('Places belum aktif di server'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await adminCubit.close();
    },
  );
}
