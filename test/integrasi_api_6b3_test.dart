import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/admin_jadwal_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/pages/penjadwalan_admin_api.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Map<String, Object?> _detailDiterimaJson({
  String kode = 'GUB-000012',
  int versi = 2,
  String status = 'Diterima',
  Map<String, Object?>? jadwalAktif,
}) {
  return {
    'data': {
      'id': 12,
      'kode_laporan': kode,
      'versi': versi,
      'status': status,
      'kategori_id': 1,
      'kategori_nama_snapshot': 'Tumpukan sampah',
      'deskripsi': 'Uji penyelarasan jadwal 6B.3',
      'lokasi': {
        'latitude': -6.917474,
        'longitude': 107.609810,
        'kecamatan': 'Sumur Bandung',
        'alamat': 'Jl. Braga No. 12, Kecamatan Sumur Bandung',
        'patokan': 'Depan taman uji 6B.3',
        'metode_lokasi': 'peta',
        'waktu_konfirmasi_lokasi_utc': '2026-12-23T07:00:00Z',
      },
      'dibuat_pada_utc': '2026-12-23T07:05:00Z',
      'pelapor': {'id': 3, 'name': 'Warga Demo GUB'},
      'jenis_sampah': [
        {'id': 2, 'nama': 'Plastik', 'aktif': true},
      ],
      'foto': const <Object>[],
      'riwayat_verifikasi': const <Object>[],
      'klarifikasi': const <Object>[],
      'jadwal_aktif': jadwalAktif,
    },
  };
}

List<Map<String, Object?>> _kandidat6b3Json() => [
  {
    'user_id': 10,
    'name': 'Dedi Supir',
    'kode_pegawai': 'DRV-01',
    'peran_operasional': 'driver',
    'peran_operasional_label': 'Driver',
    'tersedia': true,
    'tersedia_untuk_jadwal': true,
    'alasan_tidak_tersedia': null,
  },
  {
    'user_id': 11,
    'name': 'Eko Supir Kedua',
    'kode_pegawai': 'DRV-02',
    'peran_operasional': 'driver',
    'peran_operasional_label': 'Driver',
    'tersedia': true,
    'tersedia_untuk_jadwal': true,
    'alasan_tidak_tersedia': null,
  },
  {
    'user_id': 12,
    'name': 'Rina Angkut',
    'kode_pegawai': 'ANG-01',
    'peran_operasional': 'petugas_angkut',
    'peran_operasional_label': 'Petugas Angkut',
    'tersedia': true,
    'tersedia_untuk_jadwal': true,
    'alasan_tidak_tersedia': null,
  },
  {
    'user_id': 13,
    'name': 'Bambang Tanpa Peran',
    'kode_pegawai': 'PTG-04',
    'peran_operasional': null,
    'peran_operasional_label': 'Belum tercatat',
    'tersedia': true,
    'tersedia_untuk_jadwal': false,
    'alasan_tidak_tersedia': 'Peran operasional belum tercatat.',
  },
  {
    'user_id': 14,
    'name': 'Petugas Cuti',
    'kode_pegawai': 'PTG-05',
    'peran_operasional': 'petugas_angkut',
    'peran_operasional_label': 'Petugas Angkut',
    'tersedia': false,
    'tersedia_untuk_jadwal': false,
    'alasan_tidak_tersedia': 'Sedang cuti pada slot terpilih.',
  },
];

Map<String, Object?> _jadwal6b3Json({bool sertakanPeran = true}) => {
  'id': 21,
  'laporan_id': 12,
  'kode_laporan': 'GUB-000012',
  'status_laporan': 'Dijadwalkan',
  'status': 'Dijadwalkan',
  'mulai_utc': '2026-12-24T02:00:00Z',
  'selesai_utc': '2026-12-24T04:00:00Z',
  'catatan': 'Bawa karung tambahan.',
  'koordinator_user_id': 12,
  'koordinator': {'user_id': 12, 'name': 'Rina Angkut'},
  'anggota': [
    {
      'user_id': 10,
      'name': 'Dedi Supir',
      if (sertakanPeran) 'peran_operasional': 'driver',
      if (sertakanPeran) 'peran_operasional_label': 'Driver',
      'peran_tugas': 'Anggota',
      'is_koordinator': false,
    },
    {
      'user_id': 12,
      'name': 'Rina Angkut',
      if (sertakanPeran) 'peran_operasional': 'petugas_angkut',
      if (sertakanPeran) 'peran_operasional_label': 'Petugas Angkut',
      'peran_tugas': 'Koordinator',
      'is_koordinator': true,
    },
  ],
  'lokasi': {
    'kecamatan': 'Sumur Bandung',
    'alamat': 'Jl. Braga No. 12, Kecamatan Sumur Bandung',
    'patokan': 'Depan taman uji 6B.3',
    'latitude': -6.917474,
    'longitude': 107.609810,
  },
};

