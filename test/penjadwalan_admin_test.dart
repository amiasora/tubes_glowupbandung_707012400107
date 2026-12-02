import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tubes_glowupbandung_707012400107/db/database_helper.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/jadwal_pengangkutan.dart';
import 'package:tubes_glowupbandung_707012400107/models/ketersediaan_petugas.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/models/verifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/jadwal_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/kerangka_warga.dart';

Uint8List _buatJpg(double sudut, double zoom, {int geserX = 0}) {
  const lebar = 240;
  const tinggi = 180;
  final gambar = img.Image(width: lebar, height: tinggi);
  for (var y = 0; y < tinggi; y++) {
    final ny = y / tinggi;
    for (var x = 0; x < lebar; x++) {
      final nx = ((x + geserX) / lebar - 0.5) / zoom + 0.5;
      final r = (80 + 90 * math.sin((nx * 4 + sudut) * math.pi)).round();
      final g = (95 + 80 * math.cos((ny * 5 - sudut) * math.pi)).round();
      final b = (110 + 70 * math.sin((nx * 3 + ny * 3 + zoom) * math.pi))
          .round();
      gambar.setPixelRgb(
        x,
        y,
        r.clamp(0, 255),
        g.clamp(0, 255),
        b.clamp(0, 255),
      );
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 86));
}

