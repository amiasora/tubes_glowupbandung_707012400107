import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/admin_jadwal_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/jadwal_admin_api.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penjadwalan_admin_api.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Map<String, Object?> _buatDetailLaporanAdminJson({
  required String kode,
  required int versi,
  required String status,
  Map<String, Object?>? jadwalAktif,
}) => <String, Object?>{
  'data': {
    'id': 8,
    'kode_laporan': kode,
    'status': status,
    'versi': versi,
    'kategori_id': 1,
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'deskripsi': 'Tumpukan sampah uji penjadwalan 6B.',
    'dibuat_pada_utc': '2026-12-23T02:00:00Z',
    'warga': {'id': 1, 'name': 'Warga Demo GUB'},
    'lokasi': {
      'kecamatan': 'Sumur Bandung',
      'alamat': 'Jl. Braga No. 88, Kecamatan Sumur Bandung',
      'patokan': 'Depan gerbang utara Braga 88',
      'latitude': -6.917474,
      'longitude': 107.60981,
      'metode_lokasi': 'peta',
      'waktu_konfirmasi_lokasi_utc': '2026-12-23T01:58:00Z',
    },
    'jenis_sampah': [
      {'id': 2, 'nama': 'Plastik', 'aktif': true},
    ],
    'foto': [],
    'jadwal_aktif': jadwalAktif,
    'riwayat_status': [
      {
        'status_lama': null,
        'status_baru': status,
        'diubah_pada_utc': '2026-12-23T02:00:00Z',
      },
    ],
  },
};

Map<String, Object?> _buatJadwalJson({
  int id = 15,
  String kode = 'GUB-000008',
  String statusJadwal = 'Terjadwal',
  String statusLaporan = 'Dijadwalkan',
  String mulaiUtc = '2026-12-24T02:00:00Z',
  String selesaiUtc = '2026-12-24T04:00:00Z',
  String catatan = 'Bawa truk besar.',
}) => <String, Object?>{
  'id': id,
  'jadwal_id': id,
  'laporan_id': 8,
  'kode_laporan': kode,
  'status_jadwal': statusJadwal,
  'status_laporan': statusLaporan,
  'mulai_utc': mulaiUtc,
  'selesai_utc': selesaiUtc,
  'catatan': catatan,
  'koordinator_user_id': 11,
  'koordinator': {'id': 11, 'name': 'Budi Petugas', 'kode_pegawai': 'PTG-02'},
  'anggota': [
    {
      'user_id': 10,
      'name': 'Andi Driver',
      'kode_pegawai': 'PTG-01',
      'peran_operasional': 'Driver',
      'peran_tugas': 'Anggota',
      'is_koordinator': false,
    },
    {
      'user_id': 11,
      'name': 'Budi Petugas',
      'kode_pegawai': 'PTG-02',
      'peran_operasional': 'Petugas Angkut',
      'peran_tugas': 'Koordinator',
      'is_koordinator': true,
    },
  ],
  'laporan': {
    'id': 8,
    'kode_laporan': kode,
    'status': statusLaporan,
    'lokasi': {
      'kecamatan': 'Sumur Bandung',
      'alamat': 'Jl. Braga No. 88, Kecamatan Sumur Bandung',
      'patokan': 'Depan gerbang utara Braga 88',
      'latitude': -6.917474,
      'longitude': 107.60981,
    },
  },
};

