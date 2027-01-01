import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:tubes_glowupbandung_707012400107/cubit/admin_jadwal_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penjadwalan_admin_api.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _jpegUji(int r, int g, int b) {
  final gambar = img.Image(width: 48, height: 48);
  img.fill(gambar, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 85));
}

Map<String, Object?> _detailWargaSelesaiJson({
  String kode = 'GUB-000015',
  String? statusValidasi = 'VALID',
  bool sertakanUrlAfter = true,
}) {
  return {
    'data': {
      'id': 15,
      'kode_laporan': kode,
      'versi': 4,
      'status': 'Selesai',
      'kategori_id': 1,
      'kategori_nama_snapshot': 'Tumpukan sampah',
      'deskripsi': 'Laporan uji live 7B/7D yang sudah selesai.',
      'lokasi': {
        'latitude': -6.917474,
        'longitude': 107.609810,
        'kecamatan': 'Sumur Bandung',
        'alamat': 'Braga, Kec. Sumur Bandung, Kota Bandung',
        'patokan': 'Depan persimpangan Braga uji live 7B',
        'metode_lokasi': 'peta',
        'waktu_konfirmasi_lokasi_utc': '2026-12-23T12:00:00Z',
      },
      'dibuat_pada_utc': '2026-12-23T12:05:00Z',
      'selesai_pada_utc': '2026-12-23T13:20:00Z',
      'pelapor': {'id': 3, 'name': 'Warga Demo GUB'},
      'jenis_sampah': [
        {'id': 2, 'nama': 'Plastik', 'aktif': true},
      ],
      'foto': [
        {
          'slot': 1,
          'nama_berkas': 'foto_awal_1.jpg',
          'url': 'http://127.0.0.1:8015/api/warga/laporan/$kode/foto/1',
          'asal': 'galeri',
        },
      ],
      'penyelesaian': {
        'status_validasi': statusValidasi,
        'selesai_pada_utc': '2026-12-23T13:20:00Z',
        'waktu_pengambilan_utc': '2026-12-23T13:15:00Z',
        'catatan_penyelesaian': 'Penanganan uji live 7B selesai (metadata lokasi sintetis).',
        if (sertakanUrlAfter)
          'foto_after': {
            'url': 'http://127.0.0.1:8015/api/warga/laporan/$kode/foto-after',
          },
      },
    },
  };
}

Map<String, Object?> _detailJadwalAdminSelesaiJson({
  int jadwalId = 8,
  String kode = 'GUB-000015',
  String? statusValidasi = 'VALID',
}) {
  return {
    'data': {
      'id': jadwalId,
      'laporan_id': 15,
      'kode_laporan': kode,
      'status': 'Selesai',
      'status_laporan': 'Selesai',
      'mulai_utc': '2026-12-27T13:00:00Z',
      'selesai_utc': '2026-12-27T15:00:00Z',
      'selesai_pada_utc': '2026-12-23T13:20:00Z',
      'catatan': 'Jadwal uji live Tahap 7B.',
      'koordinator': {'user_id': 5, 'name': 'Petugas Demo GUB'},
      'anggota': [
        {
          'user_id': 5,
          'name': 'Petugas Demo GUB',
          'peran_operasional': 'driver',
          'peran_operasional_label': 'Driver',
          'peran_tugas': 'Koordinator',
          'is_koordinator': true,
        },
        {
          'user_id': 6,
          'name': 'Petugas Lapangan 2 GUB',
          'peran_operasional': 'petugas_angkut',
          'peran_operasional_label': 'Petugas Angkut',
          'peran_tugas': 'Anggota',
          'is_koordinator': false,
        },
      ],
      'lokasi': {
        'kecamatan': 'Sumur Bandung',
        'alamat': 'Braga, Kec. Sumur Bandung, Kota Bandung',
        'patokan': 'Depan persimpangan Braga uji live 7B',
        'latitude': -6.917474,
        'longitude': 107.609810,
      },
      'penyelesaian': {
        'status_validasi': statusValidasi,
        'selesai_pada_utc': '2026-12-23T13:20:00Z',
        'waktu_pengambilan_utc': '2026-12-23T13:15:00Z',
        'jarak_meter': 5.0,
        'akurasi_meter': 8.0,
        'catatan_penyelesaian': 'Penanganan uji live 7B selesai (metadata lokasi sintetis).',
        'foto_after': {
          'url': 'http://127.0.0.1:8015/api/admin/jadwal/$jadwalId/foto-after',
        },
      },
    },
  };
}

