import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tubes_glowupbandung_707012400107/navigation/app_routes.dart';
import 'package:tubes_glowupbandung_707012400107/pages/preview_redesign_gub.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

void main() {
  for (final ukuran in [const Size(360, 800), const Size(1280, 800)]) {
    testWidgets(
      'Revisi preview 4 layar tampil tanpa overflow, utuh di ${ukuran.width.toInt()}x${ukuran.height.toInt()}, dan sinkron Petugas -> Admin',
      (tester) async {
        tester.view.physicalSize = ukuran;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const PreviewRedesignGubPage(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Beranda Warga: Buat Laporan, 3 pintasan utuh, Perkembangan, 1 Balas Klarifikasi
        expect(find.text('Buat Laporan'), findsWidgets);
        expect(find.text('Riwayat'), findsWidgets);
        expect(find.text('Notifikasi'), findsWidgets);
        expect(find.text('Klarifikasi'), findsOneWidget);
        expect(find.text('Perkembangan Laporan Terakhir'), findsOneWidget);
        expect(find.text('Balas Klarifikasi'), findsOneWidget);

        // 2. Beranda Petugas: Tugas Berikutnya di atas + 1 tombol dominan + menu Jadwal terpisah
        final tabPetugas = find.byKey(
          const ValueKey('tab-preview-berandaPetugas'),
        );
        await tester.ensureVisible(tabPetugas);
        await tester.pumpAndSettle();
        await tester.tap(tabPetugas);
        await tester.pumpAndSettle();
        expect(find.text('TUGAS BERIKUTNYA'), findsOneWidget);
        expect(find.text('Mulai Penanganan'), findsOneWidget);

        final aksiTahap = find.byKey(
          const ValueKey('preview-petugas-aksi-tahap'),
        );
        await tester.ensureVisible(aksiTahap);
        await tester.pumpAndSettle();
        await tester.tap(aksiTahap);
        await tester.pumpAndSettle();
        expect(find.text('Ambil & Kirim Foto After'), findsOneWidget);

        // 3. Ketersediaan Saya: Senin–Minggu kelihatan semua, ubah Kamis Raka ke Pagi 08–12 -> Simpan
        final tabKetersediaan = find.byKey(
          const ValueKey('tab-preview-ketersediaanSaya'),
        );
        await tester.ensureVisible(tabKetersediaan);
        await tester.pumpAndSettle();
        await tester.tap(tabKetersediaan);
        await tester.pumpAndSettle();
        for (final namaHari in [
          'Senin',
          'Selasa',
          'Rabu',
          'Kamis',
          'Jumat',
          'Sabtu',
          'Minggu',
        ]) {
          expect(find.text(namaHari), findsWidgets);
        }

        // Pilih Kamis (default) lalu terapkan Pagi 08–12 dan Simpan
        final presetPagi = find.byKey(const ValueKey('preset-pagi'));
        await tester.ensureVisible(presetPagi);
        await tester.pumpAndSettle();
        await tester.tap(presetPagi);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('preview-simpan-ketersediaan')),
        );
        await tester.pumpAndSettle();

        // 4. Buat Jadwal Admin: ganti waktu ke 11.00–13.00 -> Raka (Driver) yang terpilih
        //    langsung dievaluasi ulang & muncul peringatan perlu diganti dengan alasan konkret!
        final tabAdmin = find.byKey(
          const ValueKey('tab-preview-buatJadwalAdmin'),
        );
        await tester.ensureVisible(tabAdmin);
        await tester.pumpAndSettle();
        await tester.tap(tabAdmin);
        await tester.pumpAndSettle();

        expect(
          find.text('Pilih Tanggal & Jam Penugasan (WIB)'),
          findsOneWidget,
        );

        final slot1113 = find.byKey(const ValueKey('slot-11-13'));
        await tester.ensureVisible(slot1113);
        await tester.pumpAndSettle();
        await tester.tap(slot1113);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('peringatan-ganti-tim')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Tersedia sampai 12.00 WIB, sementara jadwal berakhir 13.00 WIB.',
          ),
          findsWidgets,
        );
      },
    );
  }

  test('Route preview redesign nonaktif saat mode release (izinkanPreview: false)', () {
    final ruteRelease = AppRoutes.daftarRoute(izinkanPreview: false);
    expect(ruteRelease.containsKey(AppRoutes.previewRedesign), isFalse);

    final ruteDebug = AppRoutes.daftarRoute(izinkanPreview: true);
    expect(ruteDebug.containsKey(AppRoutes.previewRedesign), isTrue);
  });
}
