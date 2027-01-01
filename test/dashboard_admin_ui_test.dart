import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/dashboard_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

Map<String, Object?> _jsonItemLaporan({
  required int id,
  required String kode,
  required String status,
  required String kategori,
  required String kecamatan,
  required String patokan,
  required String dibuatUtc,
  bool adaBalasanBelumDitinjau = false,
  bool menungguBalasanWarga = false,
  String? balasanMasukUtc,
}) => <String, Object?>{
  'id': id,
  'kode_laporan': kode,
  'status': status,
  'kategori_nama_snapshot': kategori,
  'kecamatan': kecamatan,
  'patokan': patokan,
  'dibuat_pada_utc': dibuatUtc,
  'ada_balasan_belum_ditinjau': adaBalasanBelumDitinjau,
  'menunggu_balasan_warga': menungguBalasanWarga,
  'klarifikasi_masuk_pada_utc': ?balasanMasukUtc,
  'versi': 1,
};

AkunAktif _akunAdminUji() => AkunAktif.dariApi(
  id: 2,
  nama: 'Admin Demo GUB',
  email: 'admin@gub.test',
  peran: PeranAkun.admin,
  token: 'tok-admin-ui',
);

Widget _bungkusDashboard({
  required AdminLaporanCubit cubit,
  required AkunAktif akun,
  required ThemeMode themeMode,
  void Function(Object? args)? onBukaRouteLaporan,
}) {
  return BlocProvider<AdminLaporanCubit>.value(
    key: ObjectKey(cubit),
    value: cubit,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      onGenerateRoute: (settings) {
        if (settings.name == '/admin/laporan') {
          onBukaRouteLaporan?.call(settings.arguments);
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: Text('DETAIL:${settings.arguments}'),
            ),
          );
        }
        return MaterialPageRoute<void>(
          builder: (_) => DashboardAdmin(key: ObjectKey(cubit), akun: akun),
        );
      },
    ),
  );
}

