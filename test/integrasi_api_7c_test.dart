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
import 'package:tubes_glowupbandung_707012400107/pages/penugasan_petugas_api.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _buatJpegUji(int r, int g, int b) {
  final gambar = img.Image(width: 64, height: 64);
  img.fill(gambar, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 85));
}

Map<String, Object?> _penugasan7cJson({
  int jadwalId = 9,
  String kode = 'GUB-000015',
  String status = 'Dijadwalkan',
  String peranSaya = 'Koordinator',
  String peranOperasional = 'petugas_angkut',
  String peranOperasionalLabel = 'Petugas Angkut',
  bool sertakanAfter = false,
  String? catatanPenyelesaian,
}) {
  return {
    'id': jadwalId,
    'jadwal_id': jadwalId,
    'laporan_id': 15,
    'kode_laporan': kode,
    'status': status,
    'status_laporan': status,
    'mulai_utc': '2026-12-24T02:00:00Z',
    'selesai_utc': '2026-12-24T04:00:00Z',
    'catatan': 'Uji Tahap 7C',
    'peran_saya': peranSaya,
    'peran_operasional': peranOperasional,
    'peran_operasional_label': peranOperasionalLabel,
    'koordinator': {'user_id': 8, 'name': 'Petugas Angkut 2 GUB'},
    'lokasi_penugasan': {
      'kecamatan': 'Sumur Bandung',
      'alamat': 'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung',
      'patokan': 'Uji 7C depan taman',
      'latitude': -6.917474,
      'longitude': 107.609810,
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
      'id': 15,
      'kode_laporan': kode,
      'deskripsi': 'Uji penyelesaian 7C',
    },
    'foto_awal': const <Object>[],
    if (sertakanAfter)
      'penyelesaian': {
        'status_validasi': 'VALID',
        'selesai_pada_utc': '2026-12-24T02:30:00Z',
        'waktu_pengambilan_utc': '2026-12-24T02:29:15Z',
        'latitude': -6.917480,
        'longitude': 107.609815,
        'akurasi_meter': 6.4,
        'jarak_meter': 4.2,
        'catatan_penyelesaian': catatanPenyelesaian ?? 'Area sudah bersih tuntas.',
        'foto_after': {
          'url': 'http://127.0.0.1:8015/api/petugas/penugasan/$jadwalId/foto-after',
        },
      },
  };
}

class _LayananPosisiPalsu implements LayananPosisiPengambilan {
  _LayananPosisiPalsu(this.hasilBerikutnya);

  LokasiPengambilan Function() hasilBerikutnya;

  @override
  Future<LokasiPengambilan> cari() async => hasilBerikutnya();
}

