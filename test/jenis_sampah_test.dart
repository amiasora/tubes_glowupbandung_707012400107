import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:tubes_glowupbandung_707012400107/db/database_helper.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/pages/buat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

Uint8List _buatFotoSintetis(int seed) {
  final gambar = img.Image(width: 160, height: 120);
  for (var y = 0; y < 120; y++) {
    for (var x = 0; x < 160; x++) {
      gambar.setPixelRgb(
        x,
        y,
        ((x * (seed + 2) + y * 3) % 230) + 15,
        ((y * (seed + 5) + x) % 220) + 20,
        (((x ^ y) * (seed + 3)) % 210) + 25,
      );
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 86));
}

List<FotoLaporan> _tigaFoto(int dasarSeed, DateTime waktu) => [
  FotoLaporan.baru(
    namaBerkas: 'slot1_$dasarSeed.jpg',
    bytes: _buatFotoSintetis(dasarSeed),
    metadata: MetadataPengambilan.kamera(slot: 1, diambilAtUtc: waktu),
  ),
  FotoLaporan.baru(
    namaBerkas: 'slot2_$dasarSeed.jpg',
    bytes: _buatFotoSintetis(dasarSeed + 7),
    metadata: MetadataPengambilan.kamera(slot: 2, diambilAtUtc: waktu),
  ),
  FotoLaporan.baru(
    namaBerkas: 'slot3_$dasarSeed.jpg',
    bytes: _buatFotoSintetis(dasarSeed + 19),
    metadata: MetadataPengambilan.kamera(slot: 3, diambilAtUtc: waktu),
  ),
];

