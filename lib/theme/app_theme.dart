import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // Palet resmi dari logo Daun Bara Glow Up Bandung.
  static const biruKobalt = Color(0xFF002DBA);
  static const biruDalam = Color(0xFF001E80);
  static const biruMuda = Color(0xFFE6EEFF);
  static const jinggaBara = Color(0xFFFD691F);
  static const jinggaTeks = Color(0xFFC2440A);
  static const jinggaLembut = Color(0xFFFFF1E8);

  // Alias kompatibilitas untuk komponen yang sudah ada.
  static const warnaDasar = biruKobalt;
  static const hijauGelap = biruDalam;
  static const hijauSedang = biruKobalt;
  static const aksenTerang = biruMuda;

  static ThemeData get lightTheme => _buatTema(Brightness.light);
  static ThemeData get darkTheme => _buatTema(Brightness.dark);

  static ThemeData _buatTema(Brightness brightness) {
    final gelap = brightness == Brightness.dark;
    final skema =
        ColorScheme.fromSeed(
          seedColor: biruKobalt,
          brightness: brightness,
        ).copyWith(
          primary: gelap ? const Color(0xFFA6C2FF) : biruKobalt,
          onPrimary: gelap ? const Color(0xFF0A1D56) : Colors.white,
          primaryContainer: gelap
              ? const Color(0xFF1D356F)
              : biruMuda,
          onPrimaryContainer: gelap
              ? const Color(0xFFE6EEFF)
              : const Color(0xFF0A2270),
          secondary: gelap ? const Color(0xFFFFB48A) : jinggaBara,
          onSecondary: gelap ? const Color(0xFF4F1B00) : Colors.white,
          secondaryContainer: gelap
              ? const Color(0xFF522710)
              : jinggaLembut,
          onSecondaryContainer: gelap
              ? const Color(0xFFFFDCC8)
              : const Color(0xFF8B2E03),
          surface: gelap ? const Color(0xFF151F33) : Colors.white,
          surfaceContainerLowest: gelap
              ? const Color(0xFF11192A)
              : const Color(0xFFF9FBFF),
          surfaceContainerLow: gelap
              ? const Color(0xFF19243A)
              : const Color(0xFFF3F6FC),
          surfaceContainerHigh: gelap
              ? const Color(0xFF212E47)
              : const Color(0xFFEAF0FA),
          onSurface: gelap ? const Color(0xFFEEF3FC) : const Color(0xFF0F1B33),
          onSurfaceVariant: gelap
              ? const Color(0xFFB5C4DF)
              : const Color(0xFF4B5B78),
          outline: gelap ? const Color(0xFF4B5C7A) : const Color(0xFFBCC9DF),
          outlineVariant: gelap
              ? const Color(0xFF2E3D59)
              : const Color(0xFFDCE4F2),
          error: gelap ? const Color(0xFFFFB4A9) : const Color(0xFFB42318),
          onError: gelap ? const Color(0xFF690005) : Colors.white,
          errorContainer: gelap
              ? const Color(0xFF5A1D1B)
              : const Color(0xFFFDECEB),
          onErrorContainer: gelap
              ? const Color(0xFFFFDAD6)
              : const Color(0xFF8A1B13),
        );

    final dasar = ThemeData(
      useMaterial3: true,
      colorScheme: skema,
      fontFamily: 'Roboto',
    );

    final bentukTombol = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final batasInput = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: skema.outlineVariant),
    );
    const teksTombol = TextStyle(
      fontWeight: FontWeight.w700,
      fontSize: 14,
      letterSpacing: 0.1,
    );

    WidgetStateProperty<Color?> overlayFokus(Color warna) =>
        WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return warna.withValues(alpha: 0.22);
          }
          if (states.contains(WidgetState.hovered)) {
            return warna.withValues(alpha: 0.08);
          }
          if (states.contains(WidgetState.pressed)) {
            return warna.withValues(alpha: 0.14);
          }
          return null;
        });

    return dasar.copyWith(
      scaffoldBackgroundColor: gelap
          ? const Color(0xFF0E1626)
          : const Color(0xFFF4F7FC),
      focusColor: skema.primary.withValues(alpha: 0.20),
      hoverColor: skema.primary.withValues(alpha: 0.07),
      dividerColor: skema.outlineVariant,
      dividerTheme: DividerThemeData(
        color: skema.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      textTheme: dasar.textTheme.copyWith(
        headlineLarge: TextStyle(
          fontSize: 34,
          height: 1.14,
          letterSpacing: -0.75,
          fontWeight: FontWeight.w800,
          color: skema.onSurface,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          height: 1.18,
          letterSpacing: -0.55,
          fontWeight: FontWeight.w800,
          color: skema.onSurface,
        ),
        headlineSmall: TextStyle(
          fontSize: 22,
          height: 1.24,
          letterSpacing: -0.35,
          fontWeight: FontWeight.w800,
          color: skema.onSurface,
        ),
        titleLarge: TextStyle(
          fontSize: 19,
          height: 1.28,
          letterSpacing: -0.2,
          fontWeight: FontWeight.w700,
          color: skema.onSurface,
        ),
        titleMedium: TextStyle(
          fontSize: 15.5,
          height: 1.35,
          letterSpacing: -0.1,
          fontWeight: FontWeight.w700,
          color: skema.onSurface,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w700,
          color: skema.onSurface,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.5,
          color: skema.onSurface,
        ),
        bodySmall: TextStyle(
          fontSize: 13,
          height: 1.45,
          color: skema.onSurfaceVariant,
        ),
        labelLarge: const TextStyle(
          fontSize: 13.5,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: skema.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: skema.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: gelap ? const Color(0xFF1A253B) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        labelStyle: TextStyle(
          color: skema.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: skema.primary,
          fontWeight: FontWeight.w700,
        ),
        hintStyle: TextStyle(
          color: skema.onSurfaceVariant.withValues(alpha: 0.78),
        ),
        helperStyle: TextStyle(
          color: skema.onSurfaceVariant,
          fontSize: 12.5,
          height: 1.35,
        ),
        errorStyle: TextStyle(
          color: skema.error,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        border: batasInput,
        enabledBorder: batasInput,
        focusedBorder: batasInput.copyWith(
          borderSide: BorderSide(color: skema.primary, width: 2),
        ),
        errorBorder: batasInput.copyWith(
          borderSide: BorderSide(color: skema.error, width: 1.25),
        ),
        focusedErrorBorder: batasInput.copyWith(
          borderSide: BorderSide(color: skema.error, width: 2),
        ),
        errorMaxLines: 3,
        helperMaxLines: 3,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: skema.primary,
              foregroundColor: skema.onPrimary,
              disabledBackgroundColor: skema.onSurface.withValues(alpha: 0.12),
              disabledForegroundColor: skema.onSurface.withValues(alpha: 0.45),
              shape: bentukTombol,
              minimumSize: const Size(48, 46),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              textStyle: teksTombol,
              elevation: 0,
            ).copyWith(
              overlayColor: overlayFokus(skema.onPrimary),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: skema.secondary, width: 2);
                }
                return BorderSide.none;
              }),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              shape: bentukTombol,
              minimumSize: const Size(48, 46),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              textStyle: teksTombol,
              foregroundColor: skema.primary,
            ).copyWith(
              overlayColor: overlayFokus(skema.primary),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: skema.primary, width: 2);
                }
                if (states.contains(WidgetState.disabled)) {
                  return BorderSide(
                    color: skema.outlineVariant.withValues(alpha: 0.6),
                  );
                }
                return BorderSide(color: skema.outline);
              }),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              shape: bentukTombol,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: teksTombol,
              foregroundColor: skema.primary,
            ).copyWith(
              overlayColor: overlayFokus(skema.primary),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: skema.primary, width: 2);
                }
                return BorderSide.none;
              }),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: bentukTombol,
        ).copyWith(overlayColor: overlayFokus(skema.primary)),
      ),
      chipTheme: dasar.chipTheme.copyWith(
        side: BorderSide(color: skema.outlineVariant),
        shape: const StadiumBorder(),
        selectedColor: skema.primaryContainer,
        checkmarkColor: skema.primary,
        labelStyle: TextStyle(
          color: skema.onSurface,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: skema.outline, width: 1.5),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: skema.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: TextStyle(
          color: skema.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: skema.surface,
        indicatorColor: skema.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? skema.primary
                : skema.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (state) => TextStyle(
            fontSize: 11.5,
            height: 1.25,
            fontWeight: state.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color: state.contains(WidgetState.selected)
                ? skema.primary
                : skema.onSurfaceVariant,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: gelap
            ? const Color(0xFF233252)
            : const Color(0xFF102042),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: bentukTombol,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: skema.primary,
        linearTrackColor: skema.primaryContainer,
        linearMinHeight: 4,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _TransisiGlow(),
          TargetPlatform.iOS: _TransisiGlow(),
          TargetPlatform.macOS: _TransisiGlow(),
          TargetPlatform.windows: _TransisiGlow(),
          TargetPlatform.linux: _TransisiGlow(),
          TargetPlatform.fuchsia: _TransisiGlow(),
        },
      ),
    );
  }
}

class _TransisiGlow extends PageTransitionsBuilder {
  const _TransisiGlow();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final masuk = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: masuk,
      child: SlideTransition(
        position: masuk.drive(
          Tween(begin: const Offset(0, 0.012), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}
