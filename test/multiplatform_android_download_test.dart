import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tubes_glowupbandung_707012400107/config/apk_download_config.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/theme_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/helpers/pengaturan_helper.dart';
import 'package:tubes_glowupbandung_707012400107/navigation/app_routes.dart';
import 'package:tubes_glowupbandung_707012400107/pages/login.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';
import 'package:tubes_glowupbandung_707012400107/theme/app_theme.dart';

void main() {
  setUp(() {
    SesiAkun.keluar();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    SesiAkun.keluar();
  });

  testWidgets(
    'Kartu Unduh Aplikasi Android tampil di Web (desktop & 360px, terang & gelap) dan membuka URL resmi',
    (tester) async {
      final launched = <Uri>[];

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        for (final size in [const Size(1280, 800), const Size(360, 780)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            BlocProvider<AuthCubit>(
              create: (_) => AuthCubit(),
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                home: HalamanLogin(
                  tampilkanUnduhAndroid: true,
                  peluncurUnduhan: (uri) async {
                    launched.add(uri);
                    return true;
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const ValueKey('kartu-unduh-android')), findsOneWidget);
          expect(find.text('Unduh Aplikasi Android'), findsOneWidget);
          expect(
            find.text('Versi ${ApkDownloadConfig.versionLabel}'),
            findsOneWidget,
          );
          expect(
            find.text('Ukuran ${ApkDownloadConfig.sizeLabel}'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      }

      final tombol = find.byKey(const ValueKey('tombol-unduh-apk-android'));
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();

      expect(launched, hasLength(1));
      expect(
        launched.single.toString(),
        'https://gub.sikc.my.id/downloads/glowup-bandung.apk',
      );
    },
  );

  testWidgets(
    'Kartu Unduh Aplikasi Android tersembunyi di aplikasi native Android (tampilkanUnduhAndroid: false)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        BlocProvider<AuthCubit>(
          create: (_) => AuthCubit(),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HalamanLogin(tampilkanUnduhAndroid: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('kartu-unduh-android')), findsNothing);
      expect(find.byKey(const ValueKey('tombol-unduh-apk-android')), findsNothing);
      expect(find.text('Konfigurasi Server API'), findsNothing);
      expect(find.byKey(const ValueKey('api-base-url-input')), findsNothing);
    },
  );

  testWidgets(
    'Halaman Login publik (terang & gelap) menyembunyikan panel Konfigurasi Server API dan URL teknis',
    (tester) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        for (final size in [const Size(390, 844), const Size(1280, 800)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            BlocProvider<AuthCubit>(
              create: (_) => AuthCubit(),
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                home: const HalamanLogin(tampilkanUnduhAndroid: false),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Masuk'), findsWidgets);
          expect(find.byKey(const ValueKey('login-email')), findsOneWidget);
          expect(find.byKey(const ValueKey('login-password')), findsOneWidget);
          expect(find.byKey(const ValueKey('login-submit')), findsOneWidget);
          expect(find.text('Konfigurasi Server API'), findsNothing);
          expect(find.text('URL Backend Laravel'), findsNothing);
          expect(find.byKey(const ValueKey('api-base-url-input')), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  test(
    'SharedPreferences menyimpan dan memulihkan tema gelap serta sesi API lintas buka ulang',
    () async {
      final pengaturan = PengaturanHelper.instance;
      expect(await pengaturan.muatTemaGelap(), isFalse);
      expect(await pengaturan.muatSesiApi(), isNull);

      final themeCubit = ThemeCubit(
        temaAwal: ThemeMode.light,
        pengaturan: pengaturan,
      );
      addTearDown(themeCubit.close);

      await themeCubit.ubahModeGelap(true);
      expect(themeCubit.state, ThemeMode.dark);
      expect(await pengaturan.muatTemaGelap(), isTrue);

      final akun = AkunAktif.dariApi(
        id: 14,
        nama: 'Warga Uji Multiplatform',
        email: 'warga@gub.test',
        peran: PeranAkun.warga,
        token: 'token-uji-multiplatform',
      );
      await pengaturan.simpanSesiApi(akun);

      final pulih = await pengaturan.muatSesiApi();
      expect(pulih, isNotNull);
      expect(pulih!.id, 14);
      expect(pulih.nama, 'Warga Uji Multiplatform');
      expect(pulih.email, 'warga@gub.test');
      expect(pulih.peran, PeranAkun.warga);
      expect(pulih.modeApi, isTrue);

      await pengaturan.hapusSesiApi();
      expect(await pengaturan.muatSesiApi(), isNull);
    },
  );

  test('Route preview redesign tidak aktif pada mode release (izinkanPreview: false)', () {
    final routes = AppRoutes.daftarRoute(izinkanPreview: false);
    expect(routes.containsKey(AppRoutes.previewRedesign), isFalse);
  });
}
