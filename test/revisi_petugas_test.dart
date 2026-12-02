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
import 'package:tubes_glowupbandung_707012400107/models/penanganan_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/verifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/jadwal_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/pages/ketersediaan_petugas.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/selesai_pengangkutan.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/kerangka_warga.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/stempel_foto.dart';

Uint8List _buatJpg(double sudut, double zoom, {int geserX = 0}) {
  const lebar = 320;
  const tinggi = 240;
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
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 88));
}

class _PosisiPalsu implements LayananPosisiPengambilan {
  _PosisiPalsu(this.pembuat);
  Future<LokasiPengambilan> Function() pembuat;

  @override
  Future<LokasiPengambilan> cari() => pembuat();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final database = DatabaseHelper.instance;
  late Directory direktoriUji;
  late AkunAktif petugasA;
  late AkunAktif petugasB;
  var jamMulaiJadwalWib = 8;

  Future<({LaporanSampah laporan, int idJadwal})> buatTugasAktif(
    String kunci, {
    required Set<int> idTim,
    required int idKoordinator,
  }) async {
    final idKategori = (await database.ambilKategoriAktif()).first.idKategori;
    final idJenis = (await database.ambilJenisSampahAktif()).first.idJenis;
    final waktu = DateTime.utc(2026, 12, 1, 5, 0);

    final laporan = await database.tambahLaporan(
      LaporanSampah(
        idWarga: 1,
        idKategori: idKategori,
        deskripsiLaporan: 'Tumpukan sampah plastik di tepi jalan Braga.',
        deskripsiLokasi: 'Dekat pos keamanan Braga',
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
        FotoLaporan.baru(namaBerkas: 'w1.jpg', bytes: _buatJpg(0.0, 1.0)),
        FotoLaporan.baru(
          namaBerkas: 'w2.jpg',
          bytes: _buatJpg(0.9, 1.3, geserX: 40),
        ),
        FotoLaporan.baru(
          namaBerkas: 'w3.jpg',
          bytes: _buatJpg(-0.8, 2.1, geserX: -30),
        ),
      ],
    );

    await database.simpanVerifikasi(
      idAdmin: 1,
      idLaporan: laporan.idLaporan!,
      versi: 1,
      hasil: HasilVerifikasi.sesuai,
      kesimpulan: 'Laporan sesuai dan siap diangkut.',
    );

    final besokWib = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 7))
        .add(const Duration(days: 1));
    final hariBesok = HariKetersediaan.dariTanggalWib(besokWib);
    final jamAwal = jamMulaiJadwalWib;
    jamMulaiJadwalWib += 3;
    final mulai = DateTime.utc(
      besokWib.year,
      besokWib.month,
      besokWib.day,
      jamAwal,
    ).subtract(const Duration(hours: 7));

    for (final idAnggota in idTim) {
      final lama = await database.ambilKetersediaanPetugas(idAnggota);
      final jamHari = {
        for (final s in lama.slot)
          if (s.hari == hariBesok) s.jamMulaiAngka,
        jamAwal,
        jamAwal + 1,
      }.toList()..sort();
      await database.simpanKetersediaanHari(
        idPetugas: idAnggota,
        hari: hariBesok,
        jamMulaiDaftar: jamHari,
      );
    }

    await database.simpanJadwalPengangkutan(
      idAdmin: 1,
      idLaporan: laporan.idLaporan!,
      versiLaporan: 2,
      mulai: mulai,
      selesai: mulai.add(const Duration(hours: 2)),
      idTim: idTim,
      idKoordinator: idKoordinator,
      catatan: 'Angkut hingga bersih.',
    );

    final jadwal = (await database.ambilJadwalAktifAdmin(
      idAdmin: 1,
      idLaporan: laporan.idLaporan!,
    ))!;
    return (laporan: laporan, idJadwal: jadwal.id);
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    direktoriUji = await Directory.systemTemp.createTemp('gub-petugas-test-');
    await databaseFactory.setDatabasesPath(direktoriUji.path);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => direktoriUji.path,
        );

    petugasA = (await SesiAkun.periksaKredensial(
      email: 'petugas@glowup.test',
      kataSandi: SesiAkun.kataSandiDemo,
    ))!;
    petugasB = (await SesiAkun.periksaKredensial(
      email: 'petugas2@glowup.test',
      kataSandi: SesiAkun.kataSandiDemo,
    ))!;

    final db = await database.database;
    await db.insert('petugas', {
      'id_petugas': 3,
      'nama': 'Petugas C',
      'aktif': 1,
      'kode_pegawai': 'PTG-003',
      'peran_operasional': PeranOperasionalPetugas.petugasAngkut.label,
    });
    await database.perbaruiPeranOperasionalPetugas(
      idAdmin: 1,
      idPetugas: petugasA.id,
      peranOperasional: PeranOperasionalPetugas.driver,
    );
    await database.perbaruiPeranOperasionalPetugas(
      idAdmin: 1,
      idPetugas: petugasB.id,
      peranOperasional: PeranOperasionalPetugas.petugasAngkut,
    );
  });

  group('Ketersediaan Saya Petugas', () {
    test(
      'slot tersimpan, slot ganda ditolak, isolasi antar akun, dan penugasan tidak batal',
      () async {
        // Buat penugasan aktif lebih dahulu untuk memastikan perubahan slot tidak membatalkannya
        final tugas = await buatTugasAktif(
          'petugas-ketersediaan-1',
          idTim: {petugasA.id, 3},
          idKoordinator: petugasA.id,
        );

        final awalA = await database.ambilKetersediaanPetugas(petugasA.id);
        final awalB = await database.ambilKetersediaanPetugas(petugasB.id);
        expect(awalA.kodePegawai, 'PTG-001');
        expect(awalB.kodePegawai, 'PTG-002');

        // Simpan slot 08.00-09.00 dan 09.00-10.00 hari Senin untuk Petugas A
        await database.simpanKetersediaanHari(
          idPetugas: petugasA.id,
          hari: HariKetersediaan.senin,
          jamMulaiDaftar: const [],
        );
        final s1 = await database.tambahSlotKetersediaan(
          idPetugas: petugasA.id,
          hari: HariKetersediaan.senin,
          jamMulai: 8,
        );
        final s2 = await database.tambahSlotKetersediaan(
          idPetugas: petugasA.id,
          hari: HariKetersediaan.senin,
          jamMulai: 9,
        );
        expect(s1.label, '08.00–09.00');
        expect(s2.label, '09.00–10.00');
        expect(s1.kodePegawai, 'PTG-001');

        // Slot ganda ditolak (baik tambahSlotKetersediaan maupun simpanKetersediaanHari)
        await expectLater(
          database.tambahSlotKetersediaan(
            idPetugas: petugasA.id,
            hari: HariKetersediaan.senin,
            jamMulai: 8,
          ),
          throwsA(isA<GalatJadwal>()),
        );
        await expectLater(
          database.simpanKetersediaanHari(
            idPetugas: petugasA.id,
            hari: HariKetersediaan.senin,
            jamMulaiDaftar: [8, 8],
          ),
          throwsA(isA<GalatJadwal>()),
        );

        // Petugas B tidak melihat slot milik Petugas A dan tidak bisa mengubah/menghapusnya
        final bacaB = await database.ambilKetersediaanPetugas(petugasB.id);
        expect(bacaB.slot, isEmpty);

        await expectLater(
          database.hapusSlotKetersediaan(
            idPetugas: petugasB.id,
            idKetersediaan: s1.idKetersediaan,
          ),
          throwsA(isA<GalatJadwal>()),
        );
        await expectLater(
          database.simpanKetersediaanHari(
            idPetugas: petugasB.id,
            hari: HariKetersediaan.senin,
            jamMulaiDaftar: [10],
            kodePegawaiTarget: awalA.kodePegawai,
          ),
          throwsA(isA<GalatJadwal>()),
        );

        // Petugas A mengubah/mengosongkan slotnya -> penugasan yang sudah tersimpan tetap aktif
        await database.simpanKetersediaanHari(
          idPetugas: petugasA.id,
          hari: HariKetersediaan.senin,
          jamMulaiDaftar: const [],
        );
        final penugasanMasihAda = await database.bukaPenugasanPetugas(
          idPetugas: petugasA.id,
          idJadwal: tugas.idJadwal,
        );
        expect(penugasanMasihAda, isNotNull);
        expect(penugasanMasihAda!.tugas.jadwal.status, 'Terjadwal');
      },
    );

    test(
      'migrasi SQLite v11 ke v12 menambahkan kode_pegawai dan tabel ketersediaan tanpa hapus data',
      () async {
        final pathLama = p.join(direktoriUji.path, 'uji_migrasi_v11.db');
        final dbV11 = await databaseFactory.openDatabase(
          pathLama,
          options: OpenDatabaseOptions(
            version: 11,
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE petugas (
                  id_petugas INTEGER PRIMARY KEY,
                  nama TEXT NOT NULL,
                  aktif INTEGER NOT NULL DEFAULT 1
                )
              ''');
              await db.insert('petugas', {'id_petugas': 1, 'nama': 'Petugas A'});
              await db.insert('petugas', {'id_petugas': 2, 'nama': 'Petugas B'});
            },
          ),
        );
        await dbV11.close();

        final dbV12 = await databaseFactory.openDatabase(
          pathLama,
          options: OpenDatabaseOptions(
            version: 12,
            onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            onUpgrade: (db, lama, baru) async {
              expect(lama, 11);
              expect(baru, 12);
              await db.execute('ALTER TABLE petugas ADD COLUMN kode_pegawai TEXT');
              await db.execute("""
                UPDATE petugas
                SET kode_pegawai = 'PTG-' || printf('%03d', id_petugas)
                WHERE kode_pegawai IS NULL
              """);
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
                  diperbarui_at_utc TEXT NOT NULL,
                  UNIQUE (kode_pegawai, hari, jam_mulai, jam_selesai)
                )
              ''');
            },
          ),
        );

        final petugasRows = await dbV12.query('petugas', orderBy: 'id_petugas');
        expect(petugasRows.length, 2);
        expect(petugasRows[0]['kode_pegawai'], 'PTG-001');
        expect(petugasRows[1]['kode_pegawai'], 'PTG-002');

        await dbV12.insert('ketersediaan_petugas', {
          'kode_pegawai': 'PTG-001',
          'hari': 'Selasa',
          'jam_mulai': '08:00',
          'jam_selesai': '09:00',
          'diperbarui_at_utc': '2026-12-01T00:00:00Z',
        });
        expect((await dbV12.query('ketersediaan_petugas')).length, 1);
        await dbV12.close();
      },
    );
  });

  group('Bukti Foto Selesai, Check-in, Foto Progres, & Aturan Koordinator', () {
    test(
      'check-in dan foto progres berjalan; non-Koordinator & gagal foto tidak mengubah status; Koordinator menyimpan bukti kamera',
      () async {
        final tugas = await buatTugasAktif(
          'petugas-selesai-1',
          idTim: {petugasA.id, petugasB.id},
          idKoordinator: petugasA.id,
        );

        // 1. Check-in (mulai) oleh anggota / koordinator
        await database.simpanAktivitasPengangkutan(
          idJadwal: tugas.idJadwal,
          idPetugas: petugasB.id,
          tahap: TahapPengangkutan.mulai,
          kunciKirim: 'checkin-1',
        );
        var detail = await database.bukaPenugasanPetugas(
          idPetugas: petugasA.id,
          idJadwal: tugas.idJadwal,
        );
        expect(detail!.tugas.jadwal.status, 'Dikerjakan');

        // 2. Foto progres (tanggapan) tetap berjalan normal
        await database.simpanAktivitasPengangkutan(
          idJadwal: tugas.idJadwal,
          idPetugas: petugasB.id,
          tahap: TahapPengangkutan.tanggapan,
          catatan: 'Sedang memuat sampah ke gerobak.',
          kunciKirim: 'progres-1',
          foto: [
            FotoLaporan.baru(
              namaBerkas: 'progres.jpg',
              bytes: _buatJpg(0.4, 1.1),
            ),
          ],
        );

        final waktuFoto = DateTime.utc(2026, 12, 1, 6, 30);
        final fotoKamera = FotoLaporan.baru(
          namaBerkas: 'selesai_kamera.jpg',
          bytes: _buatJpg(-0.3, 1.5, geserX: 25),
          metadata: MetadataPengambilan.kamera(
            slot: 1,
            diambilAtUtc: waktuFoto,
            latitude: -6.915500,
            longitude: 107.611900,
            akurasiMeter: 7,
            keteranganLokasi: 'Jl. Asia Afrika, Sumur Bandung',
          ),
        );

        // 3. Anggota non-Koordinator (Petugas B) ditolak saat mencoba menyelesaikan tugas
        await expectLater(
          database.simpanAktivitasPengangkutan(
            idJadwal: tugas.idJadwal,
            idPetugas: petugasB.id,
            tahap: TahapPengangkutan.selesai,
            kunciKirim: 'selesai-anggota',
            foto: [fotoKamera],
          ),
          throwsA(
            isA<GalatJadwal>().having(
              (e) => e.pesan,
              'pesan',
              contains('Hanya koordinator'),
            ),
          ),
        );

        // 4. Foto galeri ditolak untuk penyelesaian, status tetap Dikerjakan
        final fotoGaleri = FotoLaporan.baru(
          namaBerkas: 'galeri.jpg',
          bytes: _buatJpg(0.5, 1.2),
          metadata: MetadataPengambilan.galeri(slot: 1),
        );
        await expectLater(
          database.simpanAktivitasPengangkutan(
            idJadwal: tugas.idJadwal,
            idPetugas: petugasA.id,
            tahap: TahapPengangkutan.selesai,
            kunciKirim: 'selesai-galeri',
            foto: [fotoGaleri],
          ),
          throwsA(isA<GalatJadwal>()),
        );

        // 5. Kegagalan simpan (tanpa foto) tidak mengubah status tugas / laporan
        await expectLater(
          database.simpanAktivitasPengangkutan(
            idJadwal: tugas.idJadwal,
            idPetugas: petugasA.id,
            tahap: TahapPengangkutan.selesai,
            kunciKirim: 'selesai-kosong',
            foto: const [],
          ),
          throwsA(isA<GalatJadwal>()),
        );
        detail = await database.bukaPenugasanPetugas(
          idPetugas: petugasA.id,
          idJadwal: tugas.idJadwal,
        );
        expect(detail!.tugas.jadwal.status, 'Dikerjakan');
        final lapSebelum = await database.ambilDetailLaporan(
          idLaporan: tugas.laporan.idLaporan!,
          idWarga: 1,
        );
        expect(lapSebelum!.statusPenanganan, StatusPenanganan.diproses);

        // 6. Koordinator (Petugas A) menyelesaikan dengan 1 foto kamera -> sukses atomik
        await database.simpanAktivitasPengangkutan(
          idJadwal: tugas.idJadwal,
          idPetugas: petugasA.id,
          tahap: TahapPengangkutan.selesai,
          catatan: 'Lokasi bersih setelah pengangkutan.',
          kunciKirim: 'selesai-koordinator',
          foto: [fotoKamera],
        );

        detail = await database.bukaPenugasanPetugas(
          idPetugas: petugasA.id,
          idJadwal: tugas.idJadwal,
        );
        expect(detail!.tugas.jadwal.status, 'Selesai');

        final lapSesudah = await database.ambilDetailLaporan(
          idLaporan: tugas.laporan.idLaporan!,
          idWarga: 1,
        );
        expect(lapSesudah!.statusPenanganan, StatusPenanganan.selesai);

        // Bukti selesai terbaca di riwayat aktivitas Warga & membawa metadata terpisah dari pin
        final aktivitasWarga = await database.ambilAktivitasWarga(
          idLaporan: tugas.laporan.idLaporan!,
          idWarga: 1,
        );
        final selesaiAktivitas = aktivitasWarga.firstWhere(
          (a) => a.buktiSelesai,
        );
        expect(selesaiAktivitas.kodeLaporan, tugas.laporan.kodeLaporan);
        final bukti = selesaiAktivitas.foto.single.detail!;
        // Citra tersimpan tetap tanpa stempel (hash identik)
        expect(bukti.hash, fotoKamera.hash);
        // Koordinat pengambilan terpisah dari pin laporan
        expect(bukti.metadata!.latitude, closeTo(-6.915500, 1e-6));
        expect(bukti.metadata!.latitude, isNot(tugas.laporan.latitude));
        expect(
          bukti.metadata!.keteranganLokasi,
          'Jl. Asia Afrika, Sumur Bandung',
        );
      },
    );
  });

  group('UI Petugas & Riwayat Penanganan (360px & 1366px)', () {
    testWidgets(
      'HalamanKetersediaanPetugas nyaman di HP 360px dan desktop 1366px, menyimpan slot',
      (tester) async {
        SesiAkun.aktifkan(petugasA);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final ukuran in const [Size(360, 800), Size(1366, 768)]) {
          tester.view.physicalSize = ukuran;
          tester.view.devicePixelRatio = 1.0;

          await tester.runAsync(() async {
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                home: HalamanKetersediaanPetugas(
                  key: ValueKey('ketersediaan-$ukuran'),
                  akun: petugasA,
                  databaseHelper: database,
                ),
              ),
            );
          });
          for (var i = 0; i < 30; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump(const Duration(milliseconds: 50));
            if (find.textContaining('PTG-001').evaluate().isNotEmpty) break;
          }

          expect(tester.takeException(), isNull);
          expect(find.text('Ketersediaan Saya'), findsWidgets);
          expect(find.textContaining('PTG-001'), findsOneWidget);

          if (ukuran.width == 360) {
            final gulir = find.descendant(
              of: find.byType(KontenWarga),
              matching: find.byType(Scrollable),
            );
            await tester.scrollUntilVisible(
              find.text('08.00–09.00'),
              220,
              scrollable: gulir.first,
            );
            await tester.ensureVisible(find.text('08.00–09.00'));
            await tester.pump();
            await tester.tap(find.text('08.00–09.00'));
            await tester.pump(const Duration(milliseconds: 100));
            await tester.ensureVisible(find.text('09.00–10.00'));
            await tester.pump();
            await tester.tap(find.text('09.00–10.00'));
            await tester.pump(const Duration(milliseconds: 100));
            expect(
              find.text('Ada perubahan ketersediaan yang belum disimpan.'),
              findsOneWidget,
            );

            await tester.tap(find.text('Simpan Ketersediaan'));
            for (var i = 0; i < 30; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 50)),
              );
              await tester.pump(const Duration(milliseconds: 50));
              if (find
                  .textContaining('berhasil disimpan')
                  .evaluate()
                  .isNotEmpty) {
                break;
              }
            }
            expect(find.textContaining('berhasil disimpan'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'Alur Selesaikan Pengangkutan: Ambil Foto -> Pratinjau Stempel -> Coba Lagi GPS -> Gagal Simpan -> Kirim -> Tampil di Riwayat',
      (tester) async {
        SesiAkun.aktifkan(petugasA);
        late final LaporanSampah laporan;
        late final int idJadwal;
        await tester.runAsync(() async {
          final dibuat = await buatTugasAktif(
            'petugas-ui-selesai-1',
            idTim: {petugasA.id, 3},
            idKoordinator: petugasA.id,
          );
          laporan = dibuat.laporan;
          idJadwal = dibuat.idJadwal;
          await database.simpanAktivitasPengangkutan(
            idJadwal: idJadwal,
            idPetugas: petugasA.id,
            tahap: TahapPengangkutan.mulai,
            kunciKirim: 'ui-checkin-1',
          );
        });

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final waktuAmbil = DateTime.utc(2026, 12, 1, 7, 15);
        var gagalPertama = true;
        final posisiPalsu = _PosisiPalsu(
          () async => (
            posisi: PosisiPengambilan(
              latitude: -6.914200,
              longitude: 107.613400,
              akurasiMeter: 9,
              waktuUtc: waktuAmbil,
            ),
            alasan: null,
          ),
        );

        bool? hasilSelesai;
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () async {
                        hasilSelesai = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HalamanSelesaiPengangkutan(
                              akun: petugasA,
                              idJadwal: idJadwal,
                              kodeLaporan: laporan.kodeLaporan!,
                              lokasiTugas: 'Sumur Bandung · Braga',
                              layananPosisi: posisiPalsu,
                              cariKeterangan: (_, _) async =>
                                  'Jl. Naripan, Sumur Bandung',
                              sekarang: () => waktuAmbil.add(
                                const Duration(minutes: 1),
                              ),
                              pembukaKamera: (_) async => HasilKamera(
                                bytes: _buatJpg(0.6, 1.4),
                                namaBerkas: 'gub_selesai_uji.jpg',
                                diambilAtUtc: waktuAmbil,
                                lokasi: Future.value((
                                  posisi: null,
                                  alasan: AlasanPosisiGagal.izinDitolak,
                                )),
                              ),
                              penyimpan:
                                  ({
                                    required int idJadwal,
                                    required int idPetugas,
                                    required String catatan,
                                    required String kunciKirim,
                                    required FotoLaporan foto,
                                  }) async {
                                    if (gagalPertama) {
                                      gagalPertama = false;
                                      throw const GalatJadwal(
                                        'Simulasi gagal simpan.',
                                      );
                                    }
                                    await database.simpanAktivitasPengangkutan(
                                      idJadwal: idJadwal,
                                      idPetugas: idPetugas,
                                      tahap: TahapPengangkutan.selesai,
                                      catatan: catatan,
                                      kunciKirim: kunciKirim,
                                      foto: [foto],
                                    );
                                  },
                            ),
                          ),
                        );
                      },
                      child: const Text('Buka Selesai'),
                    ),
                  ),
                ),
              ),
            ),
          );
        });
        await tester.pump();
        await tester.tap(find.text('Buka Selesai'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Selesaikan Pengangkutan'), findsOneWidget);
        expect(find.text('Ambil Foto Bukti'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 1. Ambil Foto Bukti (GPS awal ditolak -> tampil Lokasi pengambilan belum tersedia)
        await tester.ensureVisible(find.text('Ambil Foto Bukti'));
        await tester.pump();
        await tester.tap(find.text('Ambil Foto Bukti'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (find.byType(FotoBuktiBerstempel).evaluate().isNotEmpty) break;
        }

        expect(tester.takeException(), isNull);
        expect(find.byType(FotoBuktiBerstempel), findsOneWidget);
        expect(find.text('Lokasi pengambilan belum tersedia'), findsWidgets);
        expect(find.text('Ambil Ulang'), findsOneWidget);

        // 2. Coba lagi GPS -> koordinat & keterangan lokasi terisi pada stempel
        final daftarGulir = find.descendant(
          of: find.byType(KontenWarga),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('Coba lagi'),
          200,
          scrollable: daftarGulir.first,
        );
        await tester.ensureVisible(find.text('Coba lagi'));
        await tester.pump();
        await tester.tap(find.text('Coba lagi'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (find.textContaining('-6.914200').evaluate().isNotEmpty) break;
        }
        expect(find.textContaining('-6.914200, 107.613400'), findsWidgets);
        expect(find.textContaining('Jl. Naripan, Sumur Bandung'), findsWidgets);

        // 3. Kirim pertama gagal -> status tetap Dikerjakan, foto tetap ada, tombol jadi Coba Kirim Lagi
        await tester.tap(find.text('Kirim'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Simulasi gagal simpan.'), findsOneWidget);
        expect(find.text('Coba Kirim Lagi'), findsOneWidget);
        expect(find.byType(FotoBuktiBerstempel), findsOneWidget);

        late final String statusSetelahGagal;
        await tester.runAsync(() async {
          final d = await database.bukaPenugasanPetugas(
            idPetugas: petugasA.id,
            idJadwal: idJadwal,
          );
          statusSetelahGagal = d!.tugas.jadwal.status;
        });
        expect(statusSetelahGagal, 'Dikerjakan');

        // 4. Coba Kirim Lagi -> berhasil & status berubah ke Selesai
        await tester.tap(find.text('Coba Kirim Lagi'));
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (hasilSelesai == true) break;
        }
        expect(hasilSelesai, isTrue);

        // 5. Cek bukti selesai berstempel tampil di Riwayat Penanganan laporan (DetailLaporanTersimpan)
        final warga = (await tester.runAsync(
          () => SesiAkun.periksaKredensial(
            email: 'warga@glowup.test',
            kataSandi: SesiAkun.kataSandiDemo,
          ),
        ))!;
        SesiAkun.aktifkan(warga);

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DetailLaporanTersimpan(
                idLaporan: laporan.idLaporan!,
                idWarga: 1,
                bukaAktivitas: true,
              ),
            ),
          );
        });
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (find.byType(KartuAktivitasPengangkutan).evaluate().isNotEmpty) {
            break;
          }
        }
        final gulirPenanganan = find.descendant(
          of: find.byType(KontenWarga),
          matching: find.byType(Scrollable),
        );
        for (var i = 0; i < 15; i++) {
          if (find.byType(FotoBuktiBerstempel).evaluate().isNotEmpty) break;
          final pos = tester.state<ScrollableState>(gulirPenanganan.first).position;
          pos.jumpTo((pos.pixels + 320).clamp(pos.minScrollExtent, pos.maxScrollExtent));
          await tester.pump(const Duration(milliseconds: 80));
        }

        expect(tester.takeException(), isNull);
        expect(find.byType(FotoBuktiBerstempel), findsWidgets);
        expect(find.textContaining(laporan.kodeLaporan!), findsWidgets);
        expect(find.textContaining('-6.914200, 107.613400'), findsWidgets);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
