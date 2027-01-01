import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/beranda.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

Map<String, Object?> _itemWarga({
  required int id,
  required String kode,
  required String status,
  required String kategori,
  required String kecamatan,
  required String patokan,
  required String dibuatUtc,
}) => <String, Object?>{
  'id': id,
  'kode_laporan': kode,
  'status': status,
  'kategori_nama_snapshot': kategori,
  'kecamatan': kecamatan,
  'patokan': patokan,
  'dibuat_pada_utc': dibuatUtc,
};

AkunAktif _akunWargaUji() => AkunAktif.dariApi(
  id: 3,
  nama: 'Warga Demo GUB',
  email: 'warga@gub.test',
  peran: PeranAkun.warga,
  token: 'tok-warga-ui',
);

Widget _bungkusBeranda({
  required WargaLaporanCubit cubit,
  required ThemeMode themeMode,
  void Function(String? route)? onNavigasi,
}) {
  return BlocProvider<WargaLaporanCubit>.value(
    key: ObjectKey(cubit),
    value: cubit,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      onGenerateRoute: (settings) {
        if (settings.name == '/buat-laporan' ||
            settings.name == '/riwayat-laporan' ||
            settings.name == '/notifikasi') {
          onNavigasi?.call(settings.name);
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: Text('ROUTE:${settings.name}')),
          );
        }
        return MaterialPageRoute<void>(
          builder: (_) => Beranda(key: ObjectKey(cubit), idWarga: 3),
        );
      },
    ),
  );
}

void main() {
  tearDown(SesiAkun.keluar);

  testWidgets(
    'Dashboard Warga (desktop 1280px & sempit 360px, terang & gelap): Buat Laporan jadi aksi utama, Laporan Terbaru di bawahnya, kartu menampilkan jenis/lokasi/status + kode sekunder tanpa overflow',
    (tester) async {
      final akun = _akunWargaUji();
      SesiAkun.aktifkan(akun);

      final skenario = [
        (const Size(1280, 800), ThemeMode.light),
        (const Size(1280, 800), ThemeMode.dark),
        (const Size(360, 800), ThemeMode.light),
        (const Size(360, 800), ThemeMode.dark),
      ];

      for (final (ukuran, mode) in skenario) {
        tester.view.physicalSize = ukuran;
        tester.view.devicePixelRatio = 1.0;

        String? routeTujuan;
        final cubit = WargaLaporanCubit(
          apiService: GubApiService(
            baseUrl: 'http://127.0.0.1:8015',
            client: MockClient((req) async {
              if (req.url.path == '/api/warga/laporan') {
                return http.Response(
                  jsonEncode({
                    'data': [
                      _itemWarga(
                        id: 16,
                        kode: 'GUB-000016',
                        status: 'Baru',
                        kategori: 'Tumpukan sampah',
                        kecamatan: 'Sumur Bandung',
                        patokan: 'Depan persimpangan Braga uji 7C',
                        dibuatUtc: '2026-12-23T14:10:00Z',
                      ),
                      _itemWarga(
                        id: 15,
                        kode: 'GUB-000015',
                        status: 'Selesai',
                        kategori: 'Pembuangan ilegal',
                        kecamatan: 'Coblong',
                        patokan: 'Dekat taman Dago Atas',
                        dibuatUtc: '2026-12-23T13:15:00Z',
                      ),
                    ],
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }
              return http.Response('Not found', 404);
            }),
          ),
        );

        await tester.pumpWidget(
          _bungkusBeranda(
            cubit: cubit,
            themeMode: mode,
            onNavigasi: (route) => routeTujuan = route,
          ),
        );
        await tester.pumpAndSettle();

        // Aksi utama Buat Laporan berada di atas Laporan Terbaru dan nyaman ditekan (>= 44px).
        final posAksi = tester.getTopLeft(
          find.byKey(const ValueKey('tombol-buat-laporan-utama')),
        );
        final posTerbaru = tester.getTopLeft(find.text('Laporan Terbaru'));
        expect(posAksi.dy, lessThan(posTerbaru.dy));

        final ukuranTombol = tester.getSize(
          find.byKey(const ValueKey('tombol-buat-laporan-utama')),
        );
        expect(ukuranTombol.height, greaterThanOrEqualTo(44));

        // Header Laporan Terbaru bersih: tanpa badge total, tanpa teks '1 selesai', dan tampil 1 baris di 360px.
        expect(
          find.byKey(const ValueKey('badge-total-laporan-warga')),
          findsNothing,
        );
        expect(find.text('1 selesai'), findsNothing);
        final ukuranJudulTerbaru = tester.getSize(find.text('Laporan Terbaru'));
        expect(ukuranJudulTerbaru.height, lessThan(34));

        // Kartu menampilkan jenis, lokasi, status ('Menunggu verifikasi' untuk Baru, 'Selesai'), dan kode sekunder.
        expect(find.text('Tumpukan sampah'), findsOneWidget);
        expect(find.text('Pembuangan ilegal'), findsOneWidget);
        expect(
          find.text('Sumur Bandung · Depan persimpangan Braga uji 7C'),
          findsOneWidget,
        );
        expect(find.text('Menunggu verifikasi'), findsOneWidget);
        expect(find.text('Selesai'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('kode-sekunder-warga-GUB-000016')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('kode-sekunder-warga-GUB-000015')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Menekan Buat Laporan mengarah ke /buat-laporan.
        await tester.tap(
          find.byKey(const ValueKey('tombol-buat-laporan-utama')),
        );
        await tester.pumpAndSettle();
        expect(routeTujuan, '/buat-laporan');

        await cubit.close();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'Dashboard Warga (360px): state loading, kosong, pita klarifikasi, dan error tertangani jelas tanpa overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final akun = _akunWargaUji();
      SesiAkun.aktifkan(akun);

      // 1) Loading -> Kosong
      final tunda = Completer<http.Response>();
      final cubitKosong = WargaLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient((_) => tunda.future),
        ),
      );
      await tester.pumpWidget(
        _bungkusBeranda(cubit: cubitKosong, themeMode: ThemeMode.light),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('dashboard-warga-memuat')), findsOneWidget);

      tunda.complete(
        http.Response(
          jsonEncode({'data': <Object?>[]}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dashboard-warga-kosong')), findsOneWidget);
      await cubitKosong.close();

      // 2) Ada laporan Menunggu klarifikasi -> tampil pita klarifikasi
      final cubitKlarifikasi = WargaLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'data': [
                  _itemWarga(
                    id: 17,
                    kode: 'GUB-000017',
                    status: 'Menunggu klarifikasi',
                    kategori: 'Tumpukan sampah',
                    kecamatan: 'Bandung Wetan',
                    patokan: 'Depan Gedung Sate',
                    dibuatUtc: '2026-12-24T01:00:00Z',
                  ),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        _bungkusBeranda(cubit: cubitKlarifikasi, themeMode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pita-klarifikasi-warga')), findsOneWidget);
      expect(find.text('Menunggu klarifikasi'), findsOneWidget);
      await cubitKlarifikasi.close();

      // 3) Error penuh
      final cubitError = WargaLaporanCubit(
        apiService: GubApiService(
          baseUrl: 'http://127.0.0.1:8015',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Gagal terhubung ke server.'}),
              500,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        _bungkusBeranda(cubit: cubitError, themeMode: ThemeMode.light),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dashboard-warga-galat')), findsOneWidget);
      expect(find.text('Gagal terhubung ke server.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cubitError.close();
    },
  );
}
