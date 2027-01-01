import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/petugas_penugasan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/kamera_foto.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penugasan_petugas_api.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _buatJpegUji(int r, int g, int b) {
  final gambar = img.Image(width: 64, height: 64);
  img.fill(gambar, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 85));
}

Map<String, Object?> _penugasanSedangDitanganiJson({
  int jadwalId = 12,
  String kode = 'GUB-000018',
  double targetLat = -6.917474,
  double targetLon = 107.609810,
  String status = 'Sedang ditangani',
  String? statusValidasiAfter,
  double? akurasiAfter,
  double? jarakAfter,
}) {
  return {
    'id': jadwalId,
    'jadwal_id': jadwalId,
    'laporan_id': 18,
    'kode_laporan': kode,
    'status': status,
    'status_laporan': status,
    'mulai_utc': '2026-12-29T02:00:00Z',
    'selesai_utc': '2026-12-29T04:00:00Z',
    'catatan': 'Uji akurasi lokasi foto after',
    'peran_saya': 'Koordinator',
    'peran_operasional': 'petugas_angkut',
    'peran_operasional_label': 'Petugas Angkut',
    'koordinator': {'user_id': 8, 'name': 'Petugas Angkut 2 GUB'},
    'lokasi_penugasan': {
      'kecamatan': 'Sumur Bandung',
      'alamat': 'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung',
      'patokan': 'Depan taman Braga',
      'latitude': targetLat,
      'longitude': targetLon,
    },
    'anggota': [
      {
        'user_id': 7,
        'name': 'Driver Cadangan GUB',
        'peran_operasional': 'driver',
        'peran_operasional_label': 'Driver',
        'peran_tugas': 'Anggota',
        'is_koordinator': false,
      },
      {
        'user_id': 8,
        'name': 'Petugas Angkut 2 GUB',
        'peran_operasional': 'petugas_angkut',
        'peran_operasional_label': 'Petugas Angkut',
        'peran_tugas': 'Koordinator',
        'is_koordinator': true,
      },
    ],
    'laporan': {
      'id': 18,
      'kode_laporan': kode,
      'deskripsi': 'Uji lokasi foto after petugas',
    },
    'foto_awal': const <Object>[],
    if (statusValidasiAfter != null)
      'penyelesaian': {
        'status_validasi': statusValidasiAfter,
        if (status == 'Selesai') 'selesai_pada_utc': '2026-12-29T02:30:00Z',
        'waktu_pengambilan_utc': '2026-12-29T02:29:15Z',
        'latitude': -6.917480,
        'longitude': 107.609815,
        'akurasi_meter': akurasiAfter ?? 12.0,
        'jarak_meter': jarakAfter ?? 0.9,
        'catatan_penyelesaian': 'Bersih tuntas.',
        'foto_after': {
          'id': 21,
          'status_validasi': statusValidasiAfter,
          'url': 'http://127.0.0.1:8015/api/petugas/penugasan/$jadwalId/foto-after',
        },
      },
  };
}

class _PemantauPosisiKontrol
    implements LayananPosisiPengambilan, PemantauPosisiPengambilan {
  _PemantauPosisiKontrol({this.hasilCari});

  final List<StreamController<LokasiPengambilan>> controllers = [];
  int jumlahPanggilPantau = 0;
  int jumlahPanggilCari = 0;
  LokasiPengambilan Function()? hasilCari;

  StreamController<LokasiPengambilan> get aktif => controllers.last;

  void kirim(LokasiPengambilan lokasi) {
    if (controllers.isEmpty || aktif.isClosed) return;
    aktif.add(lokasi);
  }

  Future<void> tutupSemua() async {
    for (final c in controllers) {
      if (!c.isClosed) {
        await c.close();
      }
    }
  }

  @override
  Stream<LokasiPengambilan> pantau() {
    jumlahPanggilPantau++;
    final controller = StreamController<LokasiPengambilan>.broadcast();
    controllers.add(controller);
    return controller.stream;
  }

  @override
  Future<LokasiPengambilan> cari() async {
    jumlahPanggilCari++;
    if (hasilCari != null) return hasilCari!();
    return (posisi: null, alasan: AlasanPosisiGagal.tidakTersedia);
  }
}

