import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/petugas_penugasan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/dashboard_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/pages/kamera_foto.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penugasan_petugas_api.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _jpegUji(int r, int g, int b) {
  final gambar = img.Image(width: 64, height: 64);
  img.fill(gambar, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 85));
}

class _PemantauPosisiUji
    implements LayananPosisiPengambilan, PemantauPosisiPengambilan {
  _PemantauPosisiUji(this.posisiBerikutnya);

  LokasiPengambilan Function() posisiBerikutnya;

  @override
  Future<LokasiPengambilan> cari() async => posisiBerikutnya();

  @override
  Stream<LokasiPengambilan> pantau() =>
      Stream<LokasiPengambilan>.value(posisiBerikutnya());
}

void main() {
  final jpegAwal = _jpegUji(175, 80, 60);
  final jpegAfter1 = _jpegUji(40, 150, 110);
  final jpegAfter2 = _jpegUji(30, 120, 210);
  const targetLat = -6.917474;
  const targetLon = 107.609810;

  Future<void> tungguIsolateFoto(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> gulirKe(
    WidgetTester tester,
    Finder scrollable,
    Finder target, {
    double arah = 220,
  }) async {
    if (target.evaluate().isEmpty) {
      try {
        await tester.scrollUntilVisible(target, arah, scrollable: scrollable);
      } on StateError {
        await tester.scrollUntilVisible(target, -arah, scrollable: scrollable);
      }
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Alur end-to-end Petugas (jarak ~8 m, akurasi 106 m) -> Admin filter & setujui_bukti -> Warga melihat Selesai + Disetujui Admin + foto after',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var statusLaporan = 'Sedang ditangani';
      var statusJadwal = 'Sedang ditangani';
      String? statusValidasiAfter;
      int? fotoIdAktif;
      var catatanAdmin = '';
      var fotoAfterPerluVerifikasi = false;
      final adminQueryHistory = <String>[];
      final verifikasiRequests = <Map<String, Object?>>[];
      final fotoAuthHeaders = <String, String?>{};

      Map<String, Object?> buatPenugasanPetugasJson() => {
        'id': 20,
        'jadwal_id': 20,
        'laporan_id': 20,
        'kode_laporan': 'GUB-000020',
        'status': statusJadwal,
        'status_laporan': statusLaporan,
        'mulai_utc': '2026-12-29T02:00:00Z',
        'selesai_utc': '2026-12-29T04:00:00Z',
        'peran_saya': 'Koordinator',
        'peran_operasional': 'petugas_angkut',
        'peran_operasional_label': 'Petugas Angkut',
        'koordinator': {'user_id': 8, 'name': 'Petugas Demo GUB'},
        'lokasi_penugasan': {
          'kecamatan': 'Sumur Bandung',
          'alamat': 'Jl. Braga No. 10, Kec. Sumur Bandung, Kota Bandung',
          'patokan': 'Depan trotoar Braga',
          'latitude': targetLat,
          'longitude': targetLon,
        },
        'anggota': [
          {
            'user_id': 8,
            'name': 'Petugas Demo GUB',
            'peran_operasional': 'petugas_angkut',
            'peran_operasional_label': 'Petugas Angkut',
            'peran_tugas': 'Koordinator',
            'is_koordinator': true,
          },
        ],
        'laporan': {
          'id': 20,
          'kode_laporan': 'GUB-000020',
          'deskripsi': 'Tumpukan sampah plastik di Braga.',
        },
        'foto_awal': const <Object>[],
        if (fotoIdAktif != null)
          'foto_after': {
            'id': fotoIdAktif,
            'status_validasi': statusValidasiAfter,
            'latitude': -6.917546,
            'longitude': 107.609810,
            'jarak_meter': 8.0,
            'akurasi_meter': 106.0,
            'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
            'catatan_penyelesaian': 'Sampah sudah diangkut bersih.',
            'catatan_admin': catatanAdmin,
            'url': 'http://127.0.0.1:8015/api/petugas/penugasan/20/foto-after',
          },
      };

      Map<String, Object?> buatDetailAdminJson() => {
        'id': 20,
        'kode_laporan': 'GUB-000020',
        'versi': 3,
        'status': statusLaporan,
        'kategori_id': 1,
        'kategori_nama_snapshot': 'Tumpukan sampah',
        'deskripsi': 'Tumpukan sampah plastik di Braga.',
        'lokasi': {
          'latitude': targetLat,
          'longitude': targetLon,
          'kecamatan': 'Sumur Bandung',
          'alamat': 'Jl. Braga No. 10, Kec. Sumur Bandung, Kota Bandung',
          'patokan': 'Depan trotoar Braga',
          'metode_lokasi': 'peta',
          'waktu_konfirmasi_lokasi_utc': '2026-12-29T01:00:00Z',
        },
        'dibuat_pada_utc': '2026-12-29T01:05:00Z',
        if (statusLaporan == 'Selesai')
          'selesai_pada_utc': '2026-12-29T02:35:00Z',
        'foto_after_perlu_verifikasi': fotoAfterPerluVerifikasi,
        'pelapor': {'id': 3, 'name': 'Warga Demo GUB'},
        'jenis_sampah': [
          {'id': 2, 'nama': 'Plastik', 'aktif': true},
        ],
        'foto': [
          {
            'slot': 1,
            'nama_berkas': 'awal_1.jpg',
            'url': 'http://127.0.0.1:8015/api/admin/laporan/GUB-000020/foto/1',
            'asal': 'galeri',
          },
        ],
        'jadwal_aktif': {
          'id': 20,
          'laporan_id': 20,
          'kode_laporan': 'GUB-000020',
          'status': statusJadwal,
          'status_laporan': statusLaporan,
          'mulai_utc': '2026-12-29T02:00:00Z',
          'selesai_utc': '2026-12-29T04:00:00Z',
          'koordinator': {'user_id': 8, 'name': 'Petugas Demo GUB'},
          'anggota': [
            {
              'user_id': 8,
              'name': 'Petugas Demo GUB',
              'peran_operasional': 'petugas_angkut',
              'peran_operasional_label': 'Petugas Angkut',
              'peran_tugas': 'Koordinator',
              'is_koordinator': true,
            },
          ],
        },
        if (fotoIdAktif != null)
          'foto_after': {
            'id': fotoIdAktif,
            'status_validasi': statusValidasiAfter,
            'latitude': -6.917546,
            'longitude': 107.609810,
            'jarak_meter': 8.0,
            'akurasi_meter': 106.0,
            'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
            'catatan_penyelesaian': 'Sampah sudah diangkut bersih.',
            'catatan_admin': catatanAdmin,
            'url': 'http://127.0.0.1:8015/api/admin/jadwal/20/foto-after',
          },
        if (fotoIdAktif != null)
          'riwayat_foto_after': [
            {
              'id': fotoIdAktif,
              'status_validasi': statusValidasiAfter,
              'jarak_meter': 8.0,
              'akurasi_meter': 106.0,
              'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
              'catatan_penyelesaian': 'Sampah sudah diangkut bersih.',
              'catatan_admin': catatanAdmin,
              'url':
                  'http://127.0.0.1:8015/api/admin/jadwal/20/foto-after?foto_id=$fotoIdAktif',
            },
          ],
      };

      Map<String, Object?> buatDetailWargaJson() => {
        'id': 20,
        'kode_laporan': 'GUB-000020',
        'versi': 3,
        'status': statusLaporan,
        'kategori_id': 1,
        'kategori_nama_snapshot': 'Tumpukan sampah',
        'deskripsi': 'Tumpukan sampah plastik di Braga.',
        'lokasi': {
          'latitude': targetLat,
          'longitude': targetLon,
          'kecamatan': 'Sumur Bandung',
          'alamat': 'Jl. Braga No. 10, Kec. Sumur Bandung, Kota Bandung',
          'patokan': 'Depan trotoar Braga',
          'metode_lokasi': 'peta',
          'waktu_konfirmasi_lokasi_utc': '2026-12-29T01:00:00Z',
        },
        'dibuat_pada_utc': '2026-12-29T01:05:00Z',
        if (statusLaporan == 'Selesai')
          'selesai_pada_utc': '2026-12-29T02:35:00Z',
        'pelapor': {'id': 3, 'name': 'Warga Demo GUB'},
        'jenis_sampah': [
          {'id': 2, 'nama': 'Plastik', 'aktif': true},
        ],
        'foto': [
          {
            'slot': 1,
            'nama_berkas': 'awal_1.jpg',
            'url': 'http://127.0.0.1:8015/api/warga/laporan/GUB-000020/foto/1',
            'asal': 'galeri',
          },
        ],
        'jadwal_aktif': {
          'id': 20,
          'kode_laporan': 'GUB-000020',
          'status': statusJadwal,
          'mulai_utc': '2026-12-29T02:00:00Z',
          'selesai_utc': '2026-12-29T04:00:00Z',
        },
        // Selama menunggu tinjauan Admin, foto_after pada API Warga bernilai null!
        'foto_after': statusLaporan == 'Selesai'
            ? {
                'id': fotoIdAktif,
                'status_validasi': statusValidasiAfter,
                'selesai_pada_utc': '2026-12-29T02:35:00Z',
                'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
                'url':
                    'http://127.0.0.1:8015/api/warga/laporan/GUB-000020/foto-after',
              }
            : null,
      };

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/20' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': buatPenugasanPetugasJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/20/selesai' &&
            req.method == 'POST') {
          fotoIdAktif = 2;
          statusValidasiAfter = 'Perlu Verifikasi Lokasi';
          fotoAfterPerluVerifikasi = true;
          // Jadwal tetap Sedang ditangani!
          statusJadwal = 'Sedang ditangani';
          statusLaporan = 'Sedang ditangani';
          return http.Response(
            jsonEncode({
              'message': 'Bukti terkirim, menunggu tinjauan Admin.',
              'data': buatPenugasanPetugasJson(),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan' && req.method == 'GET') {
          adminQueryHistory.add(req.url.query);
          final hanyaAfter =
              req.url.queryParameters['foto_after_perlu_verifikasi'] == '1';
          return http.Response(
            jsonEncode({
              'data': (hanyaAfter && fotoAfterPerluVerifikasi)
                  ? [
                      {
                        'id': 20,
                        'kode_laporan': 'GUB-000020',
                        'status': statusLaporan,
                        'kecamatan': 'Sumur Bandung',
                        'patokan': 'Depan trotoar Braga',
                        'kategori_nama_snapshot': 'Tumpukan sampah',
                        'dibuat_pada_utc': '2026-12-29T01:05:00Z',
                        'foto_after_perlu_verifikasi': true,
                      },
                    ]
                  : const <Object>[],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000020' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': buatDetailAdminJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/20/foto-after/verifikasi' &&
            req.method == 'POST') {
          final bodyMap = (jsonDecode(req.body) as Map).cast<String, Object?>();
          verifikasiRequests.add(bodyMap);
          statusValidasiAfter = 'Disetujui Admin';
          catatanAdmin = (bodyMap['catatan'] as String?) ?? '';
          fotoAfterPerluVerifikasi = false;
          statusJadwal = 'Selesai';
          statusLaporan = 'Selesai';
          return http.Response(
            jsonEncode({
              'message': 'Bukti foto after disetujui Admin.',
              'data': {
                'laporan': {
                  'id': 20,
                  'kode_laporan': 'GUB-000020',
                  'status': 'Selesai',
                  'versi': 4,
                  'selesai_pada_utc': '2026-12-29T02:35:00Z',
                  'foto_after_perlu_verifikasi': false,
                },
                'jadwal': {
                  'id': 20,
                  'laporan_id': 20,
                  'kode_laporan': 'GUB-000020',
                  'status': 'Selesai',
                  'status_laporan': 'Selesai',
                  'mulai_utc': '2026-12-29T02:00:00Z',
                  'selesai_utc': '2026-12-29T04:00:00Z',
                  'selesai_pada_utc': '2026-12-29T02:35:00Z',
                },
                'foto_after': {
                  'id': 2,
                  'status_validasi': 'Disetujui Admin',
                  'jarak_meter': 8.0,
                  'akurasi_meter': 106.0,
                  'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
                  'selesai_pada_utc': '2026-12-29T02:35:00Z',
                  'catatan_admin': catatanAdmin,
                  'url': 'http://127.0.0.1:8015/api/admin/jadwal/20/foto-after',
                },
                'riwayat_foto_after': [
                  {
                    'id': 2,
                    'status_validasi': 'Disetujui Admin',
                    'jarak_meter': 8.0,
                    'akurasi_meter': 106.0,
                    'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
                    'url':
                        'http://127.0.0.1:8015/api/admin/jadwal/20/foto-after?foto_id=2',
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000020' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': buatDetailWargaJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/foto/1')) {
          fotoAuthHeaders[req.url.toString()] = req.headers['Authorization'];
          return http.Response.bytes(
            jpegAwal,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path.endsWith('/foto-after')) {
          fotoAuthHeaders[req.url.toString()] = req.headers['Authorization'];
          return http.Response.bytes(
            jpegAfter1,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final waktuJepret = DateTime.utc(2026, 12, 29, 2, 20, 0);

      // 1) PETUGAS: jarak ~8 m, akurasi 106 m -> tetap bisa kirim -> Perlu Verifikasi Lokasi
      final petugasCubit = PetugasPenugasanCubit(apiService: api);
      addTearDown(petugasCubit.close);
      final akunPetugas = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Demo GUB',
        email: 'petugas@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-20',
      );
      SesiAkun.aktifkan(akunPetugas);

      final pemantau106m = _PemantauPosisiUji(
        () => (
          posisi: PosisiPengambilan(
            latitude: -6.917546, // ~8 m dari -6.917474
            longitude: 107.609810,
            akurasiMeter: 106.0,
            waktuUtc: waktuJepret,
          ),
          alasan: null,
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: petugasCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akunPetugas,
              jadwalId: 20,
              layananPosisi: pemantau106m,
              sekarangUtc: () => waktuJepret,
              pembukaKamera: (ctx) => Navigator.of(ctx).push<HasilKamera>(
                MaterialPageRoute(
                  builder: (_) => HalamanKameraFoto(
                    slot: 1,
                    layananPosisi: pemantau106m,
                    judulKhusus: 'Foto After · GUB-000020',
                    awalanNamaBerkas: 'gub_after',
                    batasAkurasiMaksMeter: 15.0,
                    batasRadiusMeter: 25.0,
                    latitudeTarget: targetLat,
                    longitudeTarget: targetLon,
                    sekarangUtc: () => waktuJepret,
                    pengambilFotoUji: () async => jpegAfter1,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final petugasScroll = find
          .descendant(
            of: find.byType(HalamanDetailPenugasanPetugasApi),
            matching: find.byType(Scrollable),
          )
          .first;

      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('tombol-buka-kamera-after')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('±106,0 m'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tombol-jepret-kamera')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      // Jarak ~8 m dan akurasi 106 m tampil sebagai info, tombol Kirim Bukti Foto After AKTIF!
      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('tombol-kirim-selesai-api')),
      );
      expect(find.textContaining('±106,0 m'), findsWidgets);
      expect(find.textContaining('Jarak 8,0 m'), findsOneWidget);
      expect(find.text('Kirim Bukti Foto After'), findsOneWidget);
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

      // Setelah kirim: banner menunggu tinjauan Admin tampil, jadwal tetap Sedang ditangani,
      // dan tombol kamera/kirim dikunci!
      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('banner-menunggu-tinjauan-admin-after')),
        arah: -220,
      );
      expect(
        find.text('Bukti terkirim, menunggu tinjauan Admin'),
        findsOneWidget,
      );
      expect(find.textContaining('Sedang ditangani'), findsWidgets);
      expect(find.byKey(const ValueKey('tombol-buka-kamera-after')), findsNothing);
      expect(find.byKey(const ValueKey('tombol-kirim-selesai-api')), findsNothing);

      // 2) WARGA (sebelum Admin setujui): status Sedang ditangani, foto_after null -> panel bukti final tidak tampil
      final wargaCubit = WargaLaporanCubit(apiService: api);
      addTearDown(wargaCubit.close);
      final akunWarga = AkunAktif.dariApi(
        id: 3,
        nama: 'Warga Demo GUB',
        email: 'warga@gub.test',
        peran: PeranAkun.warga,
        token: 'tok-warga-20',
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
              idLaporan: 20,
              kodeLaporan: 'GUB-000020',
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sedang ditangani'), findsWidgets);
      expect(find.byKey(const ValueKey('panel-hasil-selesai-api')), findsNothing);

      // 3) ADMIN: filter foto_after_perlu_verifikasi=1, buka detail, lihat bukti privat, dan Setujui Bukti
      final adminCubit = AdminLaporanCubit(apiService: api);
      addTearDown(adminCubit.close);
      final akunAdmin = AkunAktif.dariApi(
        id: 1,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-20',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
          ],
          child: MaterialApp(
            home: DashboardAdmin(akun: akunAdmin, daftarLengkap: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('tab-admin-foto-after-verifikasi')),
      );
      await tester.pumpAndSettle();

      expect(
        adminQueryHistory,
        contains('foto_after_perlu_verifikasi=1'),
      );
      expect(find.text('GUB-000020'), findsOneWidget);
      expect(find.text('Tinjau Bukti Foto After'), findsOneWidget);

      await tester.tap(find.text('Tinjau Bukti Foto After'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('panel-tinjauan-foto-after-admin')),
        findsOneWidget,
      );
      expect(
        fotoAuthHeaders['http://127.0.0.1:8015/api/admin/jadwal/20/foto-after'],
        'Bearer tok-admin-20',
      );
      expect(
        fotoAuthHeaders[
            'http://127.0.0.1:8015/api/admin/jadwal/20/foto-after?foto_id=2'],
        'Bearer tok-admin-20',
      );
      expect(find.textContaining('Depan trotoar Braga'), findsWidgets);
      expect(find.byKey(const ValueKey('riwayat-foto-after-admin')), findsOneWidget);

      // Admin klik Setujui Bukti (catatan opsional kosong)
      final adminScroll = find
          .descendant(
            of: find.byType(DashboardAdmin),
            matching: find.byType(Scrollable),
          )
          .first;
      await gulirKe(
        tester,
        adminScroll,
        find.byKey(const ValueKey('tombol-setujui-foto-after-admin')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-setujui-foto-after-admin')),
      );
      await tester.pumpAndSettle();

      expect(verifikasiRequests, [
        {'foto_id': 2, 'keputusan': 'setujui_bukti', 'catatan': ''},
      ]);
      expect(
        find.byKey(const ValueKey('badge-after-disetujui-admin')),
        findsOneWidget,
      );

      // 4) WARGA muat ulang -> kini melihat status Selesai, Disetujui Admin, dan foto after privat!
      SesiAkun.aktifkan(akunWarga);
      await wargaCubit.muatDetail(
        token: 'tok-warga-20',
        kodeLaporan: 'GUB-000020',
        fallbackNamaWarga: 'Warga Demo GUB',
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              key: ValueKey('detail-warga-setelah-disetujui'),
              idLaporan: 20,
              kodeLaporan: 'GUB-000020',
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Selesai'), findsWidgets);
      final wargaScroll = find
          .descendant(
            of: find.byKey(
              const PageStorageKey('ringkasan-laporan-GUB-000020'),
            ),
            matching: find.byType(Scrollable),
          )
          .first;
      await gulirKe(
        tester,
        wargaScroll,
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
      );
      expect(
        find.byKey(const ValueKey('badge-after-disetujui-admin')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('foto-after-tersimpan-api')),
        findsOneWidget,
      );
      expect(
        fotoAuthHeaders[
            'http://127.0.0.1:8015/api/warga/laporan/GUB-000020/foto-after'],
        'Bearer tok-warga-20',
      );
    },
  );

  testWidgets(
    'Alur Minta Foto Ulang -> Koordinator lihat catatan_admin & kirim pengganti -> Admin dengan foto lama mendapat 409 stale_foto_after tanpa kirim ulang otomatis dan melihat foto pengganti',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var fotoIdAktif = 2;
      var statusValidasiAktif = 'Perlu Verifikasi Lokasi';
      var catatanAdminAktif = '';
      var postVerifikasiCount = 0;
      final recordedIdemKeys = <String?>[];
      var keySeq = 0;

      Map<String, Object?> detailAdminJson() => {
        'id': 21,
        'kode_laporan': 'GUB-000021',
        'versi': 3,
        'status': 'Sedang ditangani',
        'kategori_id': 1,
        'kategori_nama_snapshot': 'Tumpukan sampah',
        'deskripsi': 'Sampah di pinggir jalan.',
        'lokasi': {
          'latitude': targetLat,
          'longitude': targetLon,
          'kecamatan': 'Sumur Bandung',
          'alamat': 'Jl. Asia Afrika, Kota Bandung',
          'patokan': 'Depan halte bus',
          'metode_lokasi': 'peta',
          'waktu_konfirmasi_lokasi_utc': '2026-12-29T01:00:00Z',
        },
        'dibuat_pada_utc': '2026-12-29T01:05:00Z',
        'foto_after_perlu_verifikasi':
            statusValidasiAktif == 'Perlu Verifikasi Lokasi',
        'pelapor': {'id': 3, 'name': 'Warga Demo GUB'},
        'jenis_sampah': const <Object>[],
        'foto': const <Object>[],
        'jadwal_aktif': {
          'id': 21,
          'laporan_id': 21,
          'kode_laporan': 'GUB-000021',
          'status': 'Sedang ditangani',
          'status_laporan': 'Sedang ditangani',
          'mulai_utc': '2026-12-29T02:00:00Z',
          'selesai_utc': '2026-12-29T04:00:00Z',
        },
        'foto_after': {
          'id': fotoIdAktif,
          'status_validasi': statusValidasiAktif,
          'jarak_meter': 7.5,
          'akurasi_meter': 95.0,
          'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
          'catatan_admin': catatanAdminAktif,
          'url':
              'http://127.0.0.1:8015/api/admin/jadwal/21/foto-after?foto_id=$fotoIdAktif',
        },
        'riwayat_foto_after': [
          {
            'id': 2,
            'status_validasi': fotoIdAktif == 2
                ? statusValidasiAktif
                : 'Diminta Foto Ulang',
            'jarak_meter': 7.5,
            'akurasi_meter': 95.0,
            'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
            'catatan_admin': catatanAdminAktif,
            'url':
                'http://127.0.0.1:8015/api/admin/jadwal/21/foto-after?foto_id=2',
          },
          if (fotoIdAktif == 3)
            {
              'id': 3,
              'status_validasi': 'Perlu Verifikasi Lokasi',
              'jarak_meter': 6.0,
              'akurasi_meter': 80.0,
              'waktu_pengambilan_utc': '2026-12-29T02:30:00Z',
              'url':
                  'http://127.0.0.1:8015/api/admin/jadwal/21/foto-after?foto_id=3',
            },
        ],
      };

      Map<String, Object?> penugasanPetugasJson() => {
        'id': 21,
        'jadwal_id': 21,
        'laporan_id': 21,
        'kode_laporan': 'GUB-000021',
        'status': 'Sedang ditangani',
        'status_laporan': 'Sedang ditangani',
        'mulai_utc': '2026-12-29T02:00:00Z',
        'selesai_utc': '2026-12-29T04:00:00Z',
        'peran_saya': 'Koordinator',
        'koordinator': {'user_id': 8, 'name': 'Petugas Demo GUB'},
        'lokasi_penugasan': {
          'kecamatan': 'Sumur Bandung',
          'alamat': 'Jl. Asia Afrika, Kota Bandung',
          'patokan': 'Depan halte bus',
          'latitude': targetLat,
          'longitude': targetLon,
        },
        'anggota': [
          {
            'user_id': 8,
            'name': 'Petugas Demo GUB',
            'peran_tugas': 'Koordinator',
            'is_koordinator': true,
          },
        ],
        'foto_awal': const <Object>[],
        'foto_after': {
          'id': fotoIdAktif,
          'status_validasi': statusValidasiAktif,
          'jarak_meter': 7.5,
          'akurasi_meter': 95.0,
          'waktu_pengambilan_utc': '2026-12-29T02:20:00Z',
          'catatan_admin': catatanAdminAktif,
          'url': 'http://127.0.0.1:8015/api/petugas/penugasan/21/foto-after',
        },
      };

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/laporan/GUB-000021' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': detailAdminJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/21/foto-after/verifikasi' &&
            req.method == 'POST') {
          postVerifikasiCount++;
          final bodyMap = (jsonDecode(req.body) as Map).cast<String, Object?>();
          final fotoIdKirim = bodyMap['foto_id'] as int;
          if (fotoIdKirim != fotoIdAktif) {
            return http.Response(
              jsonEncode({
                'conflict_code': 'stale_foto_after',
                'message':
                    'Bukti foto after #2 sudah terganti oleh bukti terbaru #3.',
              }),
              409,
              headers: {'content-type': 'application/json'},
            );
          }
          statusValidasiAktif = 'Diminta Foto Ulang';
          catatanAdminAktif = (bodyMap['catatan'] as String?) ?? '';
          return http.Response(
            jsonEncode({
              'message': 'Permintaan foto ulang dikirim.',
              'data': {
                'laporan': {
                  'id': 21,
                  'kode_laporan': 'GUB-000021',
                  'status': 'Sedang ditangani',
                  'versi': 4,
                  'foto_after_perlu_verifikasi': false,
                },
                'jadwal': {
                  'id': 21,
                  'kode_laporan': 'GUB-000021',
                  'status': 'Sedang ditangani',
                  'status_laporan': 'Sedang ditangani',
                  'mulai_utc': '2026-12-29T02:00:00Z',
                  'selesai_utc': '2026-12-29T04:00:00Z',
                },
                'foto_after': {
                  'id': 2,
                  'status_validasi': 'Diminta Foto Ulang',
                  'catatan_admin': catatanAdminAktif,
                  'url':
                      'http://127.0.0.1:8015/api/admin/jadwal/21/foto-after?foto_id=2',
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/21' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': penugasanPetugasJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/21/selesai' &&
            req.method == 'POST') {
          recordedIdemKeys.add(req.headers['Idempotency-Key']);
          fotoIdAktif = 3;
          statusValidasiAktif = 'Perlu Verifikasi Lokasi';
          return http.Response(
            jsonEncode({'message': 'Bukti pengganti diterima.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/foto-after')) {
          final isFoto3 = req.url.queryParameters['foto_id'] == '3';
          return http.Response.bytes(
            isFoto3 ? jpegAfter2 : jpegAfter1,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);

      // 1) ADMIN: validasi catatan < 5 karakter ditolak lokal, lalu Minta Foto Ulang berhasil
      final adminCubit = AdminLaporanCubit(apiService: api);
      addTearDown(adminCubit.close);
      final akunAdmin = AkunAktif.dariApi(
        id: 1,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-21',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PemeriksaanAdmin(
                  akun: akunAdmin,
                  idLaporan: 21,
                  kodeLaporan: 'GUB-000021',
                  onBerubah: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Catatan terlalu pendek ("kur") -> ditolak lokal, tidak memanggil API
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-foto-after-admin')),
        'kur',
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-minta-foto-ulang-admin')),
      );
      await tester.pumpAndSettle();
      expect(postVerifikasiCount, 0);
      expect(find.textContaining('5–2.000 karakter'), findsWidgets);

      // Catatan valid -> Minta Foto Ulang terkirim
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-foto-after-admin')),
        'Mohon foto ulang lebih mundur agar landmark halte terlihat jelas.',
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-minta-foto-ulang-admin')),
      );
      await tester.pumpAndSettle();
      expect(postVerifikasiCount, 1);

      // 2) PETUGAS: melihat Diminta Foto Ulang + catatan_admin, lalu kirim foto pengganti (foto_id = 3)
      final petugasCubit = PetugasPenugasanCubit(apiService: api);
      addTearDown(petugasCubit.close);
      final akunPetugas = AkunAktif.dariApi(
        id: 8,
        nama: 'Petugas Demo GUB',
        email: 'petugas@gub.test',
        peran: PeranAkun.petugas,
        token: 'tok-petugas-21',
      );
      SesiAkun.aktifkan(akunPetugas);
      final waktuBaru = DateTime.utc(2026, 12, 29, 2, 30, 0);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<PetugasPenugasanCubit>.value(value: petugasCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailPenugasanPetugasApi(
              akun: akunPetugas,
              jadwalId: 21,
              sekarangUtc: () => waktuBaru,
              pembuatIdempotencyKey: () => 'idem-ulang-${++keySeq}',
              pembukaKamera: (_) async => HasilKamera(
                bytes: jpegAfter2,
                namaBerkas: 'after_pengganti.jpg',
                diambilAtUtc: waktuBaru,
                lokasi: Future.value((
                  posisi: PosisiPengambilan(
                    latitude: -6.917520,
                    longitude: 107.609810,
                    akurasiMeter: 80.0,
                    waktuUtc: waktuBaru,
                  ),
                  alasan: null,
                )),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final petugasScroll = find
          .descendant(
            of: find.byType(HalamanDetailPenugasanPetugasApi),
            matching: find.byType(Scrollable),
          )
          .first;
      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('banner-diminta-foto-ulang-after')),
      );
      expect(
        find.text(
          'Mohon foto ulang lebih mundur agar landmark halte terlihat jelas.',
        ),
        findsOneWidget,
      );

      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('tombol-buka-kamera-after')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-buka-kamera-after')));
      await tester.pump();
      await tungguIsolateFoto(tester);

      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('tombol-kirim-selesai-api')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-kirim-selesai-api')));
      await tester.pumpAndSettle();

      expect(recordedIdemKeys, ['idem-ulang-1']);
      expect(fotoIdAktif, 3);
      await gulirKe(
        tester,
        petugasScroll,
        find.byKey(const ValueKey('banner-menunggu-tinjauan-admin-after')),
        arah: -220,
      );
      expect(
        find.text('Bukti terkirim, menunggu tinjauan Admin'),
        findsOneWidget,
      );

      // 3) ADMIN (tab lama masih memegang foto_id=2): mengirim keputusan untuk foto_id=2 -> 409 stale_foto_after!
      // Tidak mengirim ulang otomatis, memuat ulang detail dengan foto pengganti #3 dan meminta tinjauan baru.
      SesiAkun.aktifkan(akunAdmin);
      final adminCubitStale = AdminLaporanCubit(apiService: api);
      addTearDown(adminCubitStale.close);

      // Simulasikan state awal layar Admin masih menampilkan foto_id=2 (sebelum foto #3 masuk)
      fotoIdAktif = 2;
      statusValidasiAktif = 'Perlu Verifikasi Lokasi';
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubitStale),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PemeriksaanAdmin(
                  key: const ValueKey('admin-layar-stale'),
                  akun: akunAdmin,
                  idLaporan: 21,
                  kodeLaporan: 'GUB-000021',
                  onBerubah: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Foto #2'), findsWidgets);

      // Sementara layar Admin terbuka, di server foto pengganti #3 sudah masuk!
      fotoIdAktif = 3;
      statusValidasiAktif = 'Perlu Verifikasi Lokasi';
      final countSebelum = postVerifikasiCount;

      await tester.tap(
        find.byKey(const ValueKey('tombol-setujui-foto-after-admin')),
      );
      await tester.pumpAndSettle();

      // Hanya 1 POST (tidak kirim ulang otomatis!), konflik stale_foto_after tampil,
      // dan foto pengganti #3 otomatis dimuat untuk ditinjau terlebih dahulu!
      expect(postVerifikasiCount, countSebelum + 1);
      expect(
        find.byKey(const ValueKey('galat-verifikasi-foto-after-admin')),
        findsOneWidget,
      );
      expect(find.textContaining('stale_foto_after'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('info-foto-pengganti-admin')),
        findsOneWidget,
      );
      expect(find.text('Foto #3'), findsWidgets);
    },
  );

  test(
    'PetugasPenugasanCubit: 409 awaiting_admin_review memuat ulang detail dan mengunci pengiriman berikutnya',
    () async {
      var postCount = 0;
      var getCount = 0;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/petugas/penugasan/25/selesai' &&
            req.method == 'POST') {
          postCount++;
          return http.Response(
            jsonEncode({
              'conflict_code': 'awaiting_admin_review',
              'message':
                  'Bukti foto after sebelumnya sedang menunggu tinjauan Admin.',
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/25' &&
            req.method == 'GET') {
          getCount++;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 25,
                'kode_laporan': 'GUB-000025',
                'status': 'Sedang ditangani',
                'mulai_utc': '2026-12-29T02:00:00Z',
                'selesai_utc': '2026-12-29T04:00:00Z',
                'peran_saya': 'Koordinator',
                'foto_after': {
                  'id': 9,
                  'status_validasi': 'Perlu Verifikasi Lokasi',
                  'url': 'http://127.0.0.1:8015/api/petugas/penugasan/25/foto-after',
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/petugas/penugasan/25/foto-after') {
          return http.Response.bytes(
            jpegAfter1,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 404);
      });

      final cubit = PetugasPenugasanCubit(
        apiService: GubApiService(client: mockClient),
      );
      addTearDown(cubit.close);

      final ok = await cubit.selesaikanPenanganan(
        token: 'tok-koord-25',
        jadwalId: 25,
        fotoBytes: jpegAfter1,
        namaBerkas: 'after.jpg',
        mimeType: 'image/jpeg',
        latitude: targetLat,
        longitude: targetLon,
        waktuPengambilanUtc: DateTime.utc(2026, 12, 29, 2, 20),
        akurasiMeter: 106.0,
        idempotencyKey: 'idem-25',
        currentUserId: 8,
      );

      expect(ok, isFalse);
      expect(postCount, 1);
      expect(getCount, 1);
      expect(cubit.state.conflictCodeSelesai, 'awaiting_admin_review');
      expect(cubit.state.detail?.menungguTinjauanAdmin, isTrue);
      expect(cubit.state.detail?.bolehSelesaikanPenanganan, isFalse);
    },
  );
}