void main() {
  tearDown(() {
    SesiAkun.keluar();
  });

  test('Konversi WIB ke UTC dan format rentang WIB akurat termasuk lintas hari UTC', () {
    // 24 Des 2026 09:00–11:00 WIB -> 24 Des 02:00–04:00 UTC
    final mulai = KonversiWaktuJadwal.wibKeUtc(
      DateTime(2026, 12, 24),
      const TimeOfDay(hour: 9, minute: 0),
    );
    final selesai = KonversiWaktuJadwal.wibKeUtc(
      DateTime(2026, 12, 24),
      const TimeOfDay(hour: 11, minute: 0),
    );
    expect(mulai, DateTime.utc(2026, 12, 24, 2, 0));
    expect(selesai, DateTime.utc(2026, 12, 24, 4, 0));
    expect(
      KonversiWaktuJadwal.formatRentangWib(mulai, selesai),
      'Kamis, 24/12/2026 · 09.00–11.00 WIB',
    );

    // 24 Des 2026 06:00 WIB -> 23 Des 2026 23:00 UTC (lintas tanggal UTC)
    final pagi = KonversiWaktuJadwal.wibKeUtc(
      DateTime(2026, 12, 24),
      const TimeOfDay(hour: 6, minute: 0),
    );
    expect(pagi, DateTime.utc(2026, 12, 23, 23, 0));
  });

  test('AdminJadwalCubit: perubahan slot mengabaikan hasil slot lama dan kosongkan daftar saat memuat', () async {
    final slotALambat = Completer<http.Response>();
    final queryUrls = <String>[];

    final mockClient = MockClient((req) async {
      queryUrls.add(req.url.toString());
      if (req.url.queryParameters['mulai_utc'] == '2026-12-24T02:00:00Z') {
        return slotALambat.future;
      }
      return http.Response(
        jsonEncode({
          'data': [
            {
              'user_id': 20,
              'name': 'Citra Slot B',
              'tersedia': true,
              'alasan_tidak_tersedia': null,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = GubApiService(client: mockClient);
    final cubit = AdminJadwalCubit(apiService: api);

    // Mulai muat slot A (lambat)
    final fA = cubit.muatKandidatPetugas(
      token: 'tok-admin',
      mulaiUtc: DateTime.utc(2026, 12, 24, 2, 0),
      selesaiUtc: DateTime.utc(2026, 12, 24, 4, 0),
    );
    // Segera ganti ke slot B (cepat)
    await cubit.muatKandidatPetugas(
      token: 'tok-admin',
      mulaiUtc: DateTime.utc(2026, 12, 24, 6, 0),
      selesaiUtc: DateTime.utc(2026, 12, 24, 8, 0),
    );
    expect(cubit.state.kandidat.map((k) => k.nama), ['Citra Slot B']);

    // Sekarang respons slot A baru datang -> HARUS diabaikan!
    slotALambat.complete(
      http.Response(
        jsonEncode({
          'data': [
            {'user_id': 10, 'name': 'Andi Slot A Usang', 'tersedia': true},
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await fA;

    expect(cubit.state.kandidat.map((k) => k.nama), ['Citra Slot B']);
    expect(queryUrls, hasLength(2));
    await cubit.close();
  });

  test('AdminJadwalCubit: 5 conflict_code 409 ditangani sesuai jenis tanpa kirim ulang otomatis', () async {
    final codes = <String>[
      'stale_version',
      'invalid_laporan_status',
      'active_schedule_exists',
      'petugas_unavailable',
      'petugas_schedule_conflict',
    ];
    var idx = 0;
    var postCalls = 0;

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/admin/laporan/GUB-000008/jadwal' &&
          req.method == 'POST') {
        postCalls++;
        final code = codes[idx++];
        return http.Response(
          jsonEncode({
            'conflict_code': code,
            'message': 'Konflik uji $code.',
          }),
          409,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

    final api = GubApiService(client: mockClient);
    final cubit = AdminJadwalCubit(apiService: api);

    for (final expectedCode in codes) {
      final hasil = await cubit.simpanJadwal(
        token: 'tok-admin',
        kodeLaporan: 'GUB-000008',
        versi: 2,
        mulaiUtc: DateTime.utc(2026, 12, 24, 2, 0),
        selesaiUtc: DateTime.utc(2026, 12, 24, 4, 0),
        koordinatorUserId: 11,
        anggotaUserIds: const [10, 11],
      );
      expect(hasil, isNull);
      expect(cubit.state.conflictCodeSimpan, expectedCode);
      expect(cubit.state.pesanSimpanError, contains(expectedCode));
    }

    // Tidak ada pengiriman ulang otomatis -> tepat 5 POST untuk 5 panggilan
    expect(postCalls, 5);
    await cubit.close();
  });

  testWidgets(
    'UI HalamanBuatJadwalAdminApi: muat petugas, tampilkan alasan tidak tersedia, Koordinator wajib dari tim, 422 pertahankan draft, 201 tampilkan jadwal & daftar/detail Admin',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Map<String, Object?>? payloadPostTerakhir;
      var postAttempt = 0;
      var statusLaporanSekarang = 'Diterima';
      Map<String, Object?>? jadwalAktifSekarang;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/petugas' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'user_id': 10,
                  'name': 'Andi Driver',
                  'kode_pegawai': 'PTG-01',
                  'peran_operasional': 'Driver',
                  'tersedia': true,
                },
                {
                  'user_id': 11,
                  'name': 'Budi Petugas',
                  'kode_pegawai': 'PTG-02',
                  'peran_operasional': 'Petugas Angkut',
                  'tersedia': true,
                },
                {
                  'user_id': 12,
                  'name': 'Dedi Bentrok',
                  'kode_pegawai': 'PTG-03',
                  'peran_operasional': 'Petugas Angkut',
                  'tersedia': false,
                  'alasan_tidak_tersedia': 'Bentrok dengan jadwal GUB-000004 (09.00–11.00 WIB).',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000008/jadwal' &&
            req.method == 'POST') {
          postAttempt++;
          payloadPostTerakhir =
              (jsonDecode(req.body) as Map).cast<String, Object?>();
          if (postAttempt == 1) {
            return http.Response(
              jsonEncode({
                'message': 'Validasi jadwal gagal.',
                'errors': {
                  'catatan': ['Catatan tidak boleh memuat simbol khusus uji.'],
                },
              }),
              422,
              headers: {'content-type': 'application/json'},
            );
          }
          statusLaporanSekarang = 'Dijadwalkan';
          jadwalAktifSekarang = _buatJadwalJson();
          return http.Response(
            jsonEncode({
              'message': 'Jadwal berhasil dibuat.',
              'data': jadwalAktifSekarang,
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000008' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _buatDetailLaporanAdminJson(
                kode: 'GUB-000008',
                versi: statusLaporanSekarang == 'Dijadwalkan' ? 3 : 2,
                status: statusLaporanSekarang,
                jadwalAktif: jadwalAktifSekarang,
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': [_buatJadwalJson()]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/15' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': _buatJadwalJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final adminLaporanCubit = AdminLaporanCubit(apiService: api);
      final adminJadwalCubit = AdminJadwalCubit(apiService: api);
      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-6b',
      );
      SesiAkun.aktifkan(akunAdmin);

      await adminLaporanCubit.muatDetail(
        token: 'tok-admin-6b',
        kodeLaporan: 'GUB-000008',
      );
      final detailAwal = adminLaporanCubit.state.detail!;
      expect(detailAwal.bolehBuatJadwal, isTrue);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminLaporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: adminJadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanBuatJadwalAdminApi(
              akun: akunAdmin,
              detailLaporan: detailAwal,
              tanggalAwalWib: DateTime(2026, 12, 24),
              mulaiAwalWib: const TimeOfDay(hour: 9, minute: 0),
              selesaiAwalWib: const TimeOfDay(hour: 11, minute: 0),
              sekarangUtc: () => DateTime.utc(2026, 12, 23, 0, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Alasan petugas tidak tersedia tampil jelas
      expect(
        find.textContaining('Bentrok dengan jadwal GUB-000004'),
        findsOneWidget,
      );

      // Pilih Andi (10) dan Budi (11), tetapkan Koordinator = Budi (11)
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-10')));
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-11')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Budi Petugas').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        'Bawa truk besar.',
      );

      // Kirim 1 -> 422 -> tampil error per isian & pertahankan draft catatan
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-simpan-jadwal-api')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Catatan tidak boleh memuat simbol khusus uji.'),
        findsOneWidget,
      );
      expect(find.text('Bawa truk besar.'), findsOneWidget);

      // Kirim 2 -> 201 Created -> tampil jadwal dari server & detail laporan dimuat ulang ke Dijadwalkan
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();

      expect(payloadPostTerakhir?['versi'], 2);
      expect(payloadPostTerakhir?['mulai_utc'], '2026-12-24T02:00:00Z');
      expect(payloadPostTerakhir?['selesai_utc'], '2026-12-24T04:00:00Z');
      expect(payloadPostTerakhir?['koordinator_user_id'], 11);
      expect(payloadPostTerakhir?['anggota_user_ids'], [10, 11]);
      expect(payloadPostTerakhir?['catatan'], 'Bawa truk besar.');
      expect(
        adminLaporanCubit.state.detail?.laporan.statusPenanganan,
        StatusPenanganan.dijadwalkan,
      );
      expect(find.textContaining('Kamis, 24/12/2026 · 09.00–11.00 WIB'), findsWidgets);

      // Verifikasi Daftar Jadwal & Detail Jadwal Admin API
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('daftar-jadwal-6b'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminLaporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: adminJadwalCubit),
          ],
          child: MaterialApp(home: HalamanDaftarJadwalAdminApi(akun: akunAdmin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GUB-000008'), findsOneWidget);
      expect(find.textContaining('Budi Petugas'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('kartu-jadwal-api-15')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Jl. Braga No. 88, Kecamatan Sumur Bandung'), findsWidgets);
      expect(find.textContaining('Depan gerbang utara Braga 88'), findsWidgets);
      expect(find.textContaining('Andi Driver'), findsWidgets);
      expect(find.textContaining('Koordinator'), findsWidgets);

      await adminLaporanCubit.close();
      await adminJadwalCubit.close();
    },
  );

  testWidgets(
    'UI HalamanBuatJadwalAdminApi: uncheck Koordinator mereset pilihan dan layar sempit 360px bebas overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var postDipanggil = 0;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/petugas' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'user_id': 10,
                  'name': 'Andi Driver Panjang Sekali Namanya',
                  'kode_pegawai': 'PTG-01',
                  'peran_operasional': 'Driver',
                  'tersedia': true,
                },
                {
                  'user_id': 11,
                  'name': 'Budi Petugas Angkut Lapangan',
                  'kode_pegawai': 'PTG-02',
                  'peran_operasional': 'Petugas Angkut',
                  'tersedia': true,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000008' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _buatDetailLaporanAdminJson(
                kode: 'GUB-000008',
                versi: 2,
                status: 'Diterima',
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000008/jadwal' &&
            req.method == 'POST') {
          postDipanggil++;
          return http.Response('{}', 201);
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final adminLaporanCubit = AdminLaporanCubit(apiService: api);
      final adminJadwalCubit = AdminJadwalCubit(apiService: api);
      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-6b-sempit',
      );
      SesiAkun.aktifkan(akunAdmin);
      await adminLaporanCubit.muatDetail(
        token: 'tok-admin-6b-sempit',
        kodeLaporan: 'GUB-000008',
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminLaporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: adminJadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanBuatJadwalAdminApi(
              akun: akunAdmin,
              detailLaporan: adminLaporanCubit.state.detail!,
              tanggalAwalWib: DateTime(2026, 12, 24),
              mulaiAwalWib: const TimeOfDay(hour: 9, minute: 0),
              selesaiAwalWib: const TimeOfDay(hour: 11, minute: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pilih Andi (10) dan Budi (11), pilih Budi sebagai Koordinator
      final scrollable = find.byType(Scrollable).first;
      Future<void> bukaDanKetuk(Finder target, {double arah = 220}) async {
        await tester.scrollUntilVisible(target, arah, scrollable: scrollable);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        // Geser sedikit ke tengah agar tidak tertutup NavigationBar bawah (360x800)
        final rect = tester.getRect(target);
        if (rect.bottom > 680) {
          await tester.drag(scrollable, const Offset(0, -180));
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await bukaDanKetuk(find.byKey(const ValueKey('pilih-petugas-api-10')));
      await bukaDanKetuk(find.byKey(const ValueKey('pilih-petugas-api-11')));
      await bukaDanKetuk(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.tap(find.textContaining('Budi Petugas').last);
      await tester.pumpAndSettle();

      // Uncheck Budi (Koordinator) -> Koordinator harus otomatis di-reset!
      await bukaDanKetuk(
        find.byKey(const ValueKey('pilih-petugas-api-11')),
        arah: -220,
      );

      // Klik Simpan tanpa Koordinator -> ditolak di klien, tidak memanggil POST
      await bukaDanKetuk(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));

      expect(postDipanggil, 0);
      expect(
        find.textContaining('Tetapkan tepat satu Koordinator dari anggota tim yang terpilih.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await adminLaporanCubit.close();
      await adminJadwalCubit.close();
    },
  );

  test(
    'Ringkasan jadwal_aktif ringkas tidak menampilkan 0 anggota tim dan kode tidak_tersedia terbaca jelas',
    () async {
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/laporan/GUB-000011' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _buatDetailLaporanAdminJson(
                kode: 'GUB-000011',
                versi: 3,
                status: 'Dijadwalkan',
                jadwalAktif: {
                  'id': 4,
                  'status': 'Dijadwalkan',
                  'mulai_utc': '2026-12-23T01:00:00Z',
                  'selesai_utc': '2026-12-23T06:00:00Z',
                  'koordinator': {'id': 5, 'name': 'Petugas Demo GUB'},
                },
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/petugas' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'user_id': 9,
                  'name': 'Petugas Cuti GUB',
                  'tersedia': false,
                  'alasan': 'tidak_tersedia',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final detail = await api.ambilDetailLaporanAdmin(
        token: 'tok-admin',
        kodeLaporan: 'GUB-000011',
      );
      expect(detail.jadwalAktif, isNotNull);
      expect(detail.jadwalAktif!.ringkasanTim, 'Koordinator: Petugas Demo GUB');
      expect(detail.jadwalAktif!.ringkasanTim, isNot(contains('0 anggota')));

      final kandidat = await api.ambilKandidatPetugasAdmin(
        token: 'tok-admin',
        mulaiUtc: DateTime.utc(2026, 12, 23, 1, 0),
        selesaiUtc: DateTime.utc(2026, 12, 23, 6, 0),
      );
      expect(kandidat, hasLength(1));
      expect(
        kandidat.first.ringkasanAlasan,
        'Tidak tersedia pada slot ini (tidak_tersedia).',
      );
    },
  );
}