DateTime _utcDariWib(DateTime tanggalWib, int jam, [int menit = 0]) =>
    DateTime.utc(
      tanggalWib.year,
      tanggalWib.month,
      tanggalWib.day,
      jam,
      menit,
    ).subtract(const Duration(hours: 7));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final database = DatabaseHelper.instance;
  late Directory direktoriUji;
  late AkunAktif admin;
  late AkunAktif petugasA;
  late DateTime tanggalTargetWib;
  late HariKetersediaan hariTarget;
  late DateTime tanggalLainWib;
  late HariKetersediaan hariLain;

  Future<LaporanSampah> buatLaporanSesuai(String kunci) async {
    final idKategori = (await database.ambilKategoriAktif()).first.idKategori;
    final idJenis = (await database.ambilJenisSampahAktif()).first.idJenis;
    final waktu = DateTime.utc(2026, 12, 1, 5, 0);

    final laporan = await database.tambahLaporan(
      LaporanSampah(
        idWarga: 1,
        idKategori: idKategori,
        deskripsiLaporan: 'Tumpukan sampah pasar yang perlu dijadwalkan.',
        deskripsiLokasi: 'Dekat tikungan jalan Braga',
        alamatPeta:
            'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
        kecamatan: 'Sumur Bandung',
        latitude: -6.917474,
        longitude: 107.609810,
        metodeLokasi: MetodeLokasi.peta,
        lokasiDikonfirmasiAtUtc: waktu,
        dibuatAtUtc: waktu,
        kunciKirim: kunci,
      ),
      idJenisSampah: [idJenis],
      foto: [
        FotoLaporan.baru(namaBerkas: 'f1.jpg', bytes: _buatJpg(0.0, 1.0)),
        FotoLaporan.baru(
          namaBerkas: 'f2.jpg',
          bytes: _buatJpg(0.9, 1.3, geserX: 40),
        ),
        FotoLaporan.baru(
          namaBerkas: 'f3.jpg',
          bytes: _buatJpg(-0.8, 2.1, geserX: -30),
        ),
      ],
    );

    await database.simpanVerifikasi(
      idAdmin: admin.id,
      idLaporan: laporan.idLaporan!,
      versi: 1,
      hasil: HasilVerifikasi.sesuai,
      kesimpulan: 'Terverifikasi sesuai untuk pengangkutan.',
    );

    return laporan;
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    direktoriUji = await Directory.systemTemp.createTemp('gub-admin-jadwal-');
    await databaseFactory.setDatabasesPath(direktoriUji.path);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => direktoriUji.path,
        );

    admin = (await SesiAkun.periksaKredensial(
      email: 'admin@glowup.test',
      kataSandi: SesiAkun.kataSandiDemo,
    ))!;
    petugasA = (await SesiAkun.periksaKredensial(
      email: 'petugas@glowup.test',
      kataSandi: SesiAkun.kataSandiDemo,
    ))!;

    // Tambah petugas uji tambahan agar seluruh kondisi (Driver/Petugas Angkut/
    // Belum diatur + tersedia penuh/sebagian/belum isi slot/bentrok) bisa diuji.
    final db = await database.database;
    for (final data in const [
      (3, 'Petugas C', 'PTG-003'),
      (4, 'Petugas D', 'PTG-004'),
      (5, 'Petugas E', 'PTG-005'),
      (6, 'Petugas F', 'PTG-006'),
    ]) {
      await db.insert('petugas', {
        'id_petugas': data.$1,
        'nama': data.$2,
        'aktif': 1,
        'kode_pegawai': data.$3,
      });
    }

    final sekarangWib = DateTime.now().toUtc().add(const Duration(hours: 7));
    tanggalTargetWib = DateTime(
      sekarangWib.year,
      sekarangWib.month,
      sekarangWib.day,
    ).add(const Duration(days: 2));
    hariTarget = HariKetersediaan.dariTanggalWib(tanggalTargetWib);

    tanggalLainWib = tanggalTargetWib.add(const Duration(days: 1));
    hariLain = HariKetersediaan.dariTanggalWib(tanggalLainWib);

    // Petugas A (1): tersedia penuh 09.00-12.00 pada hariTarget
    await database.simpanKetersediaanHari(
      idPetugas: 1,
      hari: hariTarget,
      jamMulaiDaftar: const [9, 10, 11],
    );
    // Petugas B (2): tersedia sebagian pada hariTarget (hanya 09.00-10.00),
    // tetapi tersedia penuh 09.00-11.00 pada hariLain
    await database.simpanKetersediaanHari(
      idPetugas: 2,
      hari: hariTarget,
      jamMulaiDaftar: const [9],
    );
    await database.simpanKetersediaanHari(
      idPetugas: 2,
      hari: hariLain,
      jamMulaiDaftar: const [9, 10],
    );
    // Petugas C (3): belum mengisi slot sama sekali.
    // Petugas D (4): punya slot 09.00-12.00 pada hariTarget (nanti diberi tugas 09.00-11.00)
    await database.simpanKetersediaanHari(
      idPetugas: 4,
      hari: hariTarget,
      jamMulaiDaftar: const [9, 10, 11],
    );
    // Petugas E (5): tersedia penuh 09.00-12.00 pada hariTarget
    await database.simpanKetersediaanHari(
      idPetugas: 5,
      hari: hariTarget,
      jamMulaiDaftar: const [9, 10, 11],
    );
    // Petugas F (6): tersedia penuh 09.00-12.00 pada hariTarget, namun perannya Belum diatur
    await database.simpanKetersediaanHari(
      idPetugas: 6,
      hari: hariTarget,
      jamMulaiDaftar: const [9, 10, 11],
    );
  });

  group('Migrasi SQLite v12 ke v13', () {
    test(
      'mempertahankan petugas, slot ketersediaan, serta jadwal lama dan membiarkan peran lama NULL (Belum diatur)',
      () async {
        final pathV12 = p.join(direktoriUji.path, 'uji_migrasi_v12.db');
        final dbV12 = await databaseFactory.openDatabase(
          pathV12,
          options: OpenDatabaseOptions(
            version: 12,
            onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE petugas (
                  id_petugas INTEGER PRIMARY KEY,
                  nama TEXT NOT NULL,
                  aktif INTEGER NOT NULL DEFAULT 1,
                  kode_pegawai TEXT
                )
              ''');
              await db.execute('''
                CREATE UNIQUE INDEX idx_petugas_kode_pegawai
                ON petugas(kode_pegawai)
              ''');
              await db.execute('''
                CREATE TABLE ketersediaan_petugas (
                  id_ketersediaan INTEGER PRIMARY KEY AUTOINCREMENT,
                  kode_pegawai TEXT NOT NULL REFERENCES petugas(kode_pegawai),
                  hari TEXT NOT NULL,
                  jam_mulai TEXT NOT NULL,
                  jam_selesai TEXT NOT NULL,
                  diperbarui_at_utc TEXT NOT NULL
                )
              ''');
              await db.execute('''
                CREATE TABLE jadwal (
                  id_jadwal INTEGER PRIMARY KEY AUTOINCREMENT,
                  status_jadwal TEXT NOT NULL DEFAULT 'Terjadwal'
                )
              ''');
              await db.execute('''
                CREATE TABLE jadwal_petugas (
                  id_jadwal INTEGER NOT NULL REFERENCES jadwal(id_jadwal),
                  id_petugas INTEGER NOT NULL REFERENCES petugas(id_petugas),
                  peran_tugas TEXT NOT NULL,
                  PRIMARY KEY (id_jadwal, id_petugas)
                )
              ''');
              await db.insert('petugas', {
                'id_petugas': 1,
                'nama': 'Driver Budi',
                'kode_pegawai': 'PTG-001',
              });
              await db.insert('petugas', {
                'id_petugas': 2,
                'nama': 'Petugas B',
                'kode_pegawai': 'PTG-002',
              });
              await db.insert('ketersediaan_petugas', {
                'kode_pegawai': 'PTG-001',
                'hari': 'Senin',
                'jam_mulai': '09:00',
                'jam_selesai': '10:00',
                'diperbarui_at_utc': '2026-12-01T00:00:00Z',
              });
              final idJadwal = await db.insert('jadwal', {
                'status_jadwal': 'Terjadwal',
              });
              await db.insert('jadwal_petugas', {
                'id_jadwal': idJadwal,
                'id_petugas': 1,
                'peran_tugas': 'Koordinator',
              });
            },
          ),
        );
        await dbV12.close();

        final dbV13 = await databaseFactory.openDatabase(
          pathV12,
          options: OpenDatabaseOptions(
            version: 13,
            onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            onUpgrade: (db, lama, baru) async {
              expect(lama, 12);
              expect(baru, 13);
              await db.execute('''
                ALTER TABLE petugas
                ADD COLUMN peran_operasional TEXT
                  CHECK (
                    peran_operasional IS NULL
                    OR peran_operasional IN ('Driver', 'Petugas Angkut')
                  )
              ''');
            },
          ),
        );

        final petugasRows = await dbV13.query('petugas', orderBy: 'id_petugas');
        expect(petugasRows.length, 2);
        // Tidak menebak dari nama ('Driver Budi'), kode pegawai, atau Koordinator
        expect(petugasRows[0]['peran_operasional'], isNull);
        expect(petugasRows[1]['peran_operasional'], isNull);
        expect(
          PeranOperasionalPetugas.dariDatabase(
            petugasRows[0]['peran_operasional'],
          ),
          isNull,
        );

        // Slot ketersediaan & jadwal lama tetap utuh
        expect((await dbV13.query('ketersediaan_petugas')).length, 1);
        expect((await dbV13.query('jadwal')).length, 1);
        expect((await dbV13.query('jadwal_petugas')).length, 1);

        // CHECK constraint menolak nilai peran yang tidak sah
        await expectLater(
          dbV13.update(
            'petugas',
            {'peran_operasional': 'Koordinator'},
            where: 'id_petugas = ?',
            whereArgs: [1],
          ),
          throwsA(isA<DatabaseException>()),
        );
        await dbV13.close();
      },
    );
  });

  group('Peran Operasional, Komposisi Tim, Ketersediaan, & Bentrok', () {
    test(
      'peran default Belum diatur, pemisahan Driver/Petugas Angkut, aturan komposisi, Driver sebagai Koordinator, bentrok, back-to-back, dan edit',
      () async {
        // 1. Awalnya semua petugas belum punya peran (Belum diatur, tidak ditebak)
        final awalMaster = await database.ambilDaftarPetugasOperasional(
          admin.id,
        );
        expect(awalMaster.every((p) => p.peranOperasional == null), isTrue);
        expect(awalMaster.every((p) => p.labelPeran == 'Belum diatur'), isTrue);

        final awalKandidat = await database.ambilKandidatPetugasJadwal(
          idAdmin: admin.id,
          mulai: _utcDariWib(tanggalTargetWib, 9),
          selesai: _utcDariWib(tanggalTargetWib, 11),
        );
        expect(awalKandidat.skemaPeranOperasionalTersedia, isTrue);
        expect(awalKandidat.daftarDriver, isEmpty);
        expect(awalKandidat.daftarPetugasAngkut, isEmpty);
        expect(awalKandidat.daftarBelumDiatur.length, awalMaster.length);
        // Meskipun slot PTG-001 lengkap, belum bisa dipilih sebelum perannya diatur
        final ptg1Awal = awalKandidat.kandidat.firstWhere(
          (k) => k.idPetugas == 1,
        );
        expect(ptg1Awal.status, StatusKandidatPetugas.tersedia);
        expect(ptg1Awal.peranBelumDiatur, isTrue);
        expect(ptg1Awal.bisaDipilih, isFalse);

        // Simpan ditolak bila peran belum diatur
        final lapUjiPeran = await buatLaporanSesuai('lap-uji-peran');
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {1, 5},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('Peran operasional belum diatur'),
            ),
          ),
        );

        // 2. Admin mengatur peran operasional:
        //    PTG-001 & PTG-004 -> Driver
        //    PTG-002, PTG-003, PTG-005 -> Petugas Angkut
        //    PTG-006 -> tetap Belum diatur
        await database.perbaruiPeranOperasionalPetugas(
          idAdmin: admin.id,
          idPetugas: 1,
          peranOperasional: PeranOperasionalPetugas.driver,
        );
        await database.perbaruiPeranOperasionalPetugas(
          idAdmin: admin.id,
          idPetugas: 2,
          peranOperasional: PeranOperasionalPetugas.petugasAngkut,
        );
        await database.perbaruiPeranOperasionalPetugas(
          idAdmin: admin.id,
          idPetugas: 3,
          peranOperasional: PeranOperasionalPetugas.petugasAngkut,
        );
        await database.perbaruiPeranOperasionalPetugas(
          idAdmin: admin.id,
          idPetugas: 4,
          peranOperasional: PeranOperasionalPetugas.driver,
        );
        await database.perbaruiPeranOperasionalPetugas(
          idAdmin: admin.id,
          idPetugas: 5,
          peranOperasional: PeranOperasionalPetugas.petugasAngkut,
        );

        // Beri tugas 09.00-11.00 WIB pada Driver D (4) + Petugas Angkut E (5)
        // dengan Driver D sebagai Koordinator!
        final lapBentrok = await buatLaporanSesuai('lap-bentrok-d-e');
        await database.simpanJadwalPengangkutan(
          idAdmin: admin.id,
          idLaporan: lapBentrok.idLaporan!,
          versiLaporan: 2,
          mulai: _utcDariWib(tanggalTargetWib, 9),
          selesai: _utcDariWib(tanggalTargetWib, 11),
          idTim: const {4, 5},
          idKoordinator: 4,
          catatan: 'Driver D bertindak sebagai Koordinator.',
        );
        final detailJadwalD = (await database.ambilDetailJadwalAktifAdmin(
          idAdmin: admin.id,
          idLaporan: lapBentrok.idLaporan!,
        ))!;
        expect(detailJadwalD.idKoordinator, 4);

        // Tambah 1 lagi Petugas Angkut tersedia penuh (PTG-007) agar ada
        // kandidat Petugas Angkut yang bebas pada 09.00-11.00 selain E (bentrok).
        final db = await database.database;
        await db.insert('petugas', {
          'id_petugas': 7,
          'nama': 'Petugas G',
          'aktif': 1,
          'kode_pegawai': 'PTG-007',
          'peran_operasional': PeranOperasionalPetugas.petugasAngkut.label,
        });
        await database.simpanKetersediaanHari(
          idPetugas: 7,
          hari: hariTarget,
          jamMulaiDaftar: const [9, 10, 11],
        );

        // 3. Cek pemisahan kelompok & 4 status pada 09.00-11.00 WIB
        final hasil = await database.ambilKandidatPetugasJadwal(
          idAdmin: admin.id,
          mulai: _utcDariWib(tanggalTargetWib, 9),
          selesai: _utcDariWib(tanggalTargetWib, 11),
        );
        expect(hasil.kebutuhan.hari, hariTarget);
        expect(hasil.kebutuhan.labelSlot, ['09.00–10.00', '10.00–11.00']);
        expect(hasil.daftarDriver.map((k) => k.idPetugas), [1, 4]);
        expect(
          hasil.daftarPetugasAngkut.map((k) => k.idPetugas).toSet(),
          {2, 3, 5, 7},
        );
        expect(hasil.daftarBelumDiatur.map((k) => k.idPetugas), [6]);

        KandidatPetugasJadwal cari(int id) =>
            hasil.kandidat.firstWhere((k) => k.idPetugas == id);
        expect(cari(1).status, StatusKandidatPetugas.tersedia);
        expect(cari(1).bisaDipilih, isTrue);
        expect(cari(7).status, StatusKandidatPetugas.tersedia);
        expect(cari(7).bisaDipilih, isTrue);
        expect(cari(2).status, StatusKandidatPetugas.tersediaSebagian);
        expect(cari(2).slotKurang, [10]);
        expect(cari(3).status, StatusKandidatPetugas.belumMengisiSlot);
        expect(cari(4).status, StatusKandidatPetugas.bentrok);
        expect(cari(5).status, StatusKandidatPetugas.bentrok);
        expect(cari(6).status, StatusKandidatPetugas.tersedia);
        expect(cari(6).peranBelumDiatur, isTrue);
        expect(cari(6).bisaDipilih, isFalse);

        // 4. Validasi komposisi tim & slot/bentrok saat simpan:
        //    a) Tanpa Driver (hanya Petugas Angkut 7)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {7},
            idKoordinator: 7,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('tepat 1 Driver'),
            ),
          ),
        );
        //    b) Tanpa Petugas Angkut (hanya Driver 1)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {1},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('minimal 1 Petugas Angkut'),
            ),
          ),
        );
        //    c) Dua Driver sekaligus (1 & 4) pada slot bebas 11.00-12.00
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 11),
            selesai: _utcDariWib(tanggalTargetWib, 12),
            idTim: const {1, 4, 7},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('hanya boleh memiliki 1 Driver'),
            ),
          ),
        );
        //    d) Anggota Belum diatur (Driver 1 + Belum diatur 6)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {1, 6},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('Peran operasional belum diatur'),
            ),
          ),
        );
        //    e) Tersedia sebagian (Driver 1 + Petugas Angkut B)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {1, 2},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('10.00–11.00'),
            ),
          ),
        );
        //    f) Belum isi slot (Driver 1 + Petugas Angkut C)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {1, 3},
            idKoordinator: 1,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('belum mengisi slot'),
            ),
          ),
        );
        //    g) Bentrok (Driver 4 + Petugas Angkut 7 pada 09.00-11.00)
        await expectLater(
          database.simpanJadwalPengangkutan(
            idAdmin: admin.id,
            idLaporan: lapUjiPeran.idLaporan!,
            versiLaporan: 2,
            mulai: _utcDariWib(tanggalTargetWib, 9),
            selesai: _utcDariWib(tanggalTargetWib, 11),
            idTim: const {4, 7},
            idKoordinator: 4,
            catatan: '',
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains(lapBentrok.kodeLaporan!),
            ),
          ),
        );

        // 5. Back-to-back: Driver 4 + Petugas Angkut 5 pada 11.00-12.00 WIB
        //    (tepat setelah 09.00-11.00 berakhir) dengan Driver 4 sebagai Koordinator!
        await database.simpanJadwalPengangkutan(
          idAdmin: admin.id,
          idLaporan: lapUjiPeran.idLaporan!,
          versiLaporan: 2,
          mulai: _utcDariWib(tanggalTargetWib, 11),
          selesai: _utcDariWib(tanggalTargetWib, 12),
          idTim: const {4, 5},
          idKoordinator: 4,
          catatan: 'Back-to-back 11.00-12.00 WIB.',
        );

        // 6. Edit jadwal (idJadwalDiganti): jadwal sendiri tidak dianggap bentrok
        await database.simpanJadwalPengangkutan(
          idAdmin: admin.id,
          idLaporan: lapBentrok.idLaporan!,
          versiLaporan: 3,
          idJadwalDiganti: detailJadwalD.jadwal.id,
          mulai: _utcDariWib(tanggalTargetWib, 9),
          selesai: _utcDariWib(tanggalTargetWib, 11),
          idTim: const {4, 5},
          idKoordinator: 5, // Koordinator juga boleh dari Petugas Angkut
          catatan: 'Diperbarui dengan Petugas Angkut sebagai Koordinator.',
        );

        // 7. Penugasan valid muncul di akun Petugas D & E
        final tugasD = await database.ambilPenugasanPetugas(4);
        final tugasE = await database.ambilPenugasanPetugas(5);
        expect(tugasD.length, 2);
        expect(tugasE.length, 2);
        expect(
          tugasD.any(
            (t) =>
                t.kodeLaporan == lapUjiPeran.kodeLaporan &&
                t.peranTugas == 'Koordinator',
          ),
          isTrue,
        );
        expect(
          tugasE.any(
            (t) =>
                t.kodeLaporan == lapBentrok.kodeLaporan &&
                t.peranTugas == 'Koordinator',
          ),
          isTrue,
        );

        // 8. Ganti tanggal WIB ke hariLain -> Petugas B (Petugas Angkut) tersedia penuh
        final hasilHariLain = await database.ambilKandidatPetugasJadwal(
          idAdmin: admin.id,
          mulai: _utcDariWib(tanggalLainWib, 9),
          selesai: _utcDariWib(tanggalLainWib, 11),
        );
        expect(hasilHariLain.kebutuhan.hari, hariLain);
        expect(
          hasilHariLain.daftarPetugasAngkut
              .firstWhere((k) => k.idPetugas == 2)
              .status,
          StatusKandidatPetugas.tersedia,
        );
      },
    );
  });

  group('UI Form JadwalAdmin Driver & Petugas Angkut (HP 360px & Desktop 1366px)', () {
    testWidgets(
      'memisahkan Driver, Petugas Angkut, dan Belum diatur; atur peran dari form; validasi komposisi; Driver sebagai Koordinator; muncul di Petugas; dan Jadwalkan ulang',
      (tester) async {
        late final LaporanSampah lapUi;
        await tester.runAsync(() async {
          lapUi = await buatLaporanSesuai('lap-ui-driver-angkut');
        });

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          SesiAkun.keluar();
        });

        // 1. Desktop 1366px: kelompok Driver, Petugas Angkut, dan Belum diatur tampil jelas
        SesiAkun.aktifkan(admin);
        tester.view.physicalSize = const Size(1366, 768);
        tester.view.devicePixelRatio = 1.0;

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: JadwalAdmin(
                akun: admin,
                idLaporan: lapUi.idLaporan!,
                kodeLaporan: lapUi.kodeLaporan!,
                versiLaporan: 2,
                tanggalAwal: tanggalTargetWib,
                mulaiAwal: const TimeOfDay(hour: 9, minute: 0),
                selesaiAwal: const TimeOfDay(hour: 11, minute: 0),
              ),
            ),
          );
        });
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.byKey(const ValueKey('kandidat-petugas-6')).evaluate().isNotEmpty) {
            break;
          }
        }
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Driver (pilih tepat 1)'), findsOneWidget);
        expect(
          find.textContaining('Petugas Angkut (pilih minimal 1)'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Peran Belum Diatur'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('atur-peran-6')), findsOneWidget);

        // 2. Beralih ke HP 360px untuk alur penuh
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;

        bool? hasilSimpan;
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () async {
                        hasilSimpan = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => JadwalAdmin(
                              akun: admin,
                              idLaporan: lapUi.idLaporan!,
                              kodeLaporan: lapUi.kodeLaporan!,
                              versiLaporan: 2,
                              tanggalAwal: tanggalTargetWib,
                              // Awal 09.00-10.00 WIB -> Driver A & Angkut B/G Tersedia
                              mulaiAwal: const TimeOfDay(hour: 9, minute: 0),
                              selesaiAwal: const TimeOfDay(hour: 10, minute: 0),
                            ),
                          ),
                        );
                      },
                      child: const Text('Buka Form Jadwal'),
                    ),
                  ),
                ),
              ),
            ),
          );
        });
        await tester.pump();
        await tester.tap(find.text('Buka Form Jadwal'));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.byKey(const ValueKey('kandidat-petugas-1')).evaluate().isNotEmpty) {
            break;
          }
        }
        expect(tester.takeException(), isNull);

        Future<void> tampilkan(Finder target, {double delta = 220}) async {
          final gulir = find.descendant(
            of: find.byType(KontenWarga),
            matching: find.byType(Scrollable),
          );
          await tester.scrollUntilVisible(
            target,
            delta,
            scrollable: gulir.first,
            maxScrolls: 25,
          );
          await tester.ensureVisible(target);
          await tester.pump();
        }

        // a) Atur peran Petugas F (6) dari Belum diatur -> Petugas Angkut via dialog
        final tombolAturF = find.byKey(const ValueKey('atur-peran-6'));
        await tampilkan(tombolAturF);
        await tester.tap(tombolAturF);
        final dropdownF = find.byKey(const ValueKey('peran-petugas-6-null'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (dropdownF.evaluate().isNotEmpty) break;
        }
        expect(find.text('Peran Operasional Petugas'), findsOneWidget);

        await tester.ensureVisible(dropdownF);
        await tester.pump();
        await tester.tap(dropdownF);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Petugas Angkut').last);
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.text('Tersimpan').evaluate().isNotEmpty) break;
        }
        await tester.tap(find.text('Selesai'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.text('Peran Operasional Petugas').evaluate().isEmpty &&
              find.textContaining('Peran Belum Diatur').evaluate().isEmpty) {
            break;
          }
        }
        // Setelah F diatur, tidak ada lagi petugas "Peran Belum Diatur"
        expect(find.textContaining('Peran Belum Diatur'), findsNothing);

        // b) Pilih Driver A (1) saja tanpa Petugas Angkut -> simpan ditolak!
        final kartuA = find.byKey(const ValueKey('kandidat-petugas-1'));
        await tampilkan(kartuA, delta: -220);
        await tester.tap(kartuA);
        await tester.pump();

        final tombolSimpan = find.byKey(const ValueKey('simpan-jadwal-admin'));
        await tampilkan(tombolSimpan);
        await tester.tap(tombolSimpan);
        await tester.pump();
        expect(
          find.textContaining('wajib memiliki minimal 1 Petugas Angkut'),
          findsOneWidget,
        );

        // c) Tambahkan Petugas Angkut B (2) pada 09.00-10.00, lalu ubah jam ke
        //    09.00-11.00 -> Petugas B ditandai Pilihan tidak valid!
        final kartuB = find.byKey(const ValueKey('kandidat-petugas-2'));
        await tampilkan(kartuB, delta: -220);
        await tester.tap(kartuB);
        await tester.pump();

        final dropdownSelesai = find.byKey(
          const ValueKey('pilih-jam-selesai-10-0'),
        );
        await tampilkan(dropdownSelesai, delta: -220);
        await tester.tap(dropdownSelesai);
        await tester.pumpAndSettle();
        await tester.tap(find.text('11.00 WIB').last);
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.text('Pilihan tidak valid').evaluate().isNotEmpty) break;
        }
        expect(find.text('Pilihan tidak valid'), findsOneWidget);

        // Hapus pilihan tidak valid (B), lalu pilih Petugas Angkut F (6) yang
        // baru saja diatur perannya dan tersedia penuh 09.00-11.00!
        final tombolHapus = find.text('Hapus pilihan tidak valid');
        await tampilkan(tombolHapus);
        await tester.tap(tombolHapus);
        await tester.pump();
        expect(find.text('Pilihan tidak valid'), findsNothing);

        final kartuF = find.byKey(const ValueKey('kandidat-petugas-6'));
        await tampilkan(kartuF);
        await tester.tap(kartuF);
        await tester.pump();

        // d) Pilih Driver A (PTG-001 · Driver) sebagai Koordinator penyelesaian
        final dropdownKoord = find.byType(DropdownButtonFormField<int>);
        await tampilkan(dropdownKoord);
        await tester.tap(dropdownKoord);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Petugas A (PTG-001 · Driver)').last);
        await tester.pumpAndSettle();

        await tampilkan(tombolSimpan);
        await tester.tap(tombolSimpan);
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (hasilSimpan == true) break;
        }
        expect(hasilSimpan, isTrue);

        // 3. Verifikasi penugasan muncul di akun Petugas A (Driver & Koordinator)
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        SesiAkun.aktifkan(petugasA);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DashboardPetugas(akun: petugasA, rute: '/petugas/jadwal'),
            ),
          );
        });
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.textContaining(lapUi.kodeLaporan!).evaluate().isNotEmpty) {
            break;
          }
        }
        expect(tester.takeException(), isNull);
        expect(find.textContaining(lapUi.kodeLaporan!), findsOneWidget);

        // 4. Uji Jadwalkan ulang ketika peran salah satu anggota jadwal lama
        //    diubah kembali ke Belum diatur -> jadwal tetap bisa dibuka & tampil
        //    penjelasan bahwa komposisi/peran perlu dilengkapi sebelum disimpan!
        await tester.runAsync(() async {
          await database.perbaruiPeranOperasionalPetugas(
            idAdmin: admin.id,
            idPetugas: 6,
            peranOperasional: null,
          );
        });
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        SesiAkun.aktifkan(admin);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: JadwalAdmin(
                akun: admin,
                idLaporan: lapUi.idLaporan!,
                kodeLaporan: lapUi.kodeLaporan!,
                versiLaporan: 3,
              ),
            ),
          );
        });
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.text('Jadwalkan ulang').evaluate().isNotEmpty) break;
        }
        expect(find.textContaining('Belum diatur'), findsWidgets);
        await tester.tap(find.text('Jadwalkan ulang'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (find.textContaining('Membutuhkan 2 slot').evaluate().isNotEmpty) {
            break;
          }
        }
        await tampilkan(
          find.textContaining('Komposisi jadwal lama perlu dilengkapi'),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.textContaining('Komposisi jadwal lama perlu dilengkapi'),
          findsOneWidget,
        );
        // Driver A tidak bentrok dengan jadwalnya sendiri
        await tampilkan(find.byKey(const ValueKey('kandidat-petugas-1')));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('kandidat-petugas-1')),
            matching: find.text('Tersedia'),
          ),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