void main() {
  final jpegUji = _buatJpegUji(40, 165, 95);
  const targetLat = -6.917474;
  const targetLon = 107.609810;

  Future<void> tungguIsolateFoto(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  Finder detailScrollable() => find
      .descendant(
        of: find.byType(HalamanDetailPenugasanPetugasApi),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<void> gulirKe(
    WidgetTester tester,
    Finder target, {
    double arah = 220,
  }) async {
    if (target.evaluate().isEmpty) {
      try {
        await tester.scrollUntilVisible(
          target,
          arah,
          scrollable: detailScrollable(),
        );
      } on StateError {
        await tester.scrollUntilVisible(
          target,
          -arah,
          scrollable: detailScrollable(),
        );
      }
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Alur akurasi turun dari 30 m ke 12 m: panel kamera memantau sejak dibuka, menampilkan Menunggu lokasi lebih akurat, memakai bacaan terbaru 12 m saat jepret, dan mengirim via Kirim Bukti Foto After (auto-VALID)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var statusServer = 'Sedang ditangani';
      String? statusValidasiServer;
      final recordedBodies = <String>[];
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/12' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': _penugasanSedangDitanganiJson(
                status: statusServer,
                statusValidasiAfter: statusValidasiServer,
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/12/selesai' &&
            req.method == 'POST') {
          recordedBodies.add(latin1.decode(req.bodyBytes));
          statusServer = 'Selesai';
          statusValidasiServer = 'VALID';
          return http.Response(
            jsonEncode({'message': 'Selesai dan VALID.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/12/foto-after') {
          return http.Response.bytes(
            jpegUji,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final pemantau = _PemantauPosisiKontrol();
      addTearDown(pemantau.tutupSemua);

      var waktuSekarang = DateTime.utc(2026, 12, 29, 2, 20, 0);
      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      addTearDown(cubit.close);

      final akun = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Angkut 2 GUB',
        email: 'angkut2@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-after-1',
      );
      SesiAkun.aktifkan(akun);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akun,
              jadwalId: 12,
              layananPosisi: pemantau,
              sekarangUtc: () => waktuSekarang,
              batasWaktuAkurasiLokasi: const Duration(seconds: 20),
              pembukaKamera: (ctx) => Navigator.of(ctx).push<HasilKamera>(
                MaterialPageRoute(
                  builder: (_) => HalamanKameraFoto(
                    slot: 1,
                    layananPosisi: pemantau,
                    judulKhusus: 'Foto After · GUB-000018',
                    awalanNamaBerkas: 'gub_after',
                    batasAkurasiMaksMeter:
                        HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter,
                    batasRadiusMeter:
                        HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter,
                    latitudeTarget: targetLat,
                    longitudeTarget: targetLon,
                    batasWaktuAkurasi: const Duration(seconds: 20),
                    sekarangUtc: () => waktuSekarang,
                    pengambilFotoUji: () async => jpegUji,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await gulirKe(tester, find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(pemantau.jumlahPanggilPantau, 1);
      expect(find.byKey(const ValueKey('status-lokasi-kamera-after')), findsOneWidget);

      // 1) Bacaan awal 30 m -> tampil sebelum foto diambil
      pemantau.kirim((
        posisi: PosisiPengambilan(
          latitude: -6.917490,
          longitude: 107.609830,
          akurasiMeter: 30.0,
          waktuUtc: waktuSekarang,
        ),
        alasan: null,
      ));
      await tester.pump();

      expect(find.text('Menunggu lokasi lebih akurat'), findsOneWidget);
      expect(find.textContaining('±30,0 m'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-coba-lagi-lokasi-kamera')), findsOneWidget);

      // 2) Akurasi membaik dari 30 m ke 12 m
      waktuSekarang = waktuSekarang.add(const Duration(seconds: 4));
      pemantau.kirim((
        posisi: PosisiPengambilan(
          latitude: -6.917480,
          longitude: 107.609815,
          akurasiMeter: 12.0,
          waktuUtc: waktuSekarang,
        ),
        alasan: null,
      ));
      await tester.pump();

      expect(find.text('Lokasi akurat siap dicatat'), findsOneWidget);
      expect(find.textContaining('±12,0 m'), findsOneWidget);

      // 3) Jepret -> memakai bacaan terbaru 12 m dan mengirim via Kirim Bukti Foto After
      waktuSekarang = waktuSekarang.add(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('tombol-jepret-kamera')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      await gulirKe(tester, find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(find.text('Kirim Bukti Foto After'), findsOneWidget);
      expect(find.textContaining('±12,0 m'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      await tester.pumpAndSettle();

      expect(recordedBodies, hasLength(1));
      expect(recordedBodies.single, contains('-6.91748'));
      expect(recordedBodies.single, contains('107.609815'));
      expect(recordedBodies.single, contains('12'));
      await gulirKe(
        tester,
        find.byKey(const ValueKey('badge-after-valid')),
        arah: -220,
      );
      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
    },
  );

  testWidgets(
    'Alur izin lokasi ditolak: Coba Lagi hanya memperbarui kesiapan kamera, foto lama tanpa lokasi tetap tidak bisa dikirim sampai Ambil Ulang foto baru',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var statusServer = 'Sedang ditangani';
      String? statusValidasiServer;
      final recordedBodies = <String>[];
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/12' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': _penugasanSedangDitanganiJson(
                status: statusServer,
                statusValidasiAfter: statusValidasiServer,
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/12/selesai' &&
            req.method == 'POST') {
          recordedBodies.add(latin1.decode(req.bodyBytes));
          statusServer = 'Selesai';
          statusValidasiServer = 'VALID';
          return http.Response(
            jsonEncode({'message': 'Selesai dan VALID.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/12/foto-after') {
          return http.Response.bytes(
            jpegUji,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final pemantau = _PemantauPosisiKontrol();
      addTearDown(pemantau.tutupSemua);

      var waktuSekarang = DateTime.utc(2026, 12, 29, 2, 30, 0);
      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      addTearDown(cubit.close);

      final akun = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Angkut 2 GUB',
        email: 'angkut2@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-after-3',
      );
      SesiAkun.aktifkan(akun);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akun,
              jadwalId: 12,
              layananPosisi: pemantau,
              sekarangUtc: () => waktuSekarang,
              pembukaKamera: (ctx) => Navigator.of(ctx).push<HasilKamera>(
                MaterialPageRoute(
                  builder: (_) => HalamanKameraFoto(
                    slot: 1,
                    layananPosisi: pemantau,
                    judulKhusus: 'Foto After · GUB-000018',
                    awalanNamaBerkas: 'gub_after',
                    batasAkurasiMaksMeter:
                        HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter,
                    batasRadiusMeter:
                        HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter,
                    latitudeTarget: targetLat,
                    longitudeTarget: targetLon,
                    sekarangUtc: () => waktuSekarang,
                    pengambilFotoUji: () async => jpegUji,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await gulirKe(tester, find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      pemantau.kirim((posisi: null, alasan: AlasanPosisiGagal.izinDitolak));
      await tester.pump();

      expect(find.text('Izin lokasi ditolak'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-coba-lagi-lokasi-kamera')), findsOneWidget);

      // Foto lama diambil saat izin ditolak -> tombol Kirim Bukti Foto After NONAKTIF
      await tester.tap(find.byKey(const ValueKey('tombol-jepret-kamera')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      await gulirKe(tester, find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(find.byKey(const ValueKey('galat-lokasi-after')), findsOneWidget);
      expect(find.textContaining('Izin lokasi ditolak'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('tombol-kirim-selesai-api')),
            )
            .onPressed,
        isNull,
      );

      // Coba Lagi -> hanya memperbarui status kesiapan kamera, foto lama tetap nonaktif!
      await gulirKe(tester, find.byKey(const ValueKey('tombol-coba-lokasi-after')));
      await tester.tap(find.byKey(const ValueKey('tombol-coba-lokasi-after')));
      await tester.pump();

      pemantau.kirim((
        posisi: PosisiPengambilan(
          latitude: -6.917480,
          longitude: 107.609815,
          akurasiMeter: 11.5,
          waktuUtc: waktuSekarang.add(const Duration(seconds: 3)),
        ),
        alasan: null,
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('status-kesiapan-lokasi-after')), findsOneWidget);
      expect(find.byKey(const ValueKey('galat-lokasi-after')), findsOneWidget);
      await gulirKe(tester, find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('tombol-kirim-selesai-api')),
            )
            .onPressed,
        isNull,
      );
      expect(recordedBodies, isEmpty);

      // Ambil Ulang foto baru dengan lokasi valid -> bisa dikirim!
      waktuSekarang = waktuSekarang.add(const Duration(seconds: 15));
      await gulirKe(tester, find.byKey(const ValueKey('tombol-ambil-ulang-after')));
      await tester.tap(find.byKey(const ValueKey('tombol-ambil-ulang-after')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      pemantau.kirim((
        posisi: PosisiPengambilan(
          latitude: -6.917476,
          longitude: 107.609812,
          akurasiMeter: 11.5,
          waktuUtc: waktuSekarang,
        ),
        alasan: null,
      ));
      await tester.pump();

      waktuSekarang = waktuSekarang.add(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('tombol-jepret-kamera')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      await gulirKe(tester, find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('tombol-kirim-selesai-api')),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      await tester.pumpAndSettle();

      expect(recordedBodies, hasLength(1));
      expect(recordedBodies.single, contains('2026-12-29T02:30:16Z'));
    },
  );

  testWidgets(
    'Posisi kedaluwarsa meminta pembacaan baru saat jepret dan perkiraan di luar area tetap dapat dikirim agar Laravel menentukan 422 errors.latitude',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var jumlahPost = 0;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/12' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': _penugasanSedangDitanganiJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/12/selesai' &&
            req.method == 'POST') {
          jumlahPost++;
          return http.Response(
            jsonEncode({
              'message': 'Lokasi foto after berada di luar area penanganan.',
              'errors': {
                'latitude': [
                  'Perkiraan lokasi foto (45,6 m) berada di luar area penanganan.',
                ],
              },
            }),
            422,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      var waktuSekarang = DateTime.utc(2026, 12, 29, 2, 35, 0);
      final pemantau = _PemantauPosisiKontrol(
        hasilCari: () => (
          posisi: PosisiPengambilan(
            latitude: targetLat + 0.00041,
            longitude: targetLon,
            akurasiMeter: 10.0,
            waktuUtc: waktuSekarang,
          ),
          alasan: null,
        ),
      );
      addTearDown(pemantau.tutupSemua);

      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      addTearDown(cubit.close);

      final akun = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Angkut 2 GUB',
        email: 'angkut2@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-after-4',
      );
      SesiAkun.aktifkan(akun);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akun,
              jadwalId: 12,
              layananPosisi: pemantau,
              sekarangUtc: () => waktuSekarang,
              pembukaKamera: (ctx) => Navigator.of(ctx).push<HasilKamera>(
                MaterialPageRoute(
                  builder: (_) => HalamanKameraFoto(
                    slot: 1,
                    layananPosisi: pemantau,
                    judulKhusus: 'Foto After · GUB-000018',
                    awalanNamaBerkas: 'gub_after',
                    batasAkurasiMaksMeter:
                        HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter,
                    batasRadiusMeter:
                        HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter,
                    latitudeTarget: targetLat,
                    longitudeTarget: targetLon,
                    batasKesegaranPosisi: const Duration(seconds: 30),
                    sekarangUtc: () => waktuSekarang,
                    pengambilFotoUji: () async => jpegUji,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await gulirKe(tester, find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      pemantau.kirim((
        posisi: PosisiPengambilan(
          latitude: targetLat,
          longitude: targetLon,
          akurasiMeter: 9.0,
          waktuUtc: waktuSekarang,
        ),
        alasan: null,
      ));
      await tester.pump();

      // Majukan jam 45 detik (> 30 detik) lalu jepret -> wajib memanggil cari() baru!
      waktuSekarang = waktuSekarang.add(const Duration(seconds: 45));
      await tester.tap(find.byKey(const ValueKey('tombol-jepret-kamera')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      expect(pemantau.jumlahPanggilCari, 1);

      // Jarak ~45 m ditampilkan sebagai informasi, tombol tetap AKTIF agar Laravel yang menentukan 422
      await gulirKe(tester, find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(find.byKey(const ValueKey('info-lokasi-after')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('tombol-kirim-selesai-api')),
            )
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      await tester.pumpAndSettle();

      expect(jumlahPost, 1);
      await gulirKe(
        tester,
        find.byKey(const ValueKey('galat-selesai-422-api')),
        arah: -220,
      );
      expect(
        find.textContaining('berada di luar area penanganan'),
        findsWidgets,
      );
    },
  );
}
