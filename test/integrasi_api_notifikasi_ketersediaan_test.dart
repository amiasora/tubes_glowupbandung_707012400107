import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/petugas_ketersediaan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_notifikasi_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/navigation/app_routes.dart';
import 'package:tubes_glowupbandung_707012400107/pages/ketersediaan_petugas.dart';
import 'package:tubes_glowupbandung_707012400107/pages/notifikasi_warga.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

void main() {
  final akunWarga = AkunAktif.dariApi(
    peran: PeranAkun.warga,
    id: 11,
    nama: 'Warga Demo GUB',
    email: 'warga@gub.test',
    token: 'token-warga-uji',
  );

  final akunPetugas = AkunAktif.dariApi(
    peran: PeranAkun.petugas,
    id: 21,
    nama: 'Petugas Demo GUB',
    email: 'petugas@gub.test',
    token: 'token-petugas-uji',
  );

  tearDown(() {
    SesiAkun.keluar();
  });

  group('Notifikasi Warga mode API', () {
    testWidgets(
      'Muat notifikasi, filter ?belum_dibaca=1, tandai satu & semua (body kosong), lalu buka detail via kode_laporan',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SesiAkun.aktifkan(akunWarga);

        final daftarServer = <Map<String, Object?>>[
          {
            'id': 101,
            'judul': 'Laporan Selesai Ditangani',
            'pesan': 'Pengangkutan selesai dan bukti foto after disetujui Admin.',
            'kode_laporan': 'GUB-000003',
            'laporan_id': 3,
            'dibuat_at_utc': '2026-12-30T01:35:00Z',
            'dibaca_at_utc': null,
            'sudah_dibaca': false,
          },
          {
            'id': 102,
            'judul': 'Jadwal Penanganan Dibuat',
            'pesan': 'Tim pengangkut dijadwalkan pukul 11.00–13.00 WIB.',
            'kode_laporan': 'GUB-000005',
            'laporan_id': 5,
            'dibuat_at_utc': '2026-12-29T17:00:00Z',
            'dibaca_at_utc': null,
            'sudah_dibaca': false,
          },
          {
            'id': 103,
            'judul': 'Laporan Diterima',
            'pesan': 'Laporan lama sudah diverifikasi Admin.',
            'kode_laporan': 'GUB-000001',
            'laporan_id': 1,
            'dibuat_at_utc': '2026-12-28T10:00:00Z',
            'dibaca_at_utc': '2026-12-28T11:00:00Z',
            'sudah_dibaca': true,
          },
        ];

        final riwayatRequest = <String>[];
        String? bodyBacaSatu;
        String? bodyBacaSemua;

        final api = GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((request) async {
            expect(request.headers['Authorization'], 'Bearer token-warga-uji');
            riwayatRequest.add('${request.method} ${request.url.path}${request.url.hasQuery ? '?${request.url.query}' : ''}');

            if (request.method == 'GET' &&
                request.url.path == '/api/warga/notifikasi') {
              final hanyaBelum =
                  request.url.queryParameters['belum_dibaca'] == '1';
              final data = hanyaBelum
                  ? daftarServer
                        .where((e) => e['sudah_dibaca'] == false)
                        .toList()
                  : daftarServer;
              final belum = daftarServer
                  .where((e) => e['sudah_dibaca'] == false)
                  .length;
              return http.Response(
                jsonEncode({
                  'data': data,
                  'meta': {'total': daftarServer.length, 'belum_dibaca': belum},
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }

            if (request.method == 'POST' &&
                request.url.path == '/api/warga/notifikasi/101/baca') {
              bodyBacaSatu = request.body;
              daftarServer[0]['sudah_dibaca'] = true;
              daftarServer[0]['dibaca_at_utc'] = '2026-12-30T02:00:00Z';
              final belum = daftarServer
                  .where((e) => e['sudah_dibaca'] == false)
                  .length;
              return http.Response(
                jsonEncode({
                  'data': daftarServer[0],
                  'meta': {'total': daftarServer.length, 'belum_dibaca': belum},
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }

            if (request.method == 'POST' &&
                request.url.path == '/api/warga/notifikasi/baca-semua') {
              bodyBacaSemua = request.body;
              for (final item in daftarServer) {
                item['sudah_dibaca'] = true;
                item['dibaca_at_utc'] ??= '2026-12-30T02:05:00Z';
              }
              return http.Response(
                jsonEncode({
                  'meta': {'total': daftarServer.length, 'belum_dibaca': 0},
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }

            return http.Response('{"message":"Not Found"}', 404);
          }),
        );

        String? kodeDetailDibuka;

        await tester.pumpWidget(
          BlocProvider<WargaNotifikasiCubit>(
            create: (_) => WargaNotifikasiCubit(apiService: api),
            child: MaterialApp(
              home: const NotifikasiWarga(idWarga: 11),
              onGenerateRoute: (settings) {
                if (settings.name == AppRoutes.detailLaporan) {
                  final args = settings.arguments as Map<String, Object?>?;
                  kodeDetailDibuka = args?['kodeLaporan'] as String?;
                  return MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: Text('Detail $kodeDetailDibuka')),
                      body: Text('Halaman Detail $kodeDetailDibuka'),
                    ),
                  );
                }
                return null;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Total: 3'), findsOneWidget);
        expect(find.text('Belum dibaca: 2'), findsOneWidget);
        expect(find.text('Laporan Selesai Ditangani'), findsOneWidget);
        expect(find.textContaining('30/12/2026 08:35 WIB'), findsOneWidget);

        // Filter ?belum_dibaca=1
        await tester.tap(
          find.byKey(const ValueKey('filter-notifikasi-belum-dibaca')),
        );
        await tester.pumpAndSettle();
        expect(
          riwayatRequest,
          contains('GET /api/warga/notifikasi?belum_dibaca=1'),
        );
        expect(find.text('Laporan Diterima'), findsNothing);
        expect(find.text('Laporan Selesai Ditangani'), findsOneWidget);

        // Tandai satu dibaca (body kosong)
        await tester.tap(find.byKey(const ValueKey('tandai-dibaca-101')));
        await tester.pumpAndSettle();
        expect(bodyBacaSatu, isEmpty);
        expect(
          riwayatRequest,
          contains('POST /api/warga/notifikasi/101/baca'),
        );
        expect(find.text('Belum dibaca: 1'), findsOneWidget);
        // Karena filter Belum dibaca aktif, item 101 langsung keluar dari daftar
        expect(find.text('Laporan Selesai Ditangani'), findsNothing);

        // Tandai semua dibaca (body kosong)
        await tester.tap(find.byKey(const ValueKey('tandai-semua-notifikasi')));
        await tester.pumpAndSettle();
        expect(bodyBacaSemua, isEmpty);
        expect(
          riwayatRequest,
          contains('POST /api/warga/notifikasi/baca-semua'),
        );
        expect(find.text('Belum dibaca: 0'), findsOneWidget);
        expect(find.text('Semua notifikasi sudah dibaca'), findsOneWidget);

        // Kembali ke filter Semua dan buka detail via kode_laporan
        await tester.tap(find.byKey(const ValueKey('filter-notifikasi-semua')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('buka-detail-notifikasi-101')),
        );
        await tester.pumpAndSettle();
        expect(kodeDetailDibuka, 'GUB-000003');
        expect(find.text('Halaman Detail GUB-000003'), findsOneWidget);
      },
    );

    testWidgets('Menampilkan pesan gagal muat & aksi Coba lagi saat server error', (
      tester,
    ) async {
      SesiAkun.aktifkan(akunWarga);
      final api = GubApiService(
        baseUrl: 'http://127.0.0.1:8015',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'message': 'Layanan notifikasi sementara sibuk.'}),
            500,
          ),
        ),
      );

      await tester.pumpWidget(
        BlocProvider<WargaNotifikasiCubit>(
          create: (_) => WargaNotifikasiCubit(apiService: api),
          child: const MaterialApp(home: NotifikasiWarga(idWarga: 11)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notifikasi belum dapat dimuat'), findsOneWidget);
      expect(find.text('Layanan notifikasi sementara sibuk.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('Ketersediaan Saya Petugas mode API', () {
    testWidgets(
      'Muat profil + pilihan_status dinamis, simpan PUT JSON, dan tangani 422 pada isian terkait',
      (tester) async {
        tester.view.physicalSize = const Size(420, 950);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SesiAkun.aktifkan(akunPetugas);

        var gagal422Sekali = true;
        Map<String, Object?>? payloadPutTerakhir;
        var statusServer = 'tersedia';
        var catatanServer = 'Siap piket pagi.';

        final api = GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((request) async {
            expect(request.headers['Authorization'], 'Bearer token-petugas-uji');

            if (request.method == 'GET' &&
                request.url.path == '/api/petugas/ketersediaan') {
              return http.Response(
                jsonEncode({
                  'data': {
                    'profil': {
                      'user_id': 21,
                      'nama': 'Petugas Demo GUB',
                      'email': 'petugas@gub.test',
                      'kode_pegawai': 'PTG-001',
                      'peran_operasional': 'driver',
                      'peran_operasional_label': 'Driver',
                    },
                    'status_ketersediaan': statusServer,
                    'catatan_ketersediaan': catatanServer,
                    'jumlah_penugasan_aktif': 2,
                    'pilihan_status': [
                      {'kode': 'tersedia', 'label': 'Tersedia'},
                      {'kode': 'tidak_tersedia', 'label': 'Tidak Tersedia'},
                      {'kode': 'cuti', 'label': 'Cuti'},
                    ],
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }

            if (request.method == 'PUT' &&
                request.url.path == '/api/petugas/ketersediaan') {
              payloadPutTerakhir =
                  (jsonDecode(request.body) as Map).cast<String, Object?>();
              if (gagal422Sekali) {
                gagal422Sekali = false;
                return http.Response(
                  jsonEncode({
                    'message': 'Validasi gagal.',
                    'errors': {
                      'catatan_ketersediaan': [
                        'Catatan ketersediaan tidak valid menurut server.',
                      ],
                    },
                  }),
                  422,
                  headers: {'content-type': 'application/json'},
                );
              }
              statusServer = payloadPutTerakhir!['status_ketersediaan'] as String;
              catatanServer =
                  (payloadPutTerakhir!['catatan_ketersediaan'] as String?) ?? '';
              return http.Response(
                jsonEncode({
                  'data': {
                    'profil': {
                      'user_id': 21,
                      'nama': 'Petugas Demo GUB',
                      'email': 'petugas@gub.test',
                      'kode_pegawai': 'PTG-001',
                      'peran_operasional': 'driver',
                      'peran_operasional_label': 'Driver',
                    },
                    'status_ketersediaan': statusServer,
                    'catatan_ketersediaan': catatanServer,
                    'jumlah_penugasan_aktif': 2,
                    'pilihan_status': [
                      {'kode': 'tersedia', 'label': 'Tersedia'},
                      {'kode': 'tidak_tersedia', 'label': 'Tidak Tersedia'},
                      {'kode': 'cuti', 'label': 'Cuti'},
                    ],
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }

            return http.Response('{"message":"Not Found"}', 404);
          }),
        );

        await tester.pumpWidget(
          BlocProvider<PetugasKetersediaanCubit>(
            create: (_) => PetugasKetersediaanCubit(apiService: api),
            child: MaterialApp(
              home: HalamanKetersediaanPetugas(akun: akunPetugas),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Petugas Demo GUB'), findsOneWidget);
        expect(find.text('Penugasan aktif: 2'), findsOneWidget);
        expect(find.byKey(const ValueKey('pilihan-status-tersedia')), findsOneWidget);
        expect(find.byKey(const ValueKey('pilihan-status-tidak_tersedia')), findsOneWidget);
        expect(find.byKey(const ValueKey('pilihan-status-cuti')), findsOneWidget);

        // Pilih status tidak_tersedia + catatan, uji 422 dulu
        final opsiTidakTersedia = find.byKey(
          const ValueKey('pilihan-status-tidak_tersedia'),
        );
        await tester.ensureVisible(opsiTidakTersedia);
        await tester.pumpAndSettle();
        await tester.tap(opsiTidakTersedia);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('input-catatan-ketersediaan-api')),
          'Sedang dinas luar kota.',
        );
        await tester.pumpAndSettle();
        final tombolSimpan = find.byKey(
          const ValueKey('simpan-ketersediaan-api'),
        );
        await tester.scrollUntilVisible(
          tombolSimpan,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(tombolSimpan);
        await tester.pumpAndSettle();

        expect(
          find.text('Catatan ketersediaan tidak valid menurut server.'),
          findsOneWidget,
        );
        // Draft tetap dipertahankan saat 422
        final fieldCtrl = tester
            .widget<TextField>(
              find.byKey(const ValueKey('input-catatan-ketersediaan-api')),
            )
            .controller!;
        expect(fieldCtrl.text, 'Sedang dinas luar kota.');

        // Simpan ulang -> 200 sukses
        await tester.scrollUntilVisible(
          tombolSimpan,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(tombolSimpan);
        await tester.pumpAndSettle();

        expect(payloadPutTerakhir, {
          'status_ketersediaan': 'tidak_tersedia',
          'catatan_ketersediaan': 'Sedang dinas luar kota.',
        });
        expect(
          find.byKey(const ValueKey('sukses-simpan-ketersediaan-api')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Tidak Tersedia'),
          findsAtLeastNWidgets(2),
        );
      },
    );

    testWidgets('Menampilkan pesan 404 yang jelas bila profil Petugas belum tersedia', (
      tester,
    ) async {
      SesiAkun.aktifkan(akunPetugas);
      final api = GubApiService(
        baseUrl: 'http://127.0.0.1:8015',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'message': 'Profil petugas belum terdaftar.'}),
            404,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );

      await tester.pumpWidget(
        BlocProvider<PetugasKetersediaanCubit>(
          create: (_) => PetugasKetersediaanCubit(apiService: api),
          child: MaterialApp(
            home: HalamanKetersediaanPetugas(akun: akunPetugas),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Profil Petugas belum tersedia'), findsOneWidget);
      expect(find.text('Profil petugas belum terdaftar.'), findsOneWidget);
    });

    testWidgets(
      'Kontrak ketersediaan mingguan aktual: bedakan null vs {}, edit status/catatan tidak ubah pola, Cuti -> Tersedia memulihkan jam lama',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SesiAkun.aktifkan(akunPetugas);
        final payloadPutRiwayat = <Map<String, Object?>>[];
        String statusServer = 'tersedia';
        String? catatanServer;
        bool polaTersimpanServer = false;
        Map<String, List<int>>? polaServer; // null = belum pernah isi

        Map<String, Object?> buatResponsKetersediaan() {
          final totalSlot = polaServer == null
              ? 0
              : polaServer!.values.fold<int>(0, (t, list) => t + list.length);
          return {
            'data': {
              'profil': {
                'user_id': 3,
                'nama': 'Petugas Demo GUB',
                'email': 'petugas@gub.test',
                'kode_pegawai': 'PTG-001',
                'peran_operasional': 'driver',
                'peran_operasional_label': 'Driver',
              },
              'status_ketersediaan': statusServer,
              'catatan_ketersediaan': catatanServer,
              'jumlah_penugasan_aktif': 1,
              'pilihan_status': [
                {'kode': 'tersedia', 'label': 'Tersedia'},
                {'kode': 'cuti', 'label': 'Cuti'},
                {'kode': 'tidak_tersedia', 'label': 'Tidak Tersedia'},
              ],
              'mendukung_ketersediaan_mingguan': true,
              'pola_mingguan_tersimpan': polaTersimpanServer,
              'ketersediaan_mingguan': polaServer,
              'zona_waktu': 'Asia/Jakarta',
              'daftar_hari': [
                'senin',
                'selasa',
                'rabu',
                'kamis',
                'jumat',
                'sabtu',
                'minggu',
              ],
              'total_slot_mingguan': totalSlot,
            },
          };
        }

        final api = GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((req) async {
            if (req.method == 'GET' &&
                req.url.path == '/api/petugas/ketersediaan') {
              return http.Response(
                jsonEncode(buatResponsKetersediaan()),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.method == 'PUT' &&
                req.url.path == '/api/petugas/ketersediaan') {
              final body =
                  (jsonDecode(req.body) as Map).cast<String, Object?>();
              payloadPutRiwayat.add(body);
              statusServer = body['status_ketersediaan'] as String;
              catatanServer = body['catatan_ketersediaan'] as String?;
              if (body.containsKey('ketersediaan_mingguan')) {
                polaTersimpanServer = true;
                final rawMap =
                    (body['ketersediaan_mingguan'] as Map)
                        .cast<String, Object?>();
                polaServer = {
                  for (final entry in rawMap.entries)
                    entry.key: (entry.value as List).cast<int>(),
                };
              }
              return http.Response(
                jsonEncode(buatResponsKetersediaan()),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('{}', 404);
          }),
        );

        await tester.pumpWidget(
          BlocProvider<PetugasKetersediaanCubit>(
            create: (_) => PetugasKetersediaanCubit(apiService: api),
            child: MaterialApp(
              home: HalamanKetersediaanPetugas(akun: akunPetugas),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final scrollable = find.byType(Scrollable).first;

        // 1) Keadaan awal: mendukung = true, pola_mingguan_tersimpan = false, ketersediaan_mingguan = null
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('status-pola-belum-diisi-api')),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('status-pola-belum-diisi-api')),
          findsOneWidget,
        );

        // Simpan tanpa jam aktif -> kirim ketersediaan_mingguan: {} -> dibedakan dari null!
        await tester.ensureVisible(
          find.byKey(const ValueKey('simpan-tanpa-jam-aktif-api')),
        );
        await tester.tap(
          find.byKey(const ValueKey('simpan-tanpa-jam-aktif-api')),
        );
        await tester.pumpAndSettle();
        expect(payloadPutRiwayat.last['ketersediaan_mingguan'], <String, Object?>{});
        expect(
          find.byKey(const ValueKey('status-pola-kosong-tersimpan-api')),
          findsOneWidget,
        );

        // 2) Isi pola Senin (Pagi 08-12 -> [8, 9, 10, 11]) lalu Simpan
        // Tutup SnackBar sementara agar tombol Simpan di sticky bar dapat diketuk langsung.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('preset-pagi-api')),
          120,
          scrollable: scrollable,
        );
        await tester.ensureVisible(find.byKey(const ValueKey('preset-pagi-api')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('preset-pagi-api')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('simpan-ketersediaan-api')));
        await tester.pumpAndSettle();

        expect(payloadPutRiwayat.last['ketersediaan_mingguan'], {
          'senin': [8, 9, 10, 11],
        });
        expect(
          payloadPutRiwayat.last.containsKey('pola_mingguan'),
          isFalse,
        );

        // 3) Ubah status ke Cuti tanpa mengubah pola -> PUT TIDAK mengirim ketersediaan_mingguan
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('pilihan-status-cuti')),
          120,
          scrollable: scrollable,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('pilihan-status-cuti')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pilihan-status-cuti')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('simpan-ketersediaan-api')));
        await tester.pumpAndSettle();

        expect(payloadPutRiwayat.last['status_ketersediaan'], 'cuti');
        expect(
          payloadPutRiwayat.last.containsKey('ketersediaan_mingguan'),
          isFalse,
        );

        // 4) Kembali ke Tersedia tanpa mengubah pola -> jam lama Senin 08.00–12.00 tetap utuh!
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('pilihan-status-tersedia')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pilihan-status-tersedia')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('simpan-ketersediaan-api')));
        await tester.pumpAndSettle();

        expect(payloadPutRiwayat.last['status_ketersediaan'], 'tersedia');
        expect(
          payloadPutRiwayat.last.containsKey('ketersediaan_mingguan'),
          isFalse,
        );
        await tester.scrollUntilVisible(
          find.text('08.00–12.00 WIB'),
          -200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('08.00–12.00 WIB'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
