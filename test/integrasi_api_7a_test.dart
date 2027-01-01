import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/petugas_penugasan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penugasan_petugas_api.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

// 1x1 PNG valid untuk uji tampilan Image.memory foto awal privat.
final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2dIAAAAASUVORK5CYII=',
);

Map<String, Object?> _penugasanJson({
  int jadwalId = 7,
  String kode = 'GUB-000014',
  String peranSaya = 'Koordinator',
  String? peranOperasionalSaya = 'petugas_angkut',
  String? peranOperasionalSayaLabel = 'Petugas Angkut',
  bool sertakanPeranAnggota = true,
  bool sertakanFotoAwal = true,
}) {
  return {
    'id': jadwalId,
    'jadwal_id': jadwalId,
    'laporan_id': 14,
    'kode_laporan': kode,
    'status': 'Dijadwalkan',
    'status_laporan': 'Dijadwalkan',
    'mulai_utc': '2026-12-24T02:00:00Z',
    'selesai_utc': '2026-12-24T04:00:00Z',
    'catatan': 'Uji live Tahap 6B.3 Driver & Petugas Angkut',
    'peran_saya': peranSaya,
    'peran_operasional': peranOperasionalSaya,
    'peran_operasional_label': peranOperasionalSayaLabel,
    'koordinator': {'user_id': 8, 'name': 'Petugas Angkut 2 GUB'},
    'lokasi_penugasan': {
      'kecamatan': 'Sumur Bandung',
      'alamat': 'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
      'patokan': 'Uji 6B.3 depan halte utama',
      'latitude': -6.917474,
      'longitude': 107.609810,
    },
    'anggota': [
      {
        'user_id': 7,
        'name': 'Driver Cadangan GUB',
        if (sertakanPeranAnggota) 'peran_operasional': 'driver',
        if (sertakanPeranAnggota) 'peran_operasional_label': 'Driver',
        'peran_tugas': 'Anggota',
        'is_koordinator': false,
      },
      {
        'user_id': 8,
        'name': 'Petugas Angkut 2 GUB',
        if (sertakanPeranAnggota) 'peran_operasional': 'petugas_angkut',
        if (sertakanPeranAnggota) 'peran_operasional_label': 'Petugas Angkut',
        'peran_tugas': 'Koordinator',
        'is_koordinator': true,
      },
    ],
    'laporan': {
      'id': 14,
      'kode_laporan': kode,
      'kategori_nama_snapshot': 'Tumpukan sampah',
      'deskripsi': 'Uji live Tahap 6B.3 penyelarasan form jadwal Admin.',
      'jenis_sampah': [
        {'id': 2, 'nama': 'Plastik'},
      ],
    },
    if (sertakanFotoAwal)
      'foto_awal': [
        {
          'slot': 1,
          'nama_berkas': 'foto1_jauh.jpg',
          'url': 'http://127.0.0.1:8015/api/petugas/penugasan/7/foto-awal/1',
        },
        {
          'slot': 2,
          'nama_berkas': 'foto2_sudut.jpg',
          'url': 'http://127.0.0.1:8015/api/petugas/penugasan/7/foto-awal/2',
        },
      ],
  };
}

