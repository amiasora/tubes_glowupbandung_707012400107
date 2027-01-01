import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/utils/filter_riwayat_warga.dart';

LaporanSampah _buatLaporan({
  required int id,
  required String kode,
  required DateTime dibuatAtUtc,
  StatusPenanganan status = StatusPenanganan.baru,
}) => LaporanSampah(
  idLaporan: id,
  kodeLaporan: kode,
  idWarga: 1,
  idKategori: 1,
  namaKategoriSaatKirim: 'Tumpukan sampah',
  deskripsiLaporan: 'Deskripsi $kode',
  deskripsiLokasi: 'Patokan $kode',
  kecamatan: 'Sumur Bandung',
  latitude: -6.917474,
  longitude: 107.60981,
  metodeLokasi: MetodeLokasi.peta,
  lokasiDikonfirmasiAtUtc: dibuatAtUtc,
  dibuatAtUtc: dibuatAtUtc,
  kunciKirim: kode,
  statusPenanganan: status,
);

void main() {
  tearDown(() {
    SesiAkun.keluar();
  });

  group('FilterRiwayatWarga — validasi & penyaringan WIB', () {
    // 22 Des 2026 pukul 15:00 WIB = 2026-12-22T08:00:00Z
    final sekarangSiangUtc = DateTime.utc(2026, 12, 22, 8, 0, 0);

    test('hari ini WIB diterima, tanggal mendatang dan rentang terbalik ditolak', () {
      final hariIni = FilterRiwayatWarga.hariIniWib(sekarangSiangUtc);
      expect(hariIni, DateTime(2026, 12, 22));

      // Hari ini (sehari penuh) valid
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 22),
          akhir: DateTime(2026, 12, 22),
          sekarangUtc: sekarangSiangUtc,
        ),
        isNull,
      );

      // Tanggal awal mendatang ditolak
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 23),
          akhir: null,
          sekarangUtc: sekarangSiangUtc,
        ),
        contains('melebihi hari ini'),
      );

      // Tanggal akhir mendatang ditolak
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 20),
          akhir: DateTime(2026, 12, 23),
          sekarangUtc: sekarangSiangUtc,
        ),
        contains('melebihi hari ini'),
      );

      // Rentang terbalik ditolak
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 22),
          akhir: DateTime(2026, 12, 20),
          sekarangUtc: sekarangSiangUtc,
        ),
        contains('sama atau setelah tanggal awal'),
      );
    });

    test('batas zona waktu WIB vs UTC: 18:30Z sudah menjadi hari berikutnya di WIB', () {
      // 2026-12-22T18:30:00Z = 2026-12-23 01:30 WIB
      final diniHariWibDalamUtc = DateTime.utc(2026, 12, 22, 18, 30, 0);
      expect(
        FilterRiwayatWarga.hariIniWib(diniHariWibDalamUtc),
        DateTime(2026, 12, 23),
      );
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 23),
          akhir: DateTime(2026, 12, 23),
          sekarangUtc: diniHariWibDalamUtc,
        ),
        isNull,
      );
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 24),
          sekarangUtc: diniHariWibDalamUtc,
        ),
        contains('melebihi hari ini'),
      );
    });

    test('jam mendatang pada hari ini WIB ditolak bila validasiJam aktif', () {
      // Sekarang = 22 Des 2026 15:00 WIB -> 15:01 WIB mendatang, 14:59 WIB valid
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 22, 15, 1),
          sekarangUtc: sekarangSiangUtc,
          validasiJam: true,
        ),
        contains('waktu'),
      );
      expect(
        FilterRiwayatWarga.validasiRentangTanggal(
          awal: DateTime(2026, 12, 22, 14, 59),
          akhir: DateTime(2026, 12, 22, 15, 0),
          sekarangUtc: sekarangSiangUtc,
          validasiJam: true,
        ),
        isNull,
      );
    });

    test('filter sehari penuh mencakup 00:00:00 WIB hingga 23:59:59.999 WIB dan mengecualikan hari lain', () {
      final daftar = <LaporanSampah>[
        // 21 Des 2026 23:59:59 WIB = 21 Des 16:59:59Z -> DI LUAR 22 Des
        _buatLaporan(
          id: 1,
          kode: 'GUB-KEMARIN-MALAM',
          dibuatAtUtc: DateTime.utc(2026, 12, 21, 16, 59, 59),
          status: StatusPenanganan.diterima,
        ),
        // 22 Des 2026 00:00:00 WIB = 21 Des 17:00:00Z -> MASUK 22 Des
        _buatLaporan(
          id: 2,
          kode: 'GUB-PAGI-0000',
          dibuatAtUtc: DateTime.utc(2026, 12, 21, 17, 0, 0),
          status: StatusPenanganan.baru,
        ),
        // 22 Des 2026 23:59:59.999 WIB = 22 Des 16:59:59.999Z -> MASUK 22 Des
        _buatLaporan(
          id: 3,
          kode: 'GUB-MALAM-2359',
          dibuatAtUtc: DateTime.utc(2026, 12, 22, 16, 59, 59, 999),
          status: StatusPenanganan.diterima,
        ),
        // 23 Des 2026 00:00:00 WIB = 22 Des 17:00:00Z -> DI LUAR 22 Des
        _buatLaporan(
          id: 4,
          kode: 'GUB-BESOK-0000',
          dibuatAtUtc: DateTime.utc(2026, 12, 22, 17, 0, 0),
          status: StatusPenanganan.diterima,
        ),
      ];

      final sehariPenuh = FilterRiwayatWarga.saring(
        sumber: daftar,
        tanggalAwalWib: DateTime(2026, 12, 22),
        tanggalAkhirWib: DateTime(2026, 12, 22),
      );
      expect(
        sehariPenuh.map((e) => e.kodeLaporan),
        ['GUB-PAGI-0000', 'GUB-MALAM-2359'],
      );

      // Gabungan tanggal + status
      final gabungan = FilterRiwayatWarga.saring(
        sumber: daftar,
        status: StatusPenanganan.diterima,
        tanggalAwalWib: DateTime(2026, 12, 22),
        tanggalAkhirWib: DateTime(2026, 12, 22),
      );
      expect(gabungan.map((e) => e.kodeLaporan), ['GUB-MALAM-2359']);

      // Tanggal awal saja
      final mulai22 = FilterRiwayatWarga.saring(
        sumber: daftar,
        tanggalAwalWib: DateTime(2026, 12, 22),
      );
      expect(
        mulai22.map((e) => e.kodeLaporan),
        ['GUB-PAGI-0000', 'GUB-MALAM-2359', 'GUB-BESOK-0000'],
      );

      // Tanggal akhir saja
      final sampai21 = FilterRiwayatWarga.saring(
        sumber: daftar,
        tanggalAkhirWib: DateTime(2026, 12, 21),
      );
      expect(sampai21.map((e) => e.kodeLaporan), ['GUB-KEMARIN-MALAM']);
    });
  });

  testWidgets(
    'UI RiwayatLaporan (mode API): label tanggal dibuat WIB, hari ini dapat dipilih, tanggal mendatang diblokir di kalender, sehari penuh termasuk 23:59 WIB, rentang terbalik ditolak, gabungan status, hasil kosong, dan Reset',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Bekukan waktu sekarang: 22 Des 2026 22:00 WIB (2026-12-22T15:00:00Z)
      DateTime waktuBekuUtc() => DateTime.utc(2026, 12, 22, 15, 0, 0);

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/warga/laporan' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 10,
                  'kode_laporan': 'GUB-000010',
                  'status': 'Diterima',
                  'kategori_nama_snapshot': 'Tumpukan sampah',
                  'dibuat_pada_utc': '2026-12-22T16:59:30Z', // 22 Des 23:59 WIB
                  'lokasi': {
                    'kecamatan': 'Sumur Bandung',
                    'patokan': 'Laporan menjelang tengah malam WIB',
                  },
                },
                {
                  'id': 9,
                  'kode_laporan': 'GUB-000009',
                  'status': 'Baru',
                  'kategori_nama_snapshot': 'Sampah liar',
                  'dibuat_pada_utc': '2026-12-21T17:05:00Z', // 22 Des 00:05 WIB
                  'lokasi': {
                    'kecamatan': 'Coblong',
                    'patokan': 'Laporan dini hari WIB',
                  },
                },
                {
                  'id': 8,
                  'kode_laporan': 'GUB-000008',
                  'status': 'Diterima',
                  'kategori_nama_snapshot': 'Tumpukan sampah',
                  'dibuat_pada_utc': '2026-12-20T16:05:00Z', // 20 Des 23:05 WIB
                  'lokasi': {
                    'kecamatan': 'Sumur Bandung',
                    'patokan': 'Laporan dua hari lalu',
                  },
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
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-filter',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: MaterialApp(
            home: RiwayatLaporan(
              idWarga: 1,
              sekarangUtc: waktuBekuUtc,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Label jelas menyatakan tanggal laporan dibuat (WIB)
      expect(find.textContaining('tanggal laporan dibuat (WIB)'), findsOneWidget);
      expect(find.text('3 dari 3 laporan'), findsOneWidget);

      // 1. Buka DatePicker Tanggal awal -> hari 23 (mendatang) tidak bisa dipilih; hari 22 (hari ini) bisa dipilih
      await tester.tap(find.byKey(const ValueKey('tombol-tanggal-awal-warga')));
      await tester.pumpAndSettle();
      // Ketuk tanggal 23 (mendatang) -> tidak mengubah pilihan dari 22
      await tester.tap(find.text('23'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih'));
      await tester.pumpAndSettle();
      // Yang terpilih tetap hari ini 22/12/2026 (bukan 23/12/2026)
      expect(find.text('Tanggal awal (dibuat) · 22/12/2026'), findsOneWidget);
      expect(find.textContaining('23/12/2026'), findsNothing);

      // 2. Pilih Tanggal akhir = 20/12/2026 -> rentang terbalik -> ditolak dengan pesan jelas
      await tester.tap(find.byKey(const ValueKey('tombol-tanggal-akhir-warga')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tombol-terapkan-filter-warga')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('galat-filter-riwayat-warga')),
        findsOneWidget,
      );
      expect(
        find.textContaining('sama atau setelah tanggal awal'),
        findsOneWidget,
      );
      // Daftar tidak berubah menjadi kosong saat validasi gagal
      expect(find.text('3 dari 3 laporan'), findsOneWidget);

      // 3. Perbaiki Tanggal akhir = 22/12/2026 -> sehari penuh mencakup 00:05 WIB & 23:59 WIB
      await tester.tap(find.byKey(const ValueKey('tombol-tanggal-akhir-warga')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('22'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tombol-terapkan-filter-warga')));
      await tester.pumpAndSettle();
      expect(find.text('2 dari 3 laporan'), findsOneWidget);
      expect(find.text('GUB-000010'), findsOneWidget);
      expect(find.text('GUB-000009'), findsOneWidget);
      expect(find.text('GUB-000008'), findsNothing);

      // 4. Gabungkan dengan Status = Menunggu verifikasi (Baru) -> hanya GUB-000009
      await tester.tap(find.byType(DropdownButtonFormField<StatusPenanganan>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menunggu verifikasi').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-terapkan-filter-warga')));
      await tester.pumpAndSettle();

      expect(find.text('1 dari 3 laporan'), findsOneWidget);
      expect(find.text('GUB-000009'), findsOneWidget);
      expect(find.text('GUB-000010'), findsNothing);
      // Ringkasan filter aktif konsisten memakai 'Menunggu verifikasi' (bukan 'Baru')
      expect(
        find.textContaining('Status: Menunggu verifikasi'),
        findsOneWidget,
      );

      // 5. Kombinasi hasil kosong (Status Selesai + 22/12/2026) -> tampil pesan kosong + Reset Filter
      await tester.tap(find.byType(DropdownButtonFormField<StatusPenanganan>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesai').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tombol-terapkan-filter-warga')));
      await tester.pumpAndSettle();

      expect(find.text('0 dari 3 laporan'), findsOneWidget);
      expect(find.text('Tidak ada laporan sesuai filter'), findsOneWidget);

      // Klik Reset Filter -> mengembalikan semua 3 laporan
      await tester.tap(find.byKey(const ValueKey('tombol-reset-filter-warga')));
      await tester.pumpAndSettle();
      expect(find.text('3 dari 3 laporan'), findsOneWidget);
      expect(find.text('GUB-000008'), findsOneWidget);

      await wargaCubit.close();
    },
  );
}