const _daftar11Harapan = <String>[
  'Sisa makanan',
  'Daun, ranting, dan kayu',
  'Kertas dan kardus',
  'Plastik',
  'Logam',
  'Kaca',
  'Kain dan tekstil',
  'Karet dan kulit',
  'Sampah berbahaya rumah tangga (B3)',
  'Residu',
  'Jenis lain',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pembaruan Jenis Sampah & Migrasi SQLite v13 -> v14', () {
    late Directory folderUji;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      folderUji = await Directory.systemTemp.createTemp('gub_jenis_v14_');
      await databaseFactory.setDatabasesPath(folderUji.path);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => folderUji.path,
          );
    });

    tearDownAll(() async {
      SesiAkun.keluar();
      await DatabaseHelper.instance.tutupKoneksiUji();
      try {
        if (folderUji.existsSync()) {
          await folderUji.delete(recursive: true);
        }
      } catch (_) {}
    });

    test(
      '1. Instalasi baru (v14) menampilkan tepat 11 pilihan aktif berurutan, mempertahankan Kategori, dan menonaktifkan Organik & Kertas',
      () async {
        final db = await DatabaseHelper.instance.database;
        final ver = await db.rawQuery('PRAGMA user_version');
        expect(ver.single['user_version'], 14);

        final aktif = await DatabaseHelper.instance.ambilJenisSampahAktif();
        expect(aktif.length, 11);
        expect(aktif.map((j) => j.namaJenis).toList(), equals(_daftar11Harapan));

        // Kategori Laporan tetap utuh (Tumpukan sampah, Sampah liar).
        final kategori = await DatabaseHelper.instance.ambilKategoriAktif();
        expect(
          kategori.map((k) => k.namaKategori).toSet(),
          containsAll(['Tumpukan sampah', 'Sampah liar']),
        );

        final semua = await db.query('jenis_sampah', orderBy: 'id_jenis ASC');
        expect(semua.length, 13);
        final byNama = {for (final r in semua) r['nama_jenis'] as String: r};
        expect(byNama['Organik']?['id_jenis'], 1);
        expect(byNama['Organik']?['aktif'], 0);
        expect(byNama['Plastik']?['id_jenis'], 2);
        expect(byNama['Plastik']?['aktif'], 1);
        expect(byNama['Kertas']?['id_jenis'], 3);
        expect(byNama['Kertas']?['aktif'], 0);
        expect(byNama['Logam']?['id_jenis'], 4);
        expect(byNama['Logam']?['aktif'], 1);
        expect(byNama['Kaca']?['id_jenis'], 5);
        expect(byNama['Kaca']?['aktif'], 1);
        expect(byNama['Residu']?['id_jenis'], 6);
        expect(byNama['Residu']?['aktif'], 1);
      },
    );

    test(
      '2-5. Migrasi nyata v13 -> v14 mempertahankan laporan lama Organik/Kertas, memakai ulang ID, menolak pilihan nonaktif baru, anti duplikat saat buka ulang, dan multi-pilih Warga/Admin',
      () async {
        final db = await DatabaseHelper.instance.database;
        final kategori = await DatabaseHelper.instance.ambilKategoriAktif();
        final waktuLama = DateTime.utc(2026, 12, 1, 2, 0);

        // Turunkan kondisi DB ke simulasi nyata v13 (6 jenis lama aktif + 1 laporan lama
        // dengan Organik(1), Kertas(3), dan Plastik(2)), lalu tutup koneksi agar
        // DatabaseHelper.instance.database menjalankan onUpgrade(13 -> 14) asli.
        await db.execute('DELETE FROM jenis_sampah WHERE id_jenis > 6');
        await db.execute('UPDATE jenis_sampah SET aktif = 1 WHERE id_jenis <= 6');

        final idLaporanLama = await db.insert('laporan', {
          'kode_laporan': 'GUB-000901',
          'id_warga': 1,
          'id_kategori': kategori.first.idKategori,
          'deskripsi_laporan':
              'Laporan lama sebelum migrasi v14 dengan Organik dan Kertas.',
          'deskripsi_lokasi': 'Jl. Braga No. 12',
          'kecamatan': 'Sumur Bandung',
          'latitude': -6.917474,
          'longitude': 107.609810,
          'metode_lokasi': 'peta',
          'lokasi_dikonfirmasi_at_utc': waktuLama.toIso8601String(),
          'status_penanganan': 'Baru',
          'dibuat_at_utc': waktuLama.toIso8601String(),
          'kunci_kirim': 'laporan-lama-v13',
          'versi': 1,
          'alamat_peta':
              'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
          'nama_kategori_saat_kirim': kategori.first.namaKategori,
        });
        await db.insert('laporan_jenis', {
          'id_laporan': idLaporanLama,
          'id_jenis': 1, // Organik
        });
        await db.insert('laporan_jenis', {
          'id_laporan': idLaporanLama,
          'id_jenis': 3, // Kertas
        });
        await db.insert('laporan_jenis', {
          'id_laporan': idLaporanLama,
          'id_jenis': 2, // Plastik
        });
        await db.execute('PRAGMA user_version = 13');

        // Tutup koneksi lalu buka ulang melalui DatabaseHelper.instance -> memicu onUpgrade v13 -> v14 asli!
        await DatabaseHelper.instance.tutupKoneksiUji();
        final dbPasca = await DatabaseHelper.instance.database;

        final ver = await dbPasca.rawQuery('PRAGMA user_version');
        expect(ver.single['user_version'], 14);

        final aktifPasca = await DatabaseHelper.instance.ambilJenisSampahAktif();
        expect(aktifPasca.length, 11);
        expect(
          aktifPasca.map((j) => j.namaJenis).toList(),
          equals(_daftar11Harapan),
        );

        // Pastikan ID lama Plastik(2), Logam(4), Kaca(5), Residu(6) dipakai ulang & Organik(1)/Kertas(3) nonaktif.
        final semua = await dbPasca.query('jenis_sampah', orderBy: 'id_jenis ASC');
        expect(semua.length, 13);
        final byNama = {for (final r in semua) r['nama_jenis'] as String: r};
        expect(byNama['Organik']?['id_jenis'], 1);
        expect(byNama['Organik']?['aktif'], 0);
        expect(byNama['Plastik']?['id_jenis'], 2);
        expect(byNama['Plastik']?['aktif'], 1);
        expect(byNama['Kertas']?['id_jenis'], 3);
        expect(byNama['Kertas']?['aktif'], 0);
        expect(byNama['Logam']?['id_jenis'], 4);
        expect(byNama['Kaca']?['id_jenis'], 5);
        expect(byNama['Residu']?['id_jenis'], 6);

        // Laporan lama tetap menampilkan Organik & Kertas asli (tidak dipetakan ke Sisa makanan)
        // baik di Warga maupun di Admin.
        final jenisWargaLama = await DatabaseHelper.instance
            .ambilJenisSampahLaporan(idLaporan: idLaporanLama, idWarga: 1);
        expect(
          jenisWargaLama.map((j) => j.namaJenis).toSet(),
          equals({'Organik', 'Kertas', 'Plastik'}),
        );
        expect(
          jenisWargaLama.any((j) => j.namaJenis == 'Sisa makanan'),
          isFalse,
        );

        final bahanAdminLama = await DatabaseHelper.instance
            .ambilBahanPemeriksaan(idAdmin: 1, idLaporan: idLaporanLama);
        expect(bahanAdminLama, isNotNull);
        expect(
          bahanAdminLama!.jenis.map((j) => j.namaJenis).toSet(),
          equals({'Organik', 'Kertas', 'Plastik'}),
        );

        // Laporan baru tidak boleh memilih pilihan nonaktif (Organik id=1 / Kertas id=3).
        final waktuBaru = DateTime.utc(2026, 12, 9, 8, 0);
        await expectLater(
          DatabaseHelper.instance.tambahLaporan(
            LaporanSampah(
              idWarga: 1,
              idKategori: kategori.first.idKategori,
              deskripsiLaporan: 'Mencoba mengirim jenis nonaktif Organik.',
              deskripsiLokasi: 'Jl. Braga No. 58',
              kecamatan: 'Sumur Bandung',
              latitude: -6.917474,
              longitude: 107.609810,
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktuBaru,
              dibuatAtUtc: waktuBaru,
              kunciKirim: 'tolak-organik-lama',
            ),
            idJenisSampah: const [1],
            foto: _tigaFoto(10, waktuBaru),
          ),
          throwsStateError,
        );

        // Warga mengirim laporan baru dengan beberapa pilihan: Sisa makanan + Plastik.
        final idSisaMakanan = byNama['Sisa makanan']!['id_jenis'] as int;
        final idPlastik = byNama['Plastik']!['id_jenis'] as int;
        final laporanBaru = await DatabaseHelper.instance.tambahLaporan(
          LaporanSampah(
            idWarga: 1,
            idKategori: kategori.first.idKategori,
            deskripsiLaporan:
                'Tumpukan sisa makanan dan kantong plastik di pinggir jalan.',
            deskripsiLokasi: 'Jl. Braga No. 58',
            kecamatan: 'Sumur Bandung',
            latitude: -6.917474,
            longitude: 107.609810,
            metodeLokasi: MetodeLokasi.peta,
            lokasiDikonfirmasiAtUtc: waktuBaru,
            dibuatAtUtc: waktuBaru,
            kunciKirim: 'multi-sisa-makanan-plastik',
          ),
          idJenisSampah: [idSisaMakanan, idPlastik],
          foto: _tigaFoto(40, waktuBaru),
        );

        final jenisWargaBaru = await DatabaseHelper.instance
            .ambilJenisSampahLaporan(
              idLaporan: laporanBaru.idLaporan!,
              idWarga: 1,
            );
        expect(
          jenisWargaBaru.map((j) => j.namaJenis).toList(),
          equals(['Sisa makanan', 'Plastik']),
        );

        final bahanAdminBaru = await DatabaseHelper.instance
            .ambilBahanPemeriksaan(
              idAdmin: 1,
              idLaporan: laporanBaru.idLaporan!,
            );
        expect(bahanAdminBaru, isNotNull);
        expect(
          bahanAdminBaru!.jenis.map((j) => j.namaJenis).toList(),
          equals(['Sisa makanan', 'Plastik']),
        );

        // Pembukaan ulang aplikasi tidak menambah entri jenis sampah ganda.
        await DatabaseHelper.instance.tutupKoneksiUji();
        final dbBukaUlang = await DatabaseHelper.instance.database;
        final jumlahSetelahBukaUlang = await dbBukaUlang.query('jenis_sampah');
        expect(jumlahSetelahBukaUlang.length, 13);
        expect(
          (await DatabaseHelper.instance.ambilJenisSampahAktif()).length,
          11,
        );
      },
    );

    testWidgets(
      '6. UI BuatLaporan menampilkan 11 pilihan aktif (tanpa Organik/Kertas), multi-pilih, dan petunjuk saat Jenis lain dipilih; Ringkasan Warga & Detail Admin menampilkan label dengan benar',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 1000);
        addTearDown(tester.view.reset);

        late final AkunAktif warga;
        late final AkunAktif admin;
        late final int idLaporanMulti;
        late final int idLaporanLama;

        await tester.runAsync(() async {
          warga = (await SesiAkun.periksaKredensial(
            email: 'warga@glowup.test',
            kataSandi: SesiAkun.kataSandiDemo,
          ))!;
          admin = (await SesiAkun.periksaKredensial(
            email: 'admin@glowup.test',
            kataSandi: SesiAkun.kataSandiDemo,
          ))!;
          final daftar = await DatabaseHelper.instance.ambilLaporanWarga(1);
          idLaporanMulti = daftar
              .firstWhere((l) => l.kunciKirim == 'multi-sisa-makanan-plastik')
              .idLaporan!;
          idLaporanLama = daftar
              .firstWhere((l) => l.kunciKirim == 'laporan-lama-v13')
              .idLaporan!;
        });

        // A. Cek formulir BuatLaporan: 11 chip aktif, multi-pilih, dan petunjuk Jenis lain.
        SesiAkun.aktifkan(warga);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const BuatLaporan(idWarga: 1),
            ),
          );
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Sisa makanan').evaluate().isNotEmpty) break;
          }
        });

        for (final label in _daftar11Harapan) {
          expect(find.widgetWithText(FilterChip, label), findsOneWidget);
        }
        expect(find.widgetWithText(FilterChip, 'Organik'), findsNothing);
        expect(find.widgetWithText(FilterChip, 'Kertas'), findsNothing);
        expect(find.byKey(const ValueKey('petunjuk-jenis-lain')), findsNothing);

        // Pilih beberapa jenis sekaligus: Sisa makanan + Plastik + Jenis lain.
        final chipSisa = find.widgetWithText(FilterChip, 'Sisa makanan');
        final chipPlastik = find.widgetWithText(FilterChip, 'Plastik');
        final chipLain = find.widgetWithText(FilterChip, 'Jenis lain');
        await tester.ensureVisible(chipSisa);
        await tester.tap(chipSisa);
        await tester.pump();
        await tester.ensureVisible(chipPlastik);
        await tester.tap(chipPlastik);
        await tester.pump();

        expect(tester.widget<FilterChip>(chipSisa).selected, isTrue);
        expect(tester.widget<FilterChip>(chipPlastik).selected, isTrue);
        expect(find.byKey(const ValueKey('petunjuk-jenis-lain')), findsNothing);

        await tester.ensureVisible(chipLain);
        await tester.tap(chipLain);
        await tester.pump();

        // Petunjuk muncul dan merujuk ke kolom Deskripsi laporan yang sudah ada.
        expect(find.byKey(const ValueKey('petunjuk-jenis-lain')), findsOneWidget);
        expect(
          find.textContaining('kolom Deskripsi laporan'),
          findsOneWidget,
        );

        // Batalkan Jenis lain -> petunjuk hilang.
        await tester.tap(chipLain);
        await tester.pump();
        expect(find.byKey(const ValueKey('petunjuk-jenis-lain')), findsNothing);

        // B. Cek Ringkasan DetailLaporan Warga untuk laporan lama (Organik & Kertas).
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DetailLaporanTersimpan(
                idLaporan: idLaporanLama,
                idWarga: 1,
              ),
            ),
          );
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Organik').evaluate().isNotEmpty) break;
          }
        });
        expect(find.text('Organik'), findsOneWidget);
        expect(find.text('Kertas'), findsOneWidget);
        expect(find.text('Plastik'), findsOneWidget);

        // C. Cek Detail PemeriksaanAdmin untuk laporan baru (Sisa makanan + Plastik).
        SesiAkun.aktifkan(admin);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PemeriksaanAdmin(
                    akun: admin,
                    idLaporan: idLaporanMulti,
                    onBerubah: () {},
                  ),
                ),
              ),
            ),
          );
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('Sisa makanan').evaluate().isNotEmpty) break;
          }
        });
        expect(find.text('Sisa makanan'), findsOneWidget);
        expect(find.text('Plastik'), findsOneWidget);
      },
    );
  });
}