void main() {
  test('PetugasPenugasanCubit: daftar kosong, 403 akses ditolak, dan 401 sesi ditolak', () async {
    var mode = 'empty';
    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/petugas/penugasan' && req.method == 'GET') {
        if (mode == 'empty') {
          return http.Response(
            jsonEncode({'data': const <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (mode == '403') {
          return http.Response(
            jsonEncode({'message': 'Akun ini tidak memiliki akses penugasan.'}),
            403,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'message': 'Unauthenticated.'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path == '/api/petugas/penugasan/7' && req.method == 'GET') {
        return http.Response(
          jsonEncode({'message': 'Anda bukan anggota jadwal ini.'}),
          403,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

    final cubit = PetugasPenugasanCubit(
      apiService: GubApiService(client: mockClient),
    );

    await cubit.muatDaftar(token: 'tok-petugas');
    expect(cubit.state.daftar, isEmpty);
    expect(cubit.state.pesanErrorDaftar, isNull);
    expect(cubit.state.sesiDitolak, isFalse);

    mode = '403';
    await cubit.muatDaftar(token: 'tok-petugas');
    expect(cubit.state.aksesDitolakDaftar, isTrue);
    expect(cubit.state.sesiDitolak, isFalse);
    expect(cubit.state.pesanErrorDaftar, contains('tidak memiliki akses'));

    await cubit.muatDetail(token: 'tok-petugas', jadwalId: 7);
    expect(cubit.state.aksesDitolakDetail, isTrue);
    expect(cubit.state.pesanErrorDetail, contains('bukan anggota jadwal'));

    mode = '401';
    await cubit.muatDaftar(token: 'tok-expired');
    expect(cubit.state.sesiDitolak, isTrue);

    await cubit.close();
  });

  testWidgets(
    'UI Petugas 7A (360px): Koordinator Petugas Angkut melihat daftar & detail Jadwal #7, waktu WIB, lokasi_penugasan, peran terpisah, dan foto awal privat dengan Bearer header',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAuthHeaders = <String?>[];
      final fotoUrls = <String>[];

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': [_penugasanJson(sertakanFotoAwal: false)]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/7' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': _penugasanJson(sertakanFotoAwal: true)}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.startsWith('/api/petugas/penugasan/7/foto-awal/')) {
          fotoAuthHeaders.add(req.headers['Authorization']);
          fotoUrls.add(req.url.toString());
          return http.Response.bytes(
            _png1x1,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      final akun = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Angkut 2 GUB',
        email: 'angkut2@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-7a',
      );
      SesiAkun.aktifkan(akun);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanPenugasanPetugasApi(akun: akun, rute: '/petugas/jadwal'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Daftar tampil rapi: kode, waktu WIB, lokasi_penugasan, peran terpisah
      expect(find.text('GUB-000014'), findsOneWidget);
      expect(find.textContaining('Kamis, 24/12/2026 · 09.00–11.00 WIB'), findsOneWidget);
      expect(find.textContaining('Uji 6B.3 depan halte utama'), findsOneWidget);
      expect(find.textContaining('Petugas Angkut · Koordinator'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Buka detail penugasan
      final scrollable = find.byType(Scrollable).first;
      final tombolDetail = find.byKey(const ValueKey('tombol-detail-penugasan-7'));
      await tester.scrollUntilVisible(tombolDetail, 200, scrollable: scrollable);
      await tester.ensureVisible(tombolDetail);
      await tester.pumpAndSettle();
      final rect = tester.getRect(tombolDetail);
      if (rect.bottom > 680) {
        await tester.drag(scrollable, const Offset(0, -160));
        await tester.pumpAndSettle();
      }
      await tester.tap(tombolDetail);
      await tester.pumpAndSettle();

      // Verifikasi foto awal diunduh lewat Bearer header tanpa token di URL
      expect(fotoAuthHeaders, ['Bearer tok-petugas-7a', 'Bearer tok-petugas-7a']);
      for (final u in fotoUrls) {
        expect(u, isNot(contains('tok-petugas-7a')));
      }

      // Detail menampilkan lokasi_penugasan, peran saya terpisah, tim, dan foto awal
      expect(find.text('Detail Penugasan #7'), findsOneWidget);
      expect(find.textContaining('Petugas Angkut · Koordinator'), findsWidgets);

      final detailScrollable = find.descendant(
        of: find.byType(HalamanDetailPenugasanPetugasApi),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.text('Driver Cadangan GUB'),
        220,
        scrollable: detailScrollable,
      );
      expect(find.text('Driver Cadangan GUB'), findsWidgets);
      expect(find.text('Driver'), findsWidgets);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('foto-awal-penugasan-1')),
        220,
        scrollable: detailScrollable,
      );
      expect(find.byKey(const ValueKey('foto-awal-penugasan-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('foto-awal-penugasan-2')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await cubit.close();
    },
  );

  testWidgets(
    'UI Petugas 7A: Driver sebagai Anggota melihat peran Driver · Anggota, dan jadwal lama tanpa peran_operasional tidak mengasumsikan peran',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/7') {
          return http.Response(
            jsonEncode({
              'data': _penugasanJson(
                peranSaya: 'Anggota',
                peranOperasionalSaya: 'driver',
                peranOperasionalSayaLabel: 'Driver',
                sertakanFotoAwal: false,
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/4') {
          return http.Response(
            jsonEncode({
              'data': _penugasanJson(
                jadwalId: 4,
                kode: 'GUB-000011',
                peranSaya: 'Anggota',
                peranOperasionalSaya: null,
                peranOperasionalSayaLabel: null,
                sertakanPeranAnggota: false,
                sertakanFotoAwal: false,
              ),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final cubit = PetugasPenugasanCubit(apiService: api);
      final akunDriver = AkunAktif.dariApi(
        id: 7,
        nama: 'Driver Cadangan GUB',
        email: 'driver@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-driver-7a',
      );
      SesiAkun.aktifkan(akunDriver);

      // 1) Jadwal #7 -> Driver · Anggota
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(akun: akunDriver, jadwalId: 7),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Driver · Anggota'), findsWidgets);
      expect(find.text('Driver'), findsWidgets);
      expect(find.text('Anggota'), findsWidgets);

      // 2) Jadwal lama #4 tanpa peran_operasional -> TIDAK mengasumsikan Driver / Petugas Angkut
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('jadwal-lama-7a'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: cubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(akun: akunDriver, jadwalId: 4),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('GUB-000011'), findsWidgets);
      expect(find.text('Driver'), findsNothing);
      expect(find.text('Petugas Angkut'), findsNothing);
      expect(find.text('Anggota'), findsWidgets);

      await cubit.close();
    },
  );
}