void main() {
  tearDown(SesiAkun.keluar);

  testWidgets(
    'Dashboard Admin (desktop 1280px & mode terang): fokus Laporan Baru dan Balasan Klarifikasi, hierarki baris laporan, dan CTA Tinjau Laporan',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdminUji();
      SesiAkun.aktifkan(akun);

      final api = GubApiService(
        baseUrl: 'http://127.0.0.1:8015',
        client: MockClient((req) async {
          if (req.url.path == '/api/admin/laporan' &&
              req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
            return http.Response(
              jsonEncode({
                'data': [
                  _jsonItemLaporan(
                    id: 19,
                    kode: 'GUB-000019',
                    status: 'Menunggu klarifikasi',
                    kategori: 'Pembuangan ilegal',
                    kecamatan: 'Coblong',
                    patokan: 'Dekat tikungan Jl. Dago Atas',
                    dibuatUtc: '2026-12-23T06:00:00Z',
                    adaBalasanBelumDitinjau: true,
                    menungguBalasanWarga: false,
                    balasanMasukUtc: '2026-12-24T01:15:00Z',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/api/admin/laporan' &&
              req.url.queryParameters['status'] == 'Baru') {
            return http.Response(
              jsonEncode({
                'data': [
                  _jsonItemLaporan(
                    id: 3,
                    kode: 'GUB-000003',
                    status: 'Baru',
                    kategori: 'Tumpukan sampah',
                    kecamatan: 'Sumur Bandung',
                    patokan: 'Depan gerbang taman uji live 4B1',
                    dibuatUtc: '2026-12-15T07:34:00Z',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('Not found', 404);
        }),
      );

      final cubit = AdminLaporanCubit(apiService: api);
      Object? argumenNavigasi;

      await tester.pumpWidget(
        _bungkusDashboard(
          cubit: cubit,
          akun: akun,
          themeMode: ThemeMode.light,
          onBukaRouteLaporan: (args) => argumenNavigasi = args,
        ),
      );
      await tester.pumpAndSettle();

      // Dua kartu fokus utama tampil jelas tanpa singkatan terpotong.
      expect(find.byKey(const ValueKey('kartu-fokus-laporan-baru')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('kartu-fokus-balasan-klarifikasi')),
        findsOneWidget,
      );
      expect(find.text('Laporan Baru'), findsWidgets);
      expect(find.text('Balasan Klarifikasi'), findsWidgets);

      // Baris laporan memuat jenis, lokasi, waktu WIB, status, kode sekunder, dan CTA Tinjau Laporan.
      expect(find.text('Tumpukan sampah'), findsOneWidget);
      expect(find.text('Pembuangan ilegal'), findsOneWidget);
      expect(
        find.text('Sumur Bandung · Depan gerbang taman uji live 4B1'),
        findsOneWidget,
      );
      expect(
        find.text('Coblong · Dekat tikungan Jl. Dago Atas'),
        findsOneWidget,
      );
      expect(find.text('15/12/2026 14:34 WIB'), findsOneWidget);
      expect(find.text('Balasan 24/12/2026 08:15 WIB'), findsOneWidget);
      expect(find.text('Baru'), findsOneWidget);
      expect(find.text('Klarifikasi masuk'), findsOneWidget);
      expect(find.byKey(const ValueKey('kode-sekunder-GUB-000003')), findsOneWidget);
      expect(find.byKey(const ValueKey('kode-sekunder-GUB-000019')), findsOneWidget);

      // Filter fokus: ketuk kartu Laporan Baru untuk memfokuskan antrean Laporan Baru saja.
      await tester.tap(find.byKey(const ValueKey('kartu-fokus-laporan-baru')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('baris-dashboard-GUB-000003')), findsOneWidget);
      expect(find.byKey(const ValueKey('baris-dashboard-GUB-000019')), findsNothing);
      expect(find.byKey(const ValueKey('reset-fokus-dashboard')), findsOneWidget);

      // CTA Tinjau Laporan membuka detail laporan dengan kode tepat.
      await tester.tap(find.byKey(const ValueKey('tombol-tinjau-GUB-000003')));
      await tester.pumpAndSettle();
      expect(
        argumenNavigasi,
        equals(<String, Object?>{'idLaporan': 3, 'kodeLaporan': 'GUB-000003'}),
      );
      expect(tester.takeException(), isNull);

      await cubit.close();
    },
  );

  testWidgets(
    'Dashboard Admin (layar sempit 360px & mode gelap): tampil bersih tanpa overflow saat Laporan Baru terisi dan Balasan Klarifikasi kosong',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdminUji();
      SesiAkun.aktifkan(akun);

      final api = GubApiService(
        baseUrl: 'http://127.0.0.1:8015',
        client: MockClient((req) async {
          if (req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
            return http.Response(
              jsonEncode({'data': <Object?>[]}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': [
                _jsonItemLaporan(
                  id: 3,
                  kode: 'GUB-000003',
                  status: 'Baru',
                  kategori: 'Tumpukan sampah',
                  kecamatan: 'Sumur Bandung',
                  patokan: 'Depan gerbang taman uji live 4B1',
                  dibuatUtc: '2026-12-15T07:34:00Z',
                ),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final cubit = AdminLaporanCubit(apiService: api);

      await tester.pumpWidget(
        _bungkusDashboard(
          cubit: cubit,
          akun: akun,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('bagian-laporan-baru')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-tinjau-GUB-000003')), findsOneWidget);
      expect(find.byKey(const ValueKey('kosong-balasan-klarifikasi')), findsOneWidget);

      // Penekanan kartu berisi (Laporan Baru = 3) harus berbeda dari kartu kosong (Balasan = 0).
      final cardBaru = tester.widget<Card>(
        find.descendant(
          of: find.byKey(const ValueKey('kartu-fokus-laporan-baru')),
          matching: find.byType(Card),
        ),
      );
      final cardBalasanKosong = tester.widget<Card>(
        find.descendant(
          of: find.byKey(const ValueKey('kartu-fokus-balasan-klarifikasi')),
          matching: find.byType(Card),
        ),
      );
      expect(cardBaru.color, isNot(equals(cardBalasanKosong.color)));

      // Tombol Tinjau Laporan tetap nyaman ditekan (>= 44px tinggi sentuh).
      final ukuranTombol = tester.getSize(
        find.byKey(const ValueKey('tombol-tinjau-GUB-000003')),
      );
      expect(ukuranTombol.height, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);

      await cubit.close();
    },
  );

  testWidgets(
    'Dashboard Admin (lebar 360px, terang & gelap, saat ada Balasan Klarifikasi masuk): Balasan Klarifikasi diprioritaskan di atas Laporan Baru, tombol Tinjau Laporan >= 44px, tanpa overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdminUji();
      SesiAkun.aktifkan(akun);

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final api = GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((req) async {
            if (req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
              return http.Response(
                jsonEncode({
                  'data': [
                    _jsonItemLaporan(
                      id: 19,
                      kode: 'GUB-000019',
                      status: 'Menunggu klarifikasi',
                      kategori: 'Pembuangan ilegal',
                      kecamatan: 'Coblong',
                      patokan: 'Dekat tikungan Jl. Dago Atas',
                      dibuatUtc: '2026-12-23T06:00:00Z',
                      adaBalasanBelumDitinjau: true,
                      menungguBalasanWarga: false,
                      balasanMasukUtc: '2026-12-24T01:15:00Z',
                    ),
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'data': [
                  _jsonItemLaporan(
                    id: 3,
                    kode: 'GUB-000003',
                    status: 'Baru',
                    kategori: 'Tumpukan sampah',
                    kecamatan: 'Sumur Bandung',
                    patokan: 'Depan gerbang taman uji live 4B1',
                    dibuatUtc: '2026-12-15T07:34:00Z',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        final cubit = AdminLaporanCubit(apiService: api);
        await tester.pumpWidget(
          _bungkusDashboard(cubit: cubit, akun: akun, themeMode: mode),
        );
        await tester.pumpAndSettle();

        final posBalasan = tester.getTopLeft(
          find.byKey(const ValueKey('bagian-balasan-klarifikasi')),
        );
        final posBaru = tester.getTopLeft(
          find.byKey(const ValueKey('bagian-laporan-baru')),
        );
        expect(posBalasan.dy, lessThan(posBaru.dy));

        final ukuranTombolBalasan = tester.getSize(
          find.byKey(const ValueKey('tombol-tinjau-GUB-000019')),
        );
        expect(ukuranTombolBalasan.height, greaterThanOrEqualTo(44));
        expect(find.text('Klarifikasi masuk'), findsOneWidget);
        expect(find.byKey(const ValueKey('kode-sekunder-GUB-000019')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await cubit.close();
      }
    },
  );

  testWidgets(
    'Dashboard Admin: state loading, kosong, error penuh, dan error parsial balasan tertangani jelas',
    (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunAdminUji();
      SesiAkun.aktifkan(akun);

      // 1) Loading awal
      final tunda = Completer<http.Response>();
      final cubitLoading = AdminLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((_) => tunda.future),
        ),
      );
      await tester.pumpWidget(
        _bungkusDashboard(
          cubit: cubitLoading,
          akun: akun,
          themeMode: ThemeMode.light,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('dashboard-admin-memuat')), findsOneWidget);

      // Selesaikan agar menjadi state kosong
      tunda.complete(
        http.Response(
          jsonEncode({'data': <Object?>[]}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dashboard-admin-kosong-semua')),
        findsOneWidget,
      );
      await cubitLoading.close();

      // 2) Error penuh
      final cubitError = AdminLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Server sibuk sementara.'}),
              500,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        _bungkusDashboard(
          cubit: cubitError,
          akun: akun,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dashboard-admin-galat')), findsOneWidget);
      expect(find.text('Server sibuk sementara.'), findsOneWidget);
      await cubitError.close();

      // 3) Error parsial pada Balasan Klarifikasi sementara Laporan Baru berhasil
      final cubitParsial = AdminLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((req) async {
            if (req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
              return http.Response(
                jsonEncode({'message': 'Gagal memuat balasan klarifikasi.'}),
                500,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'data': [
                  _jsonItemLaporan(
                    id: 3,
                    kode: 'GUB-000003',
                    status: 'Baru',
                    kategori: 'Tumpukan sampah',
                    kecamatan: 'Sumur Bandung',
                    patokan: 'Depan gerbang taman uji live 4B1',
                    dibuatUtc: '2026-12-15T07:34:00Z',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      );
      await tester.pumpWidget(
        _bungkusDashboard(
          cubit: cubitParsial,
          akun: akun,
          themeMode: ThemeMode.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('baris-dashboard-GUB-000003')), findsOneWidget);
      expect(find.byKey(const ValueKey('galat-balasan-klarifikasi')), findsOneWidget);
      expect(find.text('Gagal memuat balasan klarifikasi.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cubitParsial.close();
    },
  );
}
