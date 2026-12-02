import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Komponen logo resmi Daun Bara Glow Up Bandung.
///
/// Menggunakan aset `assets/images/glow_up_bandung_logo.png` secara utuh
/// tanpa mengubah proporsi daun putih, ujung api jingga, latar biru kobalt,
/// maupun ruang kosong di sekeliling simbol.
class LogoGlow extends StatelessWidget {
  const LogoGlow({
    super.key,
    this.ukuran = 36,
    this.radius,
    this.bingkaiTerang = false,
  });

  static const String jalurAset = 'assets/images/glow_up_bandung_logo.png';

  final double ukuran;
  final double? radius;
  final bool bingkaiTerang;

  @override
  Widget build(BuildContext context) {
    final sudut = radius ?? (ukuran * 0.24).clamp(6.0, 22.0);
    return Semantics(
      image: true,
      label: 'Logo Glow Up Bandung',
      child: Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          color: AppTheme.biruKobalt,
          borderRadius: BorderRadius.circular(sudut),
          border: bingkaiTerang
              ? Border.all(
                  color: Colors.white.withValues(alpha: 0.24),
                  width: 1,
                )
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          jalurAset,
          width: ukuran,
          height: ukuran,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'Logo Glow Up Bandung',
        ),
      ),
    );
  }
}

/// Lockup identitas Glow Up Bandung: simbol `LogoGlow` disertai teks UI
/// "Glow Up Bandung" (dan opsional subjudul) apabila ruang mencukupi.
class MerekGlow extends StatelessWidget {
  const MerekGlow({
    super.key,
    this.terang = false,
    this.ukuranLogo = 36,
    this.tampilkanTeks = true,
    this.subjudul,
  });

  final bool terang;
  final double ukuranLogo;
  final bool tampilkanTeks;
  final String? subjudul;

  @override
  Widget build(BuildContext context) {
    if (!tampilkanTeks) {
      return LogoGlow(ukuran: ukuranLogo, bingkaiTerang: terang);
    }

    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LogoGlow(ukuran: ukuranLogo, bingkaiTerang: terang),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Glow Up Bandung',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.titleMedium?.copyWith(
                  color: terang ? Colors.white : skema.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.15,
                ),
              ),
              if (subjudul != null)
                Text(
                  subjudul!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelSmall?.copyWith(
                    color: terang
                        ? const Color(0xFFD8E5FF)
                        : skema.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
