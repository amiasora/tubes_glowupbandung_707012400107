import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/pages/dashboard_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

/// Distribusi 6 laporan sesuai investigasi MariaDB produksi:
/// - GUB-000006: Baru (1)
/// - Diterima: 1
/// - Sedang ditangani: 3
/// - Selesai: 1
/// Total: 6 laporan.
List<Map<String, Object?>> _enamLaporanProduksi() => <Map<String, Object?>>[
  {
    'id': 6,
    'kode_laporan': 'GUB-000006',
    'status': 'Baru',
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'kecamatan': 'Coblong',
    'patokan': 'Depan taman kota Coblong',
    'dibuat_pada_utc': '2026-12-28T03:15:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 1,
  },
  {
    'id': 5,
    'kode_laporan': 'GUB-000005',
    'status': 'Diterima',
    'kategori_nama_snapshot': 'Sampah rumah tangga',
    'kecamatan': 'Sumur Bandung',
    'patokan': 'Dekat Jl. Braga',
    'dibuat_pada_utc': '2026-12-27T02:00:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 2,
  },
  {
    'id': 4,
    'kode_laporan': 'GUB-000004',
    'status': 'Sedang ditangani',
    'kategori_nama_snapshot': 'Pembuangan ilegal',
    'kecamatan': 'Sukajadi',
    'patokan': 'Jl. Sukajadi No. 10',
    'dibuat_pada_utc': '2026-12-26T04:00:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 3,
  },
  {
    'id': 3,
    'kode_laporan': 'GUB-000003',
    'status': 'Sedang ditangani',
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'kecamatan': 'Antapani',
    'patokan': 'Simpang Antapani',
    'dibuat_pada_utc': '2026-12-25T05:00:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 3,
  },
  {
    'id': 2,
    'kode_laporan': 'GUB-000002',
    'status': 'Sedang ditangani',
    'kategori_nama_snapshot': 'TPS penuh',
    'kecamatan': 'Buahbatu',
    'patokan': 'TPS Pasar Buahbatu',
    'dibuat_pada_utc': '2026-12-24T06:00:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 3,
  },
  {
    'id': 1,
    'kode_laporan': 'GUB-000001',
    'status': 'Selesai',
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'kecamatan': 'Lengkong',
    'patokan': 'Dekat Alun-Alun',
    'dibuat_pada_utc': '2026-12-23T07:00:00Z',
    'ada_balasan_belum_ditinjau': false,
    'menunggu_balasan_warga': false,
    'foto_after_perlu_verifikasi': false,
    'versi': 4,
  },
];

Map<String, Object?> _metaProduksi({required int filteredTotal}) => {
  'total': 6,
  'filtered_total': filteredTotal,
  'ringkasan_status': {
    'Baru': 1,
    'Diterima': 1,
    'Sedang ditangani': 3,
    'Selesai': 1,
  },
  'balasan_belum_ditinjau': 0,
  'foto_after_perlu_verifikasi': 0,
};

AkunAktif _akunAdmin() => AkunAktif.dariApi(
  id: 2,
  nama: 'Admin Produksi GUB',
  email: 'admin@gub.test',
  peran: PeranAkun.admin,
  token: 'tok-admin-prod-regresi',
);