void main() {
  final jpegA = _buatJpegUji(40, 180, 90);
  final jpegB = _buatJpegUji(30, 120, 210);

  testWidgets(
    'Tahap 7C: Anggota tidak melihat tombol Mulai/Selesaikan, namun dapat melihat status Selesai, badge VALID, dan foto after privat',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var statusServer = 'Dijadwalkan';
      final fotoAfterAuthHeaders = <String?>[];
      final fotoAfterUrls = <String>[];

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/9' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': _penugasan7cJson(
                status: statusServer,
                peranSaya: 'Anggota',
                peranOperasional: 'driver',
                peranOperasionalLabel: 'Driver',
                sertakanAfter: statusServer == 'Selesai',
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/9/foto-after') {
          fotoAfterAuthHeaders.add(req.headers['Authorization']);
          fotoAfterUrls.add(req.url.toString());
          return http.Response.bytes(
            jpegA,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      final akunAnggota = AkunAktif.dariApi(
        id: 7,
        nama: 'Driver Cadangan GUB',
        email: 'driver@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-anggota-7c',
      );
      SesiAkun.aktifkan(akunAnggota);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akunAnggota,
              jadwalId: 9,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tombol-mulai-penanganan-api')), findsNothing);
      expect(find.byKey(const ValueKey('tombol-buka-kamera-after')), findsNothing);
      expect(find.textContaining('Hanya Koordinator'), findsOneWidget);

      // Saat jadwal sudah Selesai, Anggota dapat melihat Selesai, badge VALID, dan foto after privat
      statusServer = 'Selesai';
      await cubit.muatDetail(
        token: 'tok-anggota-7c',
        jadwalId: 9,
        currentUserId: 7,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
      expect(find.byKey(const ValueKey('foto-after-tersimpan-api')), findsOneWidget);
      expect(fotoAfterAuthHeaders, ['Bearer tok-anggota-7c']);
      expect(fotoAfterUrls.single, isNot(contains('tok-anggota-7c')));

      await cubit.close();
    },
  );

  testWidgets(
    'Tahap 7C (360px): Koordinator Mulai Penanganan, izin lokasi ditolak/belum siap menampilkan tindakan pemulihan, 422 tampil di dekat pratinjau, Ambil Ulang ganti Idempotency-Key, timeout cek server lalu retry dengan kunci sama, dan hasil Selesai + VALID + foto after tetap tampil saat dibuka ulang',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var statusServer = 'Dijadwalkan';
      var selesaiAttempt = 0;
      final recordedIdempotencyKeys = <String?>[];
      final recordedBodies = <String>[];
      var keyCounter = 0;
      var kameraCounter = 0;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/9' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': _penugasan7cJson(
                status: statusServer,
                sertakanAfter: statusServer == 'Selesai',
                catatanPenyelesaian: 'Sampah diangkut bersih semua.',
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/9/mulai' &&
            req.method == 'POST') {
          statusServer = 'Sedang ditangani';
          return http.Response(
            jsonEncode({'message': 'Penanganan dimulai.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/9/selesai' &&
            req.method == 'POST') {
          selesaiAttempt++;
          recordedIdempotencyKeys.add(req.headers['Idempotency-Key']);
          recordedBodies.add(latin1.decode(req.bodyBytes));
          if (selesaiAttempt == 1) {
            return http.Response(
              jsonEncode({
                'message': 'Validasi lokasi foto after gagal.',
                'errors': {
                  'latitude': ['Jarak foto 48 m melebihi batas radius 25 m.'],
                  'akurasi_meter': ['Akurasi 22 m melebihi batas 15 m.'],
                },
              }),
              422,
              headers: {'content-type': 'application/json'},
            );
          }
          if (selesaiAttempt == 2) {
            throw TimeoutException('Simulasi timeout pengiriman foto after');
          }
          statusServer = 'Selesai';
          return http.Response(
            jsonEncode({'message': 'Penugasan selesai dan VALID.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/9/foto-after') {
          return http.Response.bytes(
            jpegB,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final waktuBase = DateTime.utc(2026, 12, 24, 2, 25);
      final layananPosisi = _LayananPosisiPalsu(
        () => (
          posisi: PosisiPengambilan(
            latitude: -6.917480,
            longitude: 107.609815,
            akurasiMeter: 6.4,
            waktuUtc: waktuBase,
          ),
          alasan: null,
        ),
      );

      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      final akunKoord = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Angkut 2 GUB',
        email: 'angkut2@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-koord-7c',
      );
      SesiAkun.aktifkan(akunKoord);

      Future<HasilKamera?> bukaKameraMock(BuildContext _) async {
        kameraCounter++;
        if (kameraCounter == 1) {
          // Jepretan 1: izin lokasi ditolak -> harus tampil tindakan pemulihan!
          return HasilKamera(
            bytes: jpegA,
            namaBerkas: 'after_1.jpg',
            diambilAtUtc: waktuBase,
            lokasi: Future.value((
              posisi: null,
              alasan: AlasanPosisiGagal.izinDitolak,
            )),
          );
        }
        // Jepretan 2 (Ambil Ulang): lokasi & akurasi valid
        return HasilKamera(
          bytes: jpegB,
          namaBerkas: 'after_2.jpg',
          diambilAtUtc: waktuBase.add(const Duration(seconds: 20)),
          lokasi: Future.value((
            posisi: PosisiPengambilan(
              latitude: -6.917480,
              longitude: 107.609815,
              akurasiMeter: 6.4,
              waktuUtc: waktuBase.add(const Duration(seconds: 20)),
            ),
            alasan: null,
          )),
        );
      }

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akunKoord,
              jadwalId: 9,
              pembukaKamera: bukaKameraMock,
              layananPosisi: layananPosisi,
              sekarangUtc: () => waktuBase.add(const Duration(seconds: 30)),
              pembuatIdempotencyKey: () => 'idem-7c-${++keyCounter}',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder detailScrollable() => find
          .descendant(
            of: find.byType(HalamanDetailPenugasanPetugasApi),
            matching: find.byType(Scrollable),
          )
          .first;

      Future<void> gulirDanKetuk(Finder target, {double arah = 200}) async {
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
        final rect = tester.getRect(target);
        if (rect.bottom > 680) {
          await tester.drag(detailScrollable(), const Offset(0, -180));
          await tester.pumpAndSettle();
        } else if (rect.top < 80) {
          await tester.drag(detailScrollable(), const Offset(0, 180));
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> tungguIsolateFoto() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pumpAndSettle();
      }

      // 1) Mulai Penanganan (Dijadwalkan -> Sedang ditangani)
      await gulirDanKetuk(
        find.byKey(const ValueKey('tombol-mulai-penanganan-api')),
      );
      expect(find.byKey(const ValueKey('panel-selesai-after-api')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Sedang ditangani'),
        -200,
        scrollable: detailScrollable(),
      );
      expect(find.text('Sedang ditangani'), findsWidgets);

      // 2) Buka Kamera (Jepretan 1: izin lokasi ditolak -> tindakan pemulihan tampil, kirim nonaktif)
      ScaffoldMessenger.of(
        tester.element(find.byType(HalamanDetailPenugasanPetugasApi)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tombol-buka-kamera-after')),
        200,
        scrollable: detailScrollable(),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-buka-kamera-after')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tungguIsolateFoto();
      expect(find.byKey(const ValueKey('pratinjau-foto-after')), findsOneWidget);
      expect(find.byKey(const ValueKey('galat-lokasi-after')), findsOneWidget);
      expect(find.textContaining('Izin lokasi ditolak'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-coba-lokasi-after')), findsOneWidget);

      // Coba Lagi -> memperbarui status kesiapan kamera, TETAPI foto lama tanpa lokasi
      // tetap tidak dapat dikirim sampai Petugas mengambil foto baru via Ambil Ulang.
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-coba-lokasi-after')));
      expect(find.byKey(const ValueKey('status-kesiapan-lokasi-after')), findsOneWidget);
      expect(find.byKey(const ValueKey('galat-lokasi-after')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tombol-kirim-selesai-api')),
        200,
        scrollable: detailScrollable(),
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('tombol-kirim-selesai-api')),
            )
            .onPressed,
        isNull,
      );

      // Ambil Ulang (Jepretan 2, kunci idem-7c-2) dengan lokasi & akurasi valid
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tombol-ambil-ulang-after')),
        200,
        scrollable: detailScrollable(),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-ambil-ulang-after')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-ambil-ulang-after')));
      await tester.pump();
      await tungguIsolateFoto();
      expect(find.byKey(const ValueKey('galat-lokasi-after')), findsNothing);

      // Isi catatan penyelesaian
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('input-catatan-penyelesaian-api')),
        -200,
        scrollable: detailScrollable(),
      );
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-penyelesaian-api')),
        'Sampah diangkut bersih semua.',
      );

      // 3) Kirim 1 (kunci idem-7c-2) -> 422 tampil di dekat pratinjau!
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(selesaiAttempt, 1);
      expect(cubit.state.pesanErrorSelesai, isNotNull);
      expect(cubit.state.statusSelesaiBelumDiketahui, isFalse);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-selesai-422-api')),
        -200,
        scrollable: detailScrollable(),
      );
      expect(find.textContaining('melebihi batas radius 25 m'), findsOneWidget);
      expect(find.textContaining('melebihi batas 15 m'), findsOneWidget);
      expect(recordedIdempotencyKeys, ['idem-7c-2']);

      // 4) Ambil Ulang -> menghasilkan Idempotency-Key BARU (idem-7c-3)
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tombol-ambil-ulang-after')),
        200,
        scrollable: detailScrollable(),
      );
      final rectUlang = tester.getRect(
        find.byKey(const ValueKey('tombol-ambil-ulang-after')),
      );
      if (rectUlang.bottom > 680) {
        await tester.drag(detailScrollable(), const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('tombol-ambil-ulang-after')));
      await tester.pump();
      await tungguIsolateFoto();

      // 5) Kirim 2 (idem-7c-3) -> Timeout -> cek server (belum selesai) -> tampil pesan status belum diketahui
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-selesai-timeout-api')),
        -200,
        scrollable: detailScrollable(),
      );
      expect(find.byKey(const ValueKey('tombol-cek-status-selesai-api')), findsOneWidget);
      expect(recordedIdempotencyKeys, ['idem-7c-2', 'idem-7c-3']);

      // 6) Retry foto & metadata yang sama -> HARUS memakai Idempotency-Key yang SAMA (idem-7c-3)!
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      expect(recordedIdempotencyKeys, ['idem-7c-2', 'idem-7c-3', 'idem-7c-3']);
      expect(recordedBodies.last, contains('name="foto_after"'));
      expect(recordedBodies.last, contains('name="latitude"'));
      expect(recordedBodies.last, contains('name="longitude"'));
      expect(recordedBodies.last, contains('name="waktu_pengambilan_utc"'));
      expect(recordedBodies.last, contains('name="akurasi_meter"'));
      expect(recordedBodies.last, contains('name="catatan_penyelesaian"'));

      // 7) Server konfirmasi Selesai + VALID + Foto After tampil!
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('badge-after-valid')),
        -200,
        scrollable: detailScrollable(),
      );
      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
        200,
        scrollable: detailScrollable(),
      );
      expect(find.byKey(const ValueKey('foto-after-tersimpan-api')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 8) Buka ulang Detail -> Selesai, VALID, dan foto after tetap tampil!
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('buka-ulang-detail-7c'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akunKoord,
              jadwalId: 9,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('badge-after-valid')),
        200,
        scrollable: detailScrollable(),
      );
      expect(find.text('Selesai'), findsWidgets);
      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
        200,
        scrollable: detailScrollable(),
      );
      expect(find.byKey(const ValueKey('foto-after-tersimpan-api')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await cubit.close();
    },
  );

  test('PetugasPenugasanCubit: 409 pada mulai/selesai memuat ulang detail tanpa kirim ulang otomatis', () async {
    var postSelesaiCount = 0;
    var getDetailCount = 0;

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/petugas/penugasan/9/selesai' &&
          req.method == 'POST') {
        postSelesaiCount++;
        return http.Response(
          jsonEncode({
            'conflict_code': 'invalid_schedule_status',
            'message': 'Jadwal sudah selesai sebelumnya.',
          }),
          409,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path == '/api/petugas/penugasan/9' && req.method == 'GET') {
        getDetailCount++;
        return http.Response(
          jsonEncode({
            'data': _penugasan7cJson(status: 'Selesai', sertakanAfter: true),
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path == '/api/petugas/penugasan/9/foto-after') {
        return http.Response.bytes(
          jpegA,
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      }
      return http.Response('{}', 404);
    });

    final cubit = PetugasPenugasanCubit(
      apiService: GubApiService(client: mockClient),
    );
    final foto = await Future.value(
      GubApiService(client: mockClient),
    );
    expect(foto, isNotNull);

    final ok = await cubit.selesaikanPenanganan(
      token: 'tok-koord',
      jadwalId: 9,
      fotoBytes: jpegA,
      namaBerkas: 'after.jpg',
      mimeType: 'image/jpeg',
      latitude: -6.917480,
      longitude: 107.609815,
      waktuPengambilanUtc: DateTime.utc(2026, 12, 24, 2, 25),
      akurasiMeter: 6.0,
      idempotencyKey: 'idem-409',
      currentUserId: 8,
    );

    expect(ok, isFalse);
    expect(postSelesaiCount, 1); // Tidak kirim ulang otomatis!
    expect(getDetailCount, 1); // Memuat ulang detail dari server!
    expect(cubit.state.conflictCodeSelesai, 'invalid_schedule_status');
    expect(cubit.state.detail?.statusSelesai, isTrue);

    await cubit.close();
  });
}
