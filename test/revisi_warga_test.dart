import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/buat_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/db/database_helper.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/models/titik_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/verifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/buat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/kerangka_warga.dart';
import 'package:tubes_glowupbandung_707012400107/widgets/stempel_foto.dart';

Uint8List _buatJpgBerpola({
  required double sudut,
  required double zoom,
  int geserX = 0,
  int kualitas = 88,
  int lebar = 320,
  int tinggi = 240,
}) {
  final gambar = img.Image(width: lebar, height: tinggi);
  for (var y = 0; y < tinggi; y++) {
    final ny = y / tinggi;
    for (var x = 0; x < lebar; x++) {
      final nx = ((x + geserX) / lebar - 0.5) / zoom + 0.5;
      final r = (80 + 90 * math.sin((nx * 4 + sudut) * math.pi)).round();
      final g = (95 + 80 * math.cos((ny * 5 - sudut) * math.pi)).round();
      final b = (110 + 70 * math.sin((nx * 3 + ny * 3 + zoom) * math.pi))
          .round();
      gambar.setPixelRgb(x, y, r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: kualitas));
}

class _PosisiUji implements LayananPosisiPengambilan {
  _PosisiUji(this.pembuat);
  Future<LokasiPengambilan> Function() pembuat;

  @override
  Future<LokasiPengambilan> cari() => pembuat();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final database = DatabaseHelper.instance;
  late Directory direktoriUji;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    direktoriUji = await Directory.systemTemp.createTemp('gub-warga-test-');
    await databaseFactory.setDatabasesPath(direktoriUji.path);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => direktoriUji.path,
        );

    final warga = (await SesiAkun.periksaKredensial(
      email: 'warga@glowup.test',
      kataSandi: SesiAkun.kataSandiDemo,
    ))!;
    SesiAkun.aktifkan(warga);
  });

  group('Cubit BuatLaporan: slot kamera, galeri, kemiripan, dan metadata', () {
    test(
      'ambil 3 slot, ambil ulang hanya mengganti 1 slot, form tetap aktif saat proses',
      () async {
        final waktu1 = DateTime.utc(2026, 12, 1, 2, 0);
        final waktu2 = DateTime.utc(2026, 12, 1, 2, 1);
        final waktu3 = DateTime.utc(2026, 12, 1, 2, 2);

        final cubit = BuatLaporanCubit(
          idWarga: 1,
          databaseHelper: database,
          cariKeterangan: (lat, lon) async =>
              'Jl. Braga, Sumur Bandung (${lat.toStringAsFixed(3)})',
          sekarang: () => waktu3,
        );
        await cubit.muatReferensi();

        // Slot 1 sedang menunggu lokasi (simulasi pemrosesan di background)
        final tungguLokasi = Completer<LokasiPengambilan>();
        final prosesSlot1 = cubit.terimaFotoKamera(
          1,
          HasilKamera(
            bytes: _buatJpgBerpola(sudut: 0.0, zoom: 1.0),
            namaBerkas: 'slot1.jpg',
            diambilAtUtc: waktu1,
            lokasi: tungguLokasi.future,
          ),
        );

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(cubit.state.slotFoto[0].memproses, isTrue);

        // Form tetap bisa diubah saat foto sedang diproses!
        cubit.ubahDeskripsi('Tumpukan sampah plastik di dekat saluran air.');
        expect(
          cubit.state.deskripsiLaporan,
          'Tumpukan sampah plastik di dekat saluran air.',
        );

        tungguLokasi.complete((
          posisi: PosisiPengambilan(
            latitude: -6.917500,
            longitude: 107.609800,
            akurasiMeter: 8,
            waktuUtc: waktu1,
          ),
          alasan: null,
        ));
        await prosesSlot1;

        await cubit.terimaFotoKamera(
          2,
          HasilKamera(
            bytes: _buatJpgBerpola(sudut: 0.9, zoom: 1.2, geserX: 60),
            namaBerkas: 'slot2_awal.jpg',
            diambilAtUtc: waktu2,
            lokasi: Future.value((
              posisi: PosisiPengambilan(
                latitude: -6.917600,
                longitude: 107.609900,
                akurasiMeter: 12,
                waktuUtc: waktu2,
              ),
              alasan: null,
            )),
          ),
        );

        await cubit.terimaFotoKamera(
          3,
          HasilKamera(
            bytes: _buatJpgBerpola(sudut: -0.8, zoom: 2.1, geserX: -35),
            namaBerkas: 'slot3.jpg',
            diambilAtUtc: waktu3,
            lokasi: Future.value((
              posisi: PosisiPengambilan(
                latitude: -6.917700,
                longitude: 107.610000,
                akurasiMeter: 9,
                waktuUtc: waktu3,
              ),
              alasan: null,
            )),
          ),
        );

        expect(cubit.state.jumlahFotoSiap, 3);
        final hash1 = cubit.state.slotFoto[0].foto!.hash;
        final hash3 = cubit.state.slotFoto[2].foto!.hash;

        // Ambil ulang slot 2: hanya slot 2 dan metadatanya yang berubah.
        final waktu2Baru = DateTime.utc(2026, 12, 1, 2, 4);
        await cubit.terimaFotoKamera(
          2,
          HasilKamera(
            bytes: _buatJpgBerpola(sudut: 1.4, zoom: 1.4, geserX: 30),
            namaBerkas: 'slot2_ulang.jpg',
            diambilAtUtc: waktu2Baru,
            lokasi: Future.value((
              posisi: PosisiPengambilan(
                latitude: -6.918100,
                longitude: 107.610500,
                akurasiMeter: 6,
                waktuUtc: waktu2Baru,
              ),
              alasan: null,
            )),
          ),
        );

        expect(cubit.state.slotFoto[0].foto!.hash, hash1);
        expect(cubit.state.slotFoto[2].foto!.hash, hash3);
        expect(cubit.state.slotFoto[1].foto!.namaBerkas, 'slot2_ulang.jpg');
        expect(
          cubit.state.slotFoto[1].foto!.metadata!.diambilAtUtc,
          waktu2Baru,
        );
        expect(
          cubit.state.slotFoto[1].foto!.metadata!.latitude,
          closeTo(-6.918100, 1e-6),
        );

        await cubit.close();
      },
    );

    test(
      'kemiripan terdeteksi pada salinan terkompresi, ganti 1 foto langsung valid & tersimpan',
      () async {
        final waktu = DateTime.utc(2026, 12, 1, 3, 0);
        final posisiUji = _PosisiUji(
          () async => (
            posisi: PosisiPengambilan(
              latitude: -6.915000,
              longitude: 107.612000,
              akurasiMeter: 11,
              waktuUtc: waktu,
            ),
            alasan: null,
          ),
        );
        final cubit = BuatLaporanCubit(
          idWarga: 1,
          databaseHelper: database,
          layananPosisi: posisiUji,
          cariKeterangan: (_, _) async => 'Dekat Jl. Naripan, Sumur Bandung',
          sekarang: () => waktu.add(const Duration(minutes: 1)),
        );
        await cubit.muatReferensi();

        // Pin laporan berbeda dari koordinat pengambilan foto
        cubit.tetapkanLokasi(
          TitikLaporan.konfirmasi(
            latitude: -6.917474,
            longitude: 107.609810,
            kecamatan: 'Sumur Bandung',
            alamatPeta: 'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
            metodeLokasi: MetodeLokasi.peta,
          ),
        );
        cubit.pilihKategori(cubit.state.daftarKategori.first.idKategori);
        cubit.ubahJenisSampah(cubit.state.daftarJenisSampah.first.idJenis, true);
        cubit.ubahDeskripsi('Tumpukan sampah menumpuk di pinggir trotoar Braga.');

        final fotoAsli = _buatJpgBerpola(sudut: 0.0, zoom: 1.0, kualitas: 92);
        final salinanKompres = _buatJpgBerpola(
          sudut: 0.0,
          zoom: 1.0,
          kualitas: 35,
          lebar: 240,
          tinggi: 180,
        );

        // Slot 1 kamera dengan izin lokasi ditolak -> harus tersedia coba lagi
        await cubit.terimaFotoKamera(
          1,
          HasilKamera(
            bytes: fotoAsli,
            namaBerkas: 'slot1.jpg',
            diambilAtUtc: waktu,
            lokasi: Future.value((
              posisi: null,
              alasan: AlasanPosisiGagal.izinDitolak,
            )),
          ),
        );
        expect(cubit.state.slotFoto[0].foto!.metadata!.lokasiTersedia, isFalse);
        expect(cubit.state.slotFoto[0].foto!.metadata!.latitude, isNull);

        // Coba lagi lokasi pengambilan -> berhasil mengisi tanpa menyalin pin laporan
        await cubit.cobaLagiLokasi(1);
        expect(cubit.state.slotFoto[0].foto!.metadata!.lokasiTersedia, isTrue);
        expect(
          cubit.state.slotFoto[0].foto!.metadata!.latitude,
          closeTo(-6.915000, 1e-6),
        );
        expect(
          cubit.state.slotFoto[0].foto!.metadata!.latitude,
          isNot(cubit.state.lokasi!.latitude),
        );

        // Slot 2 dari galeri -> tidak punya waktu/lokasi jepretan palsu
        final fotoGaleri = await PemeriksaanFoto.siapkan(
          namaBerkas: 'galeri.jpg',
          bytes: _buatJpgBerpola(sudut: 0.9, zoom: 1.2, geserX: 60),
        );
        await cubit.terimaFotoGaleri(2, fotoGaleri);
        expect(cubit.state.slotFoto[1].foto!.metadata!.asal, AsalFoto.galeri);
        expect(cubit.state.slotFoto[1].foto!.metadata!.diambilAtUtc, isNull);
        expect(cubit.state.slotFoto[1].foto!.metadata!.lokasiTersedia, isFalse);

        // Slot 3 salinan terkompresi dari slot 1 -> kedua slot (1 & 3) ditandai mirip
        await cubit.terimaFotoKamera(
          3,
          HasilKamera(
            bytes: salinanKompres,
            namaBerkas: 'slot3_mirip.jpg',
            diambilAtUtc: waktu,
            lokasi: Future.value((
              posisi: null,
              alasan: AlasanPosisiGagal.tidakTersedia,
            )),
          ),
        );

        expect(
          cubit.state.slotFoto[0].pesanMirip,
          contains('Foto 1 dan Foto 3 terlalu mirip'),
        );
        expect(
          cubit.state.slotFoto[2].pesanMirip,
          contains('Foto 1 dan Foto 3 terlalu mirip'),
        );
        expect(cubit.state.bolehKirim, isFalse);
        expect(await cubit.kirim(), isNull);

        // Ganti hanya Slot 3 dengan sudut detail yang berbeda -> langsung lolos
        await cubit.terimaFotoKamera(
          3,
          HasilKamera(
            bytes: _buatJpgBerpola(sudut: -0.8, zoom: 2.2, geserX: -35),
            namaBerkas: 'slot3_beda.jpg',
            diambilAtUtc: waktu,
            lokasi: Future.value((
              posisi: null,
              alasan: AlasanPosisiGagal.izinDitolak,
            )),
          ),
        );

        expect(cubit.state.slotFoto[0].pesanMirip, isNull);
        expect(cubit.state.slotFoto[2].pesanMirip, isNull);
        expect(cubit.state.bolehKirim, isTrue);

        final tersimpan = await cubit.kirim();
        expect(tersimpan, isNotNull);
        expect(tersimpan!.kodeLaporan, startsWith('GUB-'));
        expect(tersimpan.statusPenanganan, StatusPenanganan.baru);

        // Verifikasi metadata di SQLite sesuai sumber & terpisah dari pin
        final fotoDb = await database.ambilFotoLaporan(
          idLaporan: tersimpan.idLaporan!,
          idWarga: 1,
        );
        expect(fotoDb.length, 3);
        expect(fotoDb[0].metadata?.slot, 1);
        expect(fotoDb[0].metadata?.asal, AsalFoto.kamera);
        expect(fotoDb[0].metadata?.latitude, closeTo(-6.915000, 1e-6));
        expect(fotoDb[0].metadata?.keteranganLokasi, contains('Naripan'));
        // Citra yang disimpan di SQLite tetap tanpa stempel (hash sama)
        expect(fotoDb[0].hash, cubit.state.slotFoto[0].foto!.hash);

        expect(fotoDb[1].metadata?.slot, 2);
        expect(fotoDb[1].metadata?.asal, AsalFoto.galeri);
        expect(fotoDb[1].metadata?.diambilAtUtc, isNull);
        expect(fotoDb[1].metadata?.latitude, isNull);

        expect(fotoDb[2].metadata?.slot, 3);
        expect(fotoDb[2].metadata?.asal, AsalFoto.kamera);
        expect(fotoDb[2].metadata?.lokasiTersedia, isFalse);
        expect(fotoDb[2].metadata?.latitude, isNull);

        await cubit.close();
      },
    );
  });

  group('UI Warga, status Menunggu verifikasi, stempel GUB, dan viewport', () {
    testWidgets(
      'Menunggu verifikasi hanya muncul untuk status Baru; stempel GUB & klarifikasi tampil benar',
      (tester) async {
        final waktu = DateTime.utc(2026, 12, 1, 4, 0);
        late final LaporanSampah laporanBaru;
        late final LaporanSampah laporanLama;
        late final LaporanSampah laporanKlarifikasi;
        late final String statusDbBaru;

        await tester.runAsync(() async {
          final db = await database.database;
          final idKategori =
              (await database.ambilKategoriAktif()).first.idKategori;
          final idJenis = (await database.ambilJenisSampahAktif()).first.idJenis;

          // 1. Buat laporan berstatus Baru dengan foto kamera + galeri + tanpa lokasi
          final fotoBaru = [
            FotoLaporan.baru(
              namaBerkas: 's1.jpg',
              bytes: _buatJpgBerpola(sudut: 0.0, zoom: 1.0),
              metadata: MetadataPengambilan.kamera(
                slot: 1,
                diambilAtUtc: waktu,
                latitude: -6.916111,
                longitude: 107.611222,
                keteranganLokasi: 'Jl. Asia Afrika, Sumur Bandung',
              ),
            ),
            FotoLaporan.baru(
              namaBerkas: 's2.jpg',
              bytes: _buatJpgBerpola(sudut: 0.8, zoom: 1.3, geserX: 40),
              metadata: MetadataPengambilan.galeri(slot: 2),
            ),
            FotoLaporan.baru(
              namaBerkas: 's3.jpg',
              bytes: _buatJpgBerpola(sudut: -0.9, zoom: 2.1, geserX: -30),
              metadata: MetadataPengambilan.kamera(slot: 3, diambilAtUtc: waktu),
            ),
          ];

          laporanBaru = await database.tambahLaporan(
            LaporanSampah(
              idWarga: 2,
              idKategori: idKategori,
              deskripsiLaporan: 'Sampah rumah tangga menumpuk di sudut jalan.',
              deskripsiLokasi: 'Dekat pos ronda Braga',
              alamatPeta:
                  'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
              kecamatan: 'Sumur Bandung',
              latitude: -6.917474,
              longitude: 107.609810,
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktu,
              dibuatAtUtc: waktu,
              kunciKirim: 'uji-warga-baru-1',
            ),
            idJenisSampah: [idJenis],
            foto: fotoBaru,
          );

          // 2. Buat laporan lama (tanpa metadata slot/asal) lalu verifikasi sebagai Diterima
          laporanLama = await database.tambahLaporan(
            LaporanSampah(
              idWarga: 2,
              idKategori: idKategori,
              deskripsiLaporan: 'Laporan lama tanpa metadata foto pengambilan.',
              deskripsiLokasi: 'Dekat halte Braga',
              alamatPeta:
                  'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
              kecamatan: 'Sumur Bandung',
              latitude: -6.917474,
              longitude: 107.609810,
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktu,
              dibuatAtUtc: waktu.subtract(const Duration(days: 1)),
              kunciKirim: 'uji-warga-lama-2',
            ),
            idJenisSampah: [idJenis],
            foto: [
              FotoLaporan.baru(
                namaBerkas: 'lama1.jpg',
                bytes: _buatJpgBerpola(sudut: 0.2, zoom: 1.0),
              ),
              FotoLaporan.baru(
                namaBerkas: 'lama2.jpg',
                bytes: _buatJpgBerpola(sudut: 1.1, zoom: 1.4, geserX: 45),
              ),
              FotoLaporan.baru(
                namaBerkas: 'lama3.jpg',
                bytes: _buatJpgBerpola(sudut: -0.6, zoom: 1.9, geserX: -20),
              ),
            ],
          );

          await database.simpanVerifikasi(
            idAdmin: 1,
            idLaporan: laporanLama.idLaporan!,
            versi: 1,
            hasil: HasilVerifikasi.sesuai,
            kesimpulan: 'Lokasi dan bukti sampah sudah jelas.',
          );

          // 3. Laporan yang diminta klarifikasi oleh Admin
          laporanKlarifikasi = await database.tambahLaporan(
            LaporanSampah(
              idWarga: 2,
              idKategori: idKategori,
              deskripsiLaporan: 'Laporan yang diminta klarifikasi oleh admin.',
              deskripsiLokasi: 'Dekat perempatan Braga',
              alamatPeta:
                  'Kelurahan Braga, Kecamatan Sumur Bandung, Kota Bandung, Jawa Barat',
              kecamatan: 'Sumur Bandung',
              latitude: -6.917474,
              longitude: 107.609810,
              metodeLokasi: MetodeLokasi.peta,
              lokasiDikonfirmasiAtUtc: waktu,
              dibuatAtUtc: waktu,
              kunciKirim: 'uji-warga-klarifikasi-3',
            ),
            idJenisSampah: [idJenis],
            foto: [
              FotoLaporan.baru(
                namaBerkas: 'k1.jpg',
                bytes: _buatJpgBerpola(sudut: 0.1, zoom: 1.0),
              ),
              FotoLaporan.baru(
                namaBerkas: 'k2.jpg',
                bytes: _buatJpgBerpola(sudut: 1.0, zoom: 1.3, geserX: 40),
              ),
              FotoLaporan.baru(
                namaBerkas: 'k3.jpg',
                bytes: _buatJpgBerpola(sudut: -0.7, zoom: 2.0, geserX: -25),
              ),
            ],
          );

          await database.simpanVerifikasi(
            idAdmin: 1,
            idLaporan: laporanKlarifikasi.idLaporan!,
            versi: 1,
            hasil: HasilVerifikasi.belumDapatDipastikan,
            kesimpulan: 'Patokan lokasi belum terlihat jelas.',
            kebutuhanKlarifikasi:
                'Mohon foto patokan jalan di depan lokasi sampah.',
          );

          final barisBaru = await db.query(
            'laporan',
            columns: ['status_penanganan'],
            where: 'id_laporan = ?',
            whereArgs: [laporanBaru.idLaporan],
          );
          statusDbBaru = barisBaru.single['status_penanganan'] as String;
        });

        // Pastikan status di SQLite tetap 'Baru' (tidak diubah)
        expect(statusDbBaru, 'Baru');

        // Cek RiwayatLaporan pada viewport HP 360x800
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        Future<void> tungguWidget(Finder target) async {
          for (var i = 0; i < 40; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump(const Duration(milliseconds: 50));
            if (target.evaluate().isNotEmpty) return;
          }
        }

        Future<void> gulirKe(Finder target) async {
          final daftar = find.descendant(
            of: find.byType(KontenWarga),
            matching: find.byType(Scrollable),
          );
          for (var i = 0; i < 20; i++) {
            if (target.hitTestable().evaluate().isNotEmpty) return;
            final posisi = tester.state<ScrollableState>(daftar.first).position;
            final berikutnya = (posisi.pixels + 320).clamp(
              posisi.minScrollExtent,
              posisi.maxScrollExtent,
            );
            posisi.jumpTo(berikutnya);
            await tester.pump(const Duration(milliseconds: 80));
            if (berikutnya >= posisi.maxScrollExtent &&
                target.hitTestable().evaluate().isNotEmpty) {
              return;
            }
          }
        }

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RiwayatLaporan(idWarga: 2),
            ),
          );
        });
        await tungguWidget(find.textContaining('dari 3 laporan'));
        await gulirKe(find.text(laporanBaru.kodeLaporan!));

        expect(tester.takeException(), isNull);
        expect(find.text(laporanBaru.kodeLaporan!), findsOneWidget);
        // "Menunggu verifikasi" hanya 1 (milik laporanBaru; laporanLama berstatus Diterima)
        expect(find.text('Menunggu verifikasi'), findsOneWidget);
        await gulirKe(find.text(laporanLama.kodeLaporan!));
        expect(find.text(laporanLama.kodeLaporan!), findsOneWidget);
        expect(find.text('Diterima'), findsOneWidget);

        // Cek DetailLaporanTersimpan untuk laporanBaru (stempel GUB + koordinat kamera)
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DetailLaporanTersimpan(
                idLaporan: laporanBaru.idLaporan!,
                idWarga: 2,
              ),
            ),
          );
        });
        await tungguWidget(find.text('Menunggu verifikasi'));

        expect(tester.takeException(), isNull);
        expect(find.text('Menunggu verifikasi'), findsOneWidget);

        // Gulir ke bagian foto bukti lalu cek stempel GUB dan dialog perbesar foto
        final judulFoto = find.text('Foto bukti laporan');
        await gulirKe(judulFoto);
        expect(find.byType(FotoBuktiBerstempel), findsWidgets);
        expect(find.textContaining(laporanBaru.kodeLaporan!), findsWidgets);
        expect(find.textContaining('-6.916111, 107.611222'), findsWidgets);

        final tombolPerbesar = find.text('Perbesar foto');
        await gulirKe(tombolPerbesar);
        await tester.tap(tombolPerbesar.first);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Tutup foto'), findsOneWidget);
        expect(find.text('Jl. Asia Afrika, Sumur Bandung'), findsWidgets);
        await tester.tap(find.text('Tutup foto'));
        await tester.pump(const Duration(milliseconds: 300));

        // Cek DetailLaporanTersimpan untuk laporanLama (tanpa metadata & status Diterima)
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DetailLaporanTersimpan(
                key: ValueKey('detail-${laporanLama.idLaporan}'),
                idLaporan: laporanLama.idLaporan!,
                idWarga: 2,
              ),
            ),
          );
        });
        await tungguWidget(find.text('Diterima'));

        expect(tester.takeException(), isNull);
        expect(find.text('Menunggu verifikasi'), findsNothing);
        expect(find.text('Diterima'), findsOneWidget);
        await gulirKe(find.text('Foto laporan lama'));
        expect(find.text('Foto laporan lama'), findsWidgets);

        // Cek Detail klarifikasi + desktop 1366x768 tanpa overflow
        tester.view.physicalSize = const Size(1366, 768);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: DetailLaporanTersimpan(
                key: ValueKey('detail-${laporanKlarifikasi.idLaporan}'),
                idLaporan: laporanKlarifikasi.idLaporan!,
                idWarga: 2,
              ),
            ),
          );
        });
        await tungguWidget(find.text('Permintaan Klarifikasi dari Admin'));

        expect(tester.takeException(), isNull);
        expect(find.text('Permintaan Klarifikasi dari Admin'), findsOneWidget);
        expect(
          find.text('Mohon foto patokan jalan di depan lokasi sampah.'),
          findsOneWidget,
        );
        expect(find.text('Kirim Klarifikasi'), findsOneWidget);
        expect(find.text('Menunggu verifikasi'), findsNothing);

        // Cek RiwayatLaporan pada desktop 1366x768 & kondisi filter kosong + reset
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RiwayatLaporan(
                key: ValueKey('riwayat-desktop'),
                idWarga: 2,
              ),
            ),
          );
        });
        await tungguWidget(find.textContaining('dari 3 laporan'));
        expect(tester.takeException(), isNull);

        // Filter ke status 'Selesai' (kosong) -> tampilkan aksi Reset Filter
        await tester.tap(find.byType(DropdownButtonFormField<StatusPenanganan>));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Selesai').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Terapkan Filter'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await gulirKe(find.text('Tidak ada laporan sesuai filter'));
        expect(find.text('Tidak ada laporan sesuai filter'), findsOneWidget);
        expect(find.text('Reset Filter'), findsWidgets);

        await tester.tap(find.text('Reset Filter').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('3 dari 3 laporan'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'BuatLaporan tanpa overflow di 360px & 1366px',
      (tester) async {
        for (final ukuran in const [Size(360, 800), Size(1366, 768)]) {
          tester.view.physicalSize = ukuran;
          tester.view.devicePixelRatio = 1.0;

          await tester.runAsync(() async {
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                home: BuatLaporan(key: ValueKey(ukuran), idWarga: 1),
              ),
            );
          });
          for (var i = 0; i < 30; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump(const Duration(milliseconds: 50));
            if (find.text('Pelapor · Annisa').evaluate().isNotEmpty) break;
          }

          expect(
            tester.takeException(),
            isNull,
            reason: 'BuatLaporan gagal pada viewport $ukuran',
          );
          expect(find.text('Lokasi Sampah'), findsOneWidget);
          expect(find.text('Kirim Laporan'), findsOneWidget);

          final daftarForm = find.descendant(
            of: find.byType(KontenWarga),
            matching: find.byType(Scrollable),
          );
          await tester.scrollUntilVisible(
            find.text('0 dari 3 foto siap'),
            300,
            scrollable: daftarForm.first,
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.text('Bukti Foto'), findsOneWidget);
          expect(find.text('0 dari 3 foto siap'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });

  test('migrasi SQLite v10 ke v11 mempertahankan laporan dan foto lama', () async {
    final pathLama = p.join(direktoriUji.path, 'uji_migrasi_v10.db');
    final dbV10 = await databaseFactory.openDatabase(
      pathLama,
      options: OpenDatabaseOptions(
        version: 10,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE foto (
              id_foto INTEGER PRIMARY KEY AUTOINCREMENT,
              id_laporan INTEGER NOT NULL,
              sumber TEXT NOT NULL,
              nama_berkas TEXT NOT NULL,
              mime_type TEXT NOT NULL,
              ukuran_byte INTEGER NOT NULL,
              sha256 TEXT NOT NULL,
              data_foto BLOB NOT NULL,
              diunggah_at_utc TEXT NOT NULL
            )
          ''');
          final bytes = _buatJpgBerpola(sudut: 0.3, zoom: 1.0);
          final fotoLama = FotoLaporan.baru(namaBerkas: 'v10.jpg', bytes: bytes);
          await db.insert('foto', {
            ...fotoLama.toMap(),
            'id_laporan': 99,
            'diunggah_at_utc': '2026-11-01T00:00:00Z',
          });
        },
      ),
    );
    await dbV10.close();

    // Jalankan skema alter v11 yang sama dan pastikan data lama tetap terbaca
    final dbV11 = await databaseFactory.openDatabase(
      pathLama,
      options: OpenDatabaseOptions(
        version: 11,
        onUpgrade: (db, lama, baru) async {
          expect(lama, 10);
          expect(baru, 11);
          await db.execute('ALTER TABLE foto ADD COLUMN slot_foto INTEGER');
          await db.execute('ALTER TABLE foto ADD COLUMN asal_foto TEXT');
          await db.execute('ALTER TABLE foto ADD COLUMN diambil_at_utc TEXT');
          await db.execute('ALTER TABLE foto ADD COLUMN lat_ambil REAL');
          await db.execute('ALTER TABLE foto ADD COLUMN lon_ambil REAL');
          await db.execute('ALTER TABLE foto ADD COLUMN akurasi_ambil_m REAL');
          await db.execute('ALTER TABLE foto ADD COLUMN keterangan_ambil TEXT');
          await db.execute('ALTER TABLE foto ADD COLUMN status_lokasi_ambil TEXT');
        },
      ),
    );
    final rows = await dbV11.query('foto');
    expect(rows.length, 1);
    final baca = FotoLaporan.fromMap(rows.single);
    expect(baca.namaBerkas, 'v10.jpg');
    expect(baca.metadata, isNull);
    await dbV11.close();
  });
}
