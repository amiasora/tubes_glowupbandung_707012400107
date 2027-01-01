import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tubes_glowupbandung_707012400107/cubit/form_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/riwayat_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/theme_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/helpers/pengaturan_helper.dart';
import 'package:tubes_glowupbandung_707012400107/main.dart';
import 'package:tubes_glowupbandung_707012400107/navigation/app_routes.dart';
import 'package:tubes_glowupbandung_707012400107/pages/detail_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/login.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pengaturan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pratinjau_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/profil.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Future<NavigatorState> _bukaAplikasi(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1000, 1200);

  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(const AplikasiGlowUpBandung());
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);

  return tester.state<NavigatorState>(find.byType(Navigator).first);
}

void main() {
  setUp(() {
    SesiAkun.keluar();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    SesiAkun.keluar();
  });

  testWidgets(
    'Aplikasi membuka layar Masuk saat belum login, menjaga rute berizin, dan menyimpan tema via ThemeCubit + SharedPreferences',
    (tester) async {
      final navigator = await _bukaAplikasi(tester);

      expect(find.byType(HalamanLogin), findsOneWidget);
      expect(find.byKey(const ValueKey('login-email')), findsOneWidget);
      expect(find.byKey(const ValueKey('login-password')), findsOneWidget);

      // Rute internal berizin harus tetap mengarahkan pengguna tanpa sesi ke layar Masuk.
      navigator.pushNamed(AppRoutes.riwayatLaporan);
      await tester.pumpAndSettle();
      expect(find.byType(HalamanLogin), findsWidgets);

      // Pengaturan tema gelap/terang berjalan melalui ThemeCubit & SharedPreferences.
      navigator.pushNamed(AppRoutes.pengaturan);
      await tester.pumpAndSettle();

      expect(find.byType(Pengaturan), findsOneWidget);
      final themeCubit = navigator.context.read<ThemeCubit>();
      expect(themeCubit.state, ThemeMode.light);

      await tester.tap(find.byKey(const ValueKey('sakelar-mode-gelap')));
      await tester.pumpAndSettle();

      expect(themeCubit.state, ThemeMode.dark);
      expect(await PengaturanHelper.instance.muatTemaGelap(), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RiwayatLaporanCubit dan FormLaporanCubit berbagi state antar halaman, menolak duplikat, dan memperbarui status',
    (tester) async {
      final navigator = await _bukaAplikasi(tester);
      final riwayat = navigator.context.read<RiwayatLaporanCubit>();
      final form = navigator.context.read<FormLaporanCubit>();

      const laporanAwal = <String, String>{
        'judul': 'Tumpukan sampah di Jalan Braga',
        'lokasi': 'Jalan Braga',
        'status': 'Menunggu',
        'deskripsi': 'Sampah menumpuk di sisi jalan.',
      };

      // Konfirmasi laporan melalui DetailLaporan memperbarui RiwayatLaporanCubit.
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const DetailLaporan(data: laporanAwal),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Detail Laporan'), findsOneWidget);
      await tester.tap(find.text('Konfirmasi Laporan'));
      await tester.pump();
      expect(find.text('Memproses...'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(riwayat.totalLaporan, 1);
      expect(riwayat.sudahTersimpan(laporanAwal), isTrue);

      // Status selesai dan tampilan jumlah pada Profil mengikuti Cubit yang sama.
      riwayat.tandaiSelesai(laporanAwal);
      expect(riwayat.totalSelesai, 1);

      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Profil())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lihat Riwayat Laporan (1)'), findsOneWidget);

      // FormLaporanCubit menolak duplikat dengan judul & lokasi yang sama pada PratinjauLaporan.
      form.ubahJudul('Tumpukan sampah di Jalan Braga');
      form.ubahLokasi('Jalan Braga');
      form.ubahDeskripsi('Pengiriman ulang laporan yang sama.');
      form.ubahPersetujuan(true);
      expect(form.state.formLengkap, isTrue);

      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const PratinjauLaporan()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kirim Laporan'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Laporan dengan judul dan lokasi yang sama sudah tersimpan.',
        ),
        findsOneWidget,
      );
      expect(riwayat.totalLaporan, 1);

      // Penghapusan dan reset draft memperbarui Cubit dengan bersih.
      riwayat.hapusLaporan(laporanAwal);
      form.kosongkanForm();
      expect(riwayat.totalLaporan, 0);
      expect(form.state.formLengkap, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