void main() {
  test('Parser 6B.3 membaca peran_operasional, peran_operasional_label, tersedia_untuk_jadwal, dan alasan', () async {
    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/admin/petugas') {
        return http.Response(
          jsonEncode({'data': _kandidat6b3Json()}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

    final api = GubApiService(client: mockClient);
    final daftar = await api.ambilKandidatPetugasAdmin(
      token: 'tok-admin',
      mulaiUtc: DateTime.utc(2026, 12, 24, 2, 0),
      selesaiUtc: DateTime.utc(2026, 12, 24, 4, 0),
    );

    expect(daftar, hasLength(5));
    expect(daftar[0].adalahDriver, isTrue);
    expect(daftar[0].labelPeranOperasional, 'Driver');
    expect(daftar[0].dapatDipilih, isTrue);

    expect(daftar[2].adalahPetugasAngkut, isTrue);
    expect(daftar[2].labelPeranOperasional, 'Petugas Angkut');
    expect(daftar[2].dapatDipilih, isTrue);

    expect(daftar[3].punyaPeranValid, isFalse);
    expect(daftar[3].labelPeranOperasional, 'Belum tercatat');
    expect(daftar[3].dapatDipilih, isFalse);
    expect(daftar[3].ringkasanAlasan, contains('Peran operasional belum tercatat'));

    expect(daftar[4].dapatDipilih, isFalse);
    expect(daftar[4].ringkasanAlasan, contains('Sedang cuti'));

    // Regresi temuan live: status_ketersediaan='tersedia' tetapi tersedia_untuk_jadwal=false
    // tidak boleh menampilkan teks literal "tersedia" sebagai alasan penolakan.
    final mockBentrok = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'data': [
            {
              'user_id': 99,
              'name': 'Petugas Demo GUB',
              'peran_operasional': 'driver',
              'peran_operasional_label': 'Driver',
              'status_ketersediaan': 'tersedia',
              'tersedia_untuk_jadwal': false,
              'alasan_tidak_tersedia': null,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final daftarBentrok = await GubApiService(client: mockBentrok)
        .ambilKandidatPetugasAdmin(
          token: 'tok-admin',
          mulaiUtc: DateTime.utc(2026, 12, 24, 2, 0),
          selesaiUtc: DateTime.utc(2026, 12, 24, 4, 0),
        );
    expect(daftarBentrok.single.dapatDipilih, isFalse);
    expect(daftarBentrok.single.ringkasanAlasan, isNot('tersedia'));
    expect(
      daftarBentrok.single.ringkasanAlasan,
      contains('Tidak tersedia atau bentrok'),
    );
  });

  testWidgets(
    'Form Buat Jadwal 6B.3: tolak waktu mulai lewat saat Simpan (termasuk form lama terbuka), tolak tanpa Driver, dua Driver, tanpa Petugas Angkut, dan kandidat tanpa peran tidak bisa dipilih',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Jam awal 24 Des 08:30 WIB (01:30 UTC), slot dipilih 09:00-11:00 WIB (02:00-04:00 UTC)
      var jamSekarangUtc = DateTime.utc(2026, 12, 24, 1, 30);
      var jumlahPost = 0;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/petugas') {
          return http.Response(
            jsonEncode({'data': _kandidat6b3Json()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000012' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(_detailDiterimaJson()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000012/jadwal' &&
            req.method == 'POST') {
          jumlahPost++;
          return http.Response('{}', 201);
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final laporanCubit = AdminLaporanCubit(apiService: api);
      final jadwalCubit = AdminJadwalCubit(apiService: api);
      final akun = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-6b3',
      );
      SesiAkun.aktifkan(akun);
      await laporanCubit.muatDetail(
        token: 'tok-admin-6b3',
        kodeLaporan: 'GUB-000012',
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: laporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanBuatJadwalAdminApi(
              akun: akun,
              detailLaporan: laporanCubit.state.detail!,
              tanggalAwalWib: DateTime(2026, 12, 24),
              mulaiAwalWib: const TimeOfDay(hour: 9, minute: 0),
              selesaiAwalWib: const TimeOfDay(hour: 11, minute: 0),
              sekarangUtc: () => jamSekarangUtc,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Syarat komposisi tim tampil sebelum Simpan
      expect(
        find.byKey(const ValueKey('ringkasan-komposisi-tim-api')),
        findsOneWidget,
      );
      expect(find.textContaining('tepat 1 Driver'), findsWidgets);
      expect(find.textContaining('minimal 1 Petugas Angkut'), findsWidgets);

      // Kandidat tanpa peran & cuti tidak bisa dipilih (onChanged == null) dan alasannya tampil
      final cbTanpaPeran = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('pilih-petugas-api-13')),
      );
      expect(cbTanpaPeran.onChanged, isNull);
      expect(find.text('Belum tercatat'), findsOneWidget);
      expect(find.textContaining('Peran operasional belum tercatat'), findsOneWidget);

      final cbCuti = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('pilih-petugas-api-14')),
      );
      expect(cbCuti.onChanged, isNull);
      expect(find.textContaining('Sedang cuti'), findsOneWidget);

      // 1) Tim tanpa Driver (hanya Rina Angkut)
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-12')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Rina Angkut').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();
      expect(jumlahPost, 0);
      expect(find.byKey(const ValueKey('galat-tim-jadwal-api')), findsOneWidget);
      expect(find.textContaining('tepat 1 Driver'), findsWidgets);

      // 2) Tim dua Driver (Dedi + Eko + Rina)
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-10')));
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-11')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();
      expect(jumlahPost, 0);
      expect(find.textContaining('hanya boleh memiliki tepat 1 Driver'), findsOneWidget);

      // 3) Tim tanpa Petugas Angkut (uncheck Eko & Rina -> hanya Dedi Driver)
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-11')));
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-12')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Dedi Supir').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();
      expect(jumlahPost, 0);
      expect(find.textContaining('minimal 1 Petugas Angkut'), findsWidgets);

      // 4) Form dibiarkan lama terbuka hingga waktu mulai 09:00 WIB lewat (sekarang 09:05 WIB)
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-12')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        'Draft tetap utuh saat waktu lewat.',
      );
      jamSekarangUtc = DateTime.utc(2026, 12, 24, 2, 5); // 09:05 WIB > 09:00 WIB
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();
      expect(jumlahPost, 0);
      expect(find.byKey(const ValueKey('galat-mulai-utc-api')), findsOneWidget);
      expect(find.textContaining('Waktu mulai sudah lewat'), findsOneWidget);
      expect(find.text('Draft tetap utuh saat waktu lewat.'), findsOneWidget);

      await laporanCubit.close();
      await jadwalCubit.close();
    },
  );

  testWidgets(
    'Form Buat Jadwal 6B.3: pemetaan 422 (mulai_utc, anggota_user_ids, koordinator_user_id) pertahankan draft, tim valid dengan Petugas Angkut sebagai Koordinator berhasil disimpan, dan Detail Jadwal tampilkan peran terpisah serta aman untuk jadwal lama tanpa peran',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var attempt = 0;
      Map<String, Object?>? payloadBerhasil;
      var statusLaporan = 'Diterima';
      Map<String, Object?>? jadwalAktif;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/petugas') {
          return http.Response(
            jsonEncode({'data': _kandidat6b3Json()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000012' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _detailDiterimaJson(
                status: statusLaporan,
                versi: statusLaporan == 'Dijadwalkan' ? 3 : 2,
                jadwalAktif: jadwalAktif,
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000012/jadwal' &&
            req.method == 'POST') {
          attempt++;
          if (attempt == 1) {
            return http.Response(
              jsonEncode({
                'message': 'Validasi gagal.',
                'errors': {
                  'mulai_utc': ['Waktu mulai minimal 15 menit dari sekarang.'],
                  'anggota_user_ids': ['Komposisi tim tidak memenuhi syarat server.'],
                  'koordinator_user_id': ['Koordinator harus anggota tim aktif.'],
                },
              }),
              422,
              headers: {'content-type': 'application/json'},
            );
          }
          payloadBerhasil = (jsonDecode(req.body) as Map).cast<String, Object?>();
          statusLaporan = 'Dijadwalkan';
          jadwalAktif = _jadwal6b3Json(sertakanPeran: true);
          return http.Response(
            jsonEncode({'data': jadwalAktif}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': [_jadwal6b3Json(sertakanPeran: true)]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/21' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': _jadwal6b3Json(sertakanPeran: true)}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/jadwal/22' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': _jadwal6b3Json(sertakanPeran: false)}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final laporanCubit = AdminLaporanCubit(apiService: api);
      final jadwalCubit = AdminJadwalCubit(apiService: api);
      final akun = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-6b3-sempit',
      );
      SesiAkun.aktifkan(akun);
      await laporanCubit.muatDetail(
        token: 'tok-admin-6b3-sempit',
        kodeLaporan: 'GUB-000012',
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: laporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanBuatJadwalAdminApi(
              akun: akun,
              detailLaporan: laporanCubit.state.detail!,
              tanggalAwalWib: DateTime(2026, 12, 24),
              mulaiAwalWib: const TimeOfDay(hour: 9, minute: 0),
              selesaiAwalWib: const TimeOfDay(hour: 11, minute: 0),
              sekarangUtc: () => DateTime.utc(2026, 12, 23, 10, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollable = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      Future<void> gulirDanKetuk(Finder target, {double arah = 220}) async {
        await tester.scrollUntilVisible(target, arah, scrollable: scrollable);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final rect = tester.getRect(target);
        if (rect.bottom > 660) {
          await tester.drag(scrollable, const Offset(0, -180));
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      // Pilih 1 Driver (Dedi 10) + 1 Petugas Angkut (Rina 12), Koordinator = Petugas Angkut (Rina 12)
      await gulirDanKetuk(find.byKey(const ValueKey('pilih-petugas-api-10')));
      await gulirDanKetuk(find.byKey(const ValueKey('pilih-petugas-api-12')));
      await gulirDanKetuk(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.tap(find.textContaining('Rina Angkut').last);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        220,
        scrollable: scrollable,
      );
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        'Bawa karung tambahan.',
      );

      // Simpan 1 -> 422 dipetakan ke masing-masing bagian & draft bertahan
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-mulai-utc-api')),
        -220,
        scrollable: scrollable,
      );
      expect(
        find.textContaining('Waktu mulai minimal 15 menit dari sekarang.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-tim-jadwal-api')),
        220,
        scrollable: scrollable,
      );
      expect(
        find.textContaining('Komposisi tim tidak memenuhi syarat server.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-koordinator-jadwal-api')),
        220,
        scrollable: scrollable,
      );
      expect(
        find.textContaining('Koordinator harus anggota tim aktif.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        220,
        scrollable: scrollable,
      );
      expect(find.text('Bawa karung tambahan.'), findsOneWidget);

      // Simpan 2 -> 201 sukses dengan Petugas Angkut sebagai Koordinator
      await gulirDanKetuk(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      expect(payloadBerhasil?['koordinator_user_id'], 12);
      expect(payloadBerhasil?['anggota_user_ids'], [10, 12]);
      expect(tester.takeException(), isNull);

      // Detail Jadwal #21 (punya peran operasional) -> tampilkan Driver, Petugas Angkut, dan Koordinator terpisah
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('detail-jadwal-6b3-dengan-peran'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: laporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailJadwalAdminApi(akun: akun, jadwalId: 21),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dedi Supir'), findsWidgets);
      expect(find.text('Driver'), findsOneWidget);
      expect(find.text('Rina Angkut'), findsWidgets);
      expect(find.text('Petugas Angkut'), findsOneWidget);
      expect(find.text('Koordinator'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Detail Jadwal #22 (jadwal lama tanpa field peran) -> TIDAK mengasumsikan Driver/Petugas Angkut
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('detail-jadwal-6b3-lama'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: laporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanDetailJadwalAdminApi(akun: akun, jadwalId: 22),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dedi Supir'), findsWidgets);
      expect(find.text('Rina Angkut'), findsWidgets);
      expect(find.text('Driver'), findsNothing);
      expect(find.text('Petugas Angkut'), findsNothing);
      expect(find.text('Koordinator'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await laporanCubit.close();
      await jadwalCubit.close();
    },
  );

  testWidgets(
    'Buat Jadwal Admin: 409 petugas_unavailable tampilkan unavailable_reasons, pertahankan draft, muat ulang kandidat, dan tandai anggota bermasalah tanpa kirim ulang otomatis',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var jumlahGetPetugas = 0;
      var jumlahPostJadwal = 0;

      final mockClient = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/admin/laporan/GUB-000025') {
          return http.Response(
            jsonEncode(_detailDiterimaJson(kode: 'GUB-000025', versi: 3)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/admin/petugas') {
          jumlahGetPetugas++;
          final driverTersedia = jumlahGetPetugas == 1;
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'user_id': 10,
                  'nama': 'Dedi Supir',
                  'peran_operasional': 'driver',
                  'peran_operasional_label': 'Driver',
                  'tersedia_untuk_jadwal': driverTersedia,
                  'alasan_tidak_tersedia': driverTersedia
                      ? null
                      : 'Tersedia Senin 08.00–12.00 WIB, tidak mencakup 11.00–13.00 WIB.',
                },
                {
                  'user_id': 12,
                  'nama': 'Rina Angkut',
                  'peran_operasional': 'petugas_angkut',
                  'peran_operasional_label': 'Petugas Angkut',
                  'tersedia_untuk_jadwal': true,
                  'alasan_tidak_tersedia': null,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/admin/laporan/GUB-000025/jadwal') {
          jumlahPostJadwal++;
          return http.Response(
            jsonEncode({
              'message': 'Sebagian petugas terpilih tidak tersedia pada slot ini.',
              'conflict_code': 'petugas_unavailable',
              'unavailable_reasons': [
                {
                  'user_id': 10,
                  'nama': 'Dedi Supir',
                  'reason':
                      'Tersedia Senin 08.00–12.00 WIB, tidak mencakup 11.00–13.00 WIB.',
                },
              ],
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final laporanCubit = AdminLaporanCubit(apiService: api);
      final jadwalCubit = AdminJadwalCubit(apiService: api);
      final akun = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'tok-admin-409',
      );
      SesiAkun.aktifkan(akun);

      await laporanCubit.muatDetail(
        token: 'tok-admin-409',
        kodeLaporan: 'GUB-000025',
      );
      final detailAwal = laporanCubit.state.detail!;

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: laporanCubit),
            BlocProvider<AdminJadwalCubit>.value(value: jadwalCubit),
          ],
          child: MaterialApp(
            home: HalamanBuatJadwalAdminApi(
              akun: akun,
              detailLaporan: detailAwal,
              tanggalAwalWib: DateTime(2027, 1, 4),
              mulaiAwalWib: const TimeOfDay(hour: 11, minute: 0),
              selesaiAwalWib: const TimeOfDay(hour: 13, minute: 0),
              sekarangUtc: () => DateTime.utc(2027, 1, 3, 2, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(jumlahGetPetugas, 1);

      final scrollable = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('pilih-petugas-api-10')),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-10')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('pilih-petugas-api-12')),
        200,
        scrollable: scrollable,
      );
      await tester.drag(scrollable, const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pilih-petugas-api-12')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('dropdown-koordinator-api')),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dropdown-koordinator-api')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Rina Angkut').last);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        200,
        scrollable: scrollable,
      );
      await tester.enterText(
        find.byKey(const ValueKey('input-catatan-jadwal-api')),
        'Draft catatan tetap aman setelah 409.',
      );

      // Kirim -> 409 petugas_unavailable
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-jadwal-api')));
      await tester.pumpAndSettle();

      // Tidak kirim ulang otomatis, kandidat dimuat ulang (GET ke-2), draft & unavailable_reasons tampil
      expect(jumlahPostJadwal, 1);
      expect(jumlahGetPetugas, 2);
      // Anggota yang tetap layak (Rina Angkut, ID 12) harus tetap terpilih,
      // sedangkan anggota bermasalah (Dedi Supir, ID 10) dicabut & ditandai perlu diganti.
      final cbRina = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('pilih-petugas-api-12')),
      );
      expect(cbRina.value, isTrue);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('galat-unavailable-reasons-api')),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('galat-unavailable-reasons-api')),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Dedi Supir — Tersedia Senin 08.00–12.00 WIB, tidak mencakup 11.00–13.00 WIB.',
        ),
        findsWidgets,
      );
      expect(
        find.text('Draft catatan tetap aman setelah 409.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('peringatan-ganti-tim-api')),
        -250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('peringatan-ganti-tim-api')),
        findsOneWidget,
      );
      expect(find.text('Perlu diganti'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await laporanCubit.close();
      await jadwalCubit.close();
    },
  );
}