GubApiService _apiDistribusi6Laporan({bool sertakanMeta = true}) {
  final semua = _enamLaporanProduksi();
  return GubApiService(
    baseUrl: 'https://gub.sikc.my.id',
    client: MockClient((req) async {
      if (req.url.path != '/api/admin/laporan') {
        return http.Response('Not found', 404);
      }
      final q = req.url.queryParameters;
      List<Map<String, Object?>> hasil;
      if (q['balasan_belum_ditinjau'] == '1') {
        hasil = semua
            .where((item) => item['ada_balasan_belum_ditinjau'] == true)
            .toList();
      } else if (q['foto_after_perlu_verifikasi'] == '1') {
        hasil = semua
            .where((item) => item['foto_after_perlu_verifikasi'] == true)
            .toList();
      } else if (q['status'] != null && q['status']!.isNotEmpty) {
        final target = q['status']!.trim().toLowerCase();
        hasil = semua
            .where(
              (item) =>
                  item['status'].toString().trim().toLowerCase() == target,
            )
            .toList();
      } else {
        hasil = semua;
      }

      final payload = <String, Object?>{
        'data': hasil,
        if (sertakanMeta) 'meta': _metaProduksi(filteredTotal: hasil.length),
      };
      return http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

void main() {
  tearDown(SesiAkun.keluar);

  testWidgets(
    'Regresi 6 laporan produksi (dengan meta): Dashboard Admin tampilkan tepat 1 Laporan Baru (GUB-000006) dan ringkasan meta',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdmin();
      SesiAkun.aktifkan(akun);
      final cubit = AdminLaporanCubit(
        apiService: _apiDistribusi6Laporan(sertakanMeta: true),
      );
      addTearDown(cubit.close);

      await tester.pumpWidget(
        BlocProvider<AdminLaporanCubit>.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DashboardAdmin(akun: akun),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi meta ter-parse di state Cubit.
      final meta = cubit.state.metaDaftar;
      expect(meta, isNotNull);
      expect(meta!.total, 6);
      expect(meta.jumlahStatus(StatusPenanganan.baru), 1);
      expect(meta.jumlahStatus(StatusPenanganan.diterima), 1);
      expect(meta.jumlahStatus(StatusPenanganan.sedangDitangani), 3);
      expect(meta.jumlahStatus(StatusPenanganan.selesai), 1);
      expect(meta.balasanBelumDitinjau, 0);
      expect(meta.fotoAfterPerluVerifikasi, 0);

      // Dashboard menampilkan tepat 1 Laporan Baru (GUB-000006) dan bukan antrean kosong.
      final kartuBaru = find.byKey(const ValueKey('kartu-fokus-laporan-baru'));
      expect(kartuBaru, findsOneWidget);
      expect(
        find.descendant(of: kartuBaru, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('baris-dashboard-GUB-000006')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dashboard-admin-kosong-semua')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ringkasan-meta-admin')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Total 6 laporan · Baru 1 · Diterima 1 · Sedang ditangani 3 · Selesai 1'),
        findsOneWidget,
      );

      // Simulasi Admin membuka filter status lain di /admin/laporan (Diterima) lalu kembali ke Dashboard:
      // daftarBaruDashboard tidak boleh tertimpa menjadi 0.
      await cubit.muatDaftar(token: akun.token!, status: 'Diterima');
      await tester.pumpAndSettle();

      expect(cubit.state.daftar, hasLength(1));
      expect(cubit.state.daftar.single.kodeLaporan, 'GUB-000005');
      expect(cubit.state.daftarBaruDashboard, hasLength(1));
      expect(cubit.state.daftarBaruDashboard.single.kodeLaporan, 'GUB-000006');
      expect(
        find.byKey(const ValueKey('baris-dashboard-GUB-000006')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kompatibilitas kontrak lama (tanpa meta): Dashboard Admin tetap menampilkan tepat 1 Laporan Baru (GUB-000006)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdmin();
      SesiAkun.aktifkan(akun);
      final cubit = AdminLaporanCubit(
        apiService: _apiDistribusi6Laporan(sertakanMeta: false),
      );
      addTearDown(cubit.close);

      await tester.pumpWidget(
        BlocProvider<AdminLaporanCubit>.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DashboardAdmin(akun: akun),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(cubit.state.metaDaftar, isNull);
      expect(
        find.byKey(const ValueKey('ringkasan-meta-admin')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('baris-dashboard-GUB-000006')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('kartu-fokus-laporan-baru')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kegagalan API Laporan Baru tidak pernah ditampilkan sebagai antrean kosong (penuh maupun parsial)',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdmin();
      SesiAkun.aktifkan(akun);

      // 1) Gagal penuh (500) -> tampilkan panel galat, bukan kosong.
      final cubitGagalPenuh = AdminLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'https://gub.sikc.my.id',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Koneksi ke database gagal sementara.'}),
              500,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      );
      addTearDown(cubitGagalPenuh.close);

      await tester.pumpWidget(
        BlocProvider<AdminLaporanCubit>.value(
          value: cubitGagalPenuh,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DashboardAdmin(key: const ValueKey('gagal-penuh'), akun: akun),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('dashboard-admin-galat')), findsOneWidget);
      expect(find.text('Koneksi ke database gagal sementara.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('dashboard-admin-kosong-semua')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('kosong-laporan-baru')), findsNothing);

      // 2) Gagal parsial: Laporan Baru 500, sementara Balasan Klarifikasi 200 berisi 1 item ->
      // Bagian Laporan Baru harus menampilkan error + simbol "—", BUKAN "0" / "Semua laporan baru sudah ditinjau."
      final cubitGagalParsialBaru = AdminLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'https://gub.sikc.my.id',
          client: MockClient((req) async {
            if (req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
              return http.Response(
                jsonEncode({
                  'data': [
                    {
                      'id': 10,
                      'kode_laporan': 'GUB-000010',
                      'status': 'Menunggu klarifikasi',
                      'kategori_nama_snapshot': 'Tumpukan sampah',
                      'kecamatan': 'Coblong',
                      'patokan': 'Depan kampus',
                      'dibuat_pada_utc': '2026-12-28T01:00:00Z',
                      'ada_balasan_belum_ditinjau': true,
                      'menunggu_balasan_warga': false,
                      'klarifikasi_masuk_pada_utc': '2026-12-28T02:00:00Z',
                      'versi': 2,
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({'message': 'Gagal memuat antrean laporan baru.'}),
              500,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      );
      addTearDown(cubitGagalParsialBaru.close);

      await tester.pumpWidget(
        BlocProvider<AdminLaporanCubit>.value(
          value: cubitGagalParsialBaru,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DashboardAdmin(
              key: const ValueKey('gagal-parsial-baru'),
              akun: akun,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('galat-laporan-baru')), findsOneWidget);
      expect(find.byKey(const ValueKey('kosong-laporan-baru')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('kartu-fokus-laporan-baru')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('baris-dashboard-GUB-000010')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