void main() {
  final jpegAwal = _jpegUji(180, 70, 50);
  final jpegAfter = _jpegUji(50, 170, 90);

  testWidgets(
    'Tahap 7D Warga (360px): Detail Laporan Warga menampilkan Selesai, waktu WIB, badge VALID, foto awal terpisah, dan mengunduh foto after dari GET /api/warga/laporan/{kode}/foto-after dengan Bearer header',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final afterAuthHeaders = <String?>[];
      final afterUrls = <String>[];

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/warga/laporan/GUB-000015' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(_detailWargaSelesaiJson()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000015/foto/1') {
          return http.Response.bytes(
            jpegAwal,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000015/foto-after') {
          afterAuthHeaders.add(req.headers['Authorization']);
          afterUrls.add(req.url.toString());
          return http.Response.bytes(
            jpegAfter,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final wargaCubit = WargaLaporanCubit(apiService: api);
      final akunWarga = AkunAktif.dariApi(
        id: 3,
        nama: 'Warga Demo GUB',
        email: 'warga@gub.test',
        peran: PeranAkun.warga,
        token: 'tok-warga-7d',
      );
      SesiAkun.aktifkan(akunWarga);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 15,
              kodeLaporan: 'GUB-000015',
              idWarga: 3,
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Foto after diunduh via endpoint Warga dengan Bearer token (bukan di URL)
      expect(afterAuthHeaders, ['Bearer tok-warga-7d']);
      expect(afterUrls.single, contains('/api/warga/laporan/GUB-000015/foto-after'));
      expect(afterUrls.single, isNot(contains('tok-warga-7d')));

      final scrollable = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;

      // Foto awal tetap bagian tersendiri
      await tester.scrollUntilVisible(
        find.text('Foto bukti laporan'),
        220,
        scrollable: scrollable,
      );
      expect(find.text('Foto bukti laporan'), findsOneWidget);

      // Panel Bukti Penyelesaian & Foto After terpisah di bawahnya
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('panel-hasil-selesai-api')),
        220,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
      expect(find.textContaining('20.20 WIB'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
        220,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('foto-after-tersimpan-api')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await wargaCubit.close();
    },
  );

  testWidgets(
    'Tahap 7D Admin (360px): Detail Jadwal Admin menampilkan Selesai, waktu WIB, badge VALID, jarak/akurasi, dan mengunduh foto after dari GET /api/admin/jadwal/{jadwalId}/foto-after dengan Bearer header',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final afterAuthHeaders = <String?>[];
      final afterUrls = <String>[];

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/jadwal/8' && req.method == 'GET') {
          return http.Response(
            jsonEncode(_detailJadwalAdminSelesaiJson()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/8/foto-after') {
          afterAuthHeaders.add(req.headers['Authorization']);
          afterUrls.add(req.url.toString());
          return http.Response.bytes(
            jpegAfter,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final jadwalCubit = AdminJadwalCubit(apiService: api);
      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-7d',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailJadwalAdminApi(akun: akunAdmin, jadwalId: 8),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(afterAuthHeaders, ['Bearer tok-admin-7d']);
      expect(afterUrls.single, contains('/api/admin/jadwal/8/foto-after'));
      expect(afterUrls.single, isNot(contains('tok-admin-7d')));

      final scrollable = find.descendant(
        of: find.byType(HalamanDetailJadwalAdminApi),
        matching: find.byType(Scrollable),
      ).first;

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('panel-hasil-selesai-api')),
        220,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('badge-after-valid')), findsOneWidget);
      expect(find.textContaining('20.20 WIB'), findsOneWidget);
      expect(find.textContaining('Jarak ke titik: 5.0 m'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
        220,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('foto-after-tersimpan-api')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await jadwalCubit.close();
    },
  );

  testWidgets(
    'Tahap 7D: badge VALID tidak muncul bila server tidak mengirim VALID, dan error 403 akses foto after tampil jelas',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/jadwal/8' && req.method == 'GET') {
          return http.Response(
            jsonEncode(_detailJadwalAdminSelesaiJson(statusValidasi: 'BELUM_DIVERIFIKASI')),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/8/foto-after') {
          return http.Response(
            jsonEncode({'message': 'Forbidden'}),
            403,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final jadwalCubit = AdminJadwalCubit(apiService: api);
      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-403',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailJadwalAdminApi(akun: akunAdmin, jadwalId: 8),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('panel-hasil-selesai-api')), findsOneWidget);
      expect(find.byKey(const ValueKey('badge-after-valid')), findsNothing);
      expect(find.byKey(const ValueKey('galat-unduh-foto-after-api')), findsOneWidget);
      expect(find.textContaining('ditolak'), findsOneWidget);

      await jadwalCubit.close();
    },
  );
}
