import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/admin_jadwal_cubit.dart';
import '../cubit/admin_laporan_cubit.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/petugas_ketersediaan_cubit.dart';
import '../cubit/petugas_penugasan_cubit.dart';
import '../cubit/warga_laporan_cubit.dart';
import '../cubit/warga_notifikasi_cubit.dart';
import '../services/sesi_akun.dart';
import '../theme/app_theme.dart';
import 'logo_glow.dart';

export 'logo_glow.dart' show LogoGlow, MerekGlow;

/// Membersihkan sesi & cache tampilan Cubit saat server menolak token (401),
/// lalu mengarahkan pengguna kembali ke halaman login.
void tanganiSesiBerakhir(BuildContext context, {String? pesan}) {
  try {
    context.read<WargaLaporanCubit>().bersihkan();
  } catch (_) {}
  try {
    context.read<WargaNotifikasiCubit>().bersihkan();
  } catch (_) {}
  try {
    context.read<AdminLaporanCubit>().bersihkan();
  } catch (_) {}
  try {
    context.read<AdminJadwalCubit>().bersihkan();
  } catch (_) {}
  try {
    context.read<PetugasPenugasanCubit>().bersihkan();
  } catch (_) {}
  try {
    context.read<PetugasKetersediaanCubit>().bersihkan();
  } catch (_) {}

  var sudahDitanganiAuth = false;
  try {
    context.read<AuthCubit>().tanganiTokenDitolak(pesan);
    sudahDitanganiAuth = true;
  } catch (_) {}
  if (!sudahDitanganiAuth) {
    SesiAkun.keluar();
  }

  Navigator.of(
    context,
    rootNavigator: true,
  ).pushNamedAndRemoveUntil<Object?>('/', (_) => false);
}

enum MenuWarga {
  dashboard('Dashboard', '/'),
  buatLaporan('Buat Laporan', '/buat-laporan'),
  riwayat('Riwayat Laporan', '/riwayat-laporan'),
  notifikasi('Notifikasi', '/notifikasi');

  const MenuWarga(this.label, this.route);

  final String label;
  final String route;
}

class KerangkaWarga extends StatelessWidget {
  const KerangkaWarga({
    super.key,
    required this.menuAktif,
    required this.child,
    this.navigasiAktif = true,
    this.onKembali,
  });

  final MenuWarga menuAktif;
  final Widget child;
  final bool navigasiAktif;
  final Future<void> Function()? onKembali;

  @override
  Widget build(BuildContext context) => KerangkaPeran(
    peran: PeranAkun.warga,
    ruteAktif: menuAktif.route,
    menu: {for (final item in MenuWarga.values) item.route: item.label},
    navigasiAktif: navigasiAktif,
    onKembali: onKembali,
    child: child,
  );
}

class KerangkaPeran extends StatefulWidget {
  const KerangkaPeran({
    super.key,
    required this.peran,
    required this.ruteAktif,
    required this.menu,
    required this.child,
    this.navigasiAktif = true,
    this.onKembali,
  });

  final PeranAkun peran;
  final String ruteAktif;
  final Map<String, String> menu;
  final Widget child;
  final bool navigasiAktif;
  final Future<void> Function()? onKembali;

  @override
  State<KerangkaPeran> createState() => _KerangkaPeranState();
}

class _KerangkaPeranState extends State<KerangkaPeran> {
  static const _menuAdmin = {
    '/': 'Dashboard',
    '/admin/laporan': 'Laporan Masuk',
    '/admin/jadwal': 'Penjadwalan',
  };

  static const _menuPetugas = {
    '/': 'Dashboard',
    '/petugas/jadwal': 'Jadwal Pengangkutan',
    '/petugas/ketersediaan': 'Ketersediaan Saya',
    '/petugas/notifikasi': 'Notifikasi',
  };

  bool _ruteAktif = false;
  bool _pernahAktif = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final sekarangAktif = ModalRoute.isCurrentOf(context) ?? true;

    if (sekarangAktif && !_ruteAktif && _pernahAktif) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ruteAktif) {
          widget.onKembali?.call();
        }
      });
    }

    _ruteAktif = sekarangAktif;
    _pernahAktif = _pernahAktif || sekarangAktif;
  }

  void _buka(String rute) {
    if (!widget.navigasiAktif) return;

    final navigator = Navigator.of(context);

    if (rute == '/') {
      navigator.popUntil((route) => route.isFirst);
      return;
    }

    if (rute == widget.ruteAktif &&
        ModalRoute.of(context)?.settings.name == rute) {
      return;
    }

    navigator.pushNamed<Object?>(rute);
  }

  Future<void> _keluar() async {
    if (!widget.navigasiAktif) return;

    try {
      context.read<WargaLaporanCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<WargaNotifikasiCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<AdminLaporanCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<AdminJadwalCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<PetugasPenugasanCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<PetugasKetersediaanCubit>().bersihkan();
    } catch (_) {}

    AuthCubit? authCubit;
    try {
      authCubit = context.read<AuthCubit>();
    } catch (_) {
      authCubit = null;
    }

    if (authCubit != null) {
      await authCubit.keluar();
    } else {
      SesiAkun.keluar();
    }

    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamedAndRemoveUntil<Object?>('/', (_) => false);
  }

  IconData _ikon(String rute, {bool aktif = false}) => switch (rute) {
    '/' => aktif ? Icons.space_dashboard : Icons.space_dashboard_outlined,
    '/buat-laporan' => aktif ? Icons.add_circle : Icons.add_circle_outline,
    '/notifikasi' || '/petugas/notifikasi' =>
      aktif ? Icons.notifications : Icons.notifications_outlined,
    '/admin/jadwal' || '/petugas/jadwal' =>
      aktif ? Icons.calendar_month : Icons.calendar_month_outlined,
    '/petugas/ketersediaan' =>
      aktif ? Icons.event_available : Icons.event_available_outlined,
    _ => aktif ? Icons.receipt_long : Icons.receipt_long_outlined,
  };

  String _pendek(String rute) => switch (rute) {
    '/' => 'Beranda',
    '/buat-laporan' => 'Lapor',
    '/riwayat-laporan' => 'Riwayat',
    '/admin/laporan' => 'Laporan',
    '/admin/jadwal' || '/petugas/jadwal' => 'Jadwal',
    '/petugas/ketersediaan' => 'Tersedia',
    _ => 'Notifikasi',
  };

  String _pilihanAktif(Map<String, String> menu) {
    if (menu.containsKey(widget.ruteAktif)) {
      return widget.ruteAktif;
    }

    return switch (widget.peran) {
      PeranAkun.admin => '/admin/laporan',
      PeranAkun.petugas => '/petugas/jadwal',
      PeranAkun.warga => MenuWarga.riwayat.route,
    };
  }

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width;
    final desktop = lebar >= 1060;
    final ponsel = lebar < 760;
    final papanKetik = MediaQuery.viewInsetsOf(context).bottom > 0;
    final warna = Theme.of(context).colorScheme;

    final menu = switch (widget.peran) {
      PeranAkun.admin => _menuAdmin,
      PeranAkun.petugas => _menuPetugas,
      PeranAkun.warga => widget.menu,
    };

    final aktif = _pilihanAktif(menu);
    final rute = menu.keys.toList(growable: false);
    final bisaKembali = Navigator.canPop(context);

    return Scaffold(
      appBar: desktop
          ? null
          : AppBar(
              backgroundColor: warna.surface,
              foregroundColor: warna.onSurface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              toolbarHeight: ponsel ? 60 : 66,
              automaticallyImplyLeading: false,
              leading: bisaKembali
                  ? IconButton(
                      tooltip: 'Kembali',
                      onPressed: widget.navigasiAktif
                          ? () => Navigator.maybePop(context)
                          : null,
                      icon: const Icon(Icons.arrow_back),
                    )
                  : null,
              titleSpacing: bisaKembali ? 0 : 16,
              title: MerekGlow(
                ukuranLogo: ponsel ? 32 : 36,
                subjudul: ponsel ? null : 'Kota Bandung',
              ),
              actions: [
                if (!ponsel)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: LabelGlow(
                      widget.peran.label,
                      icon: Icons.person_outline,
                    ),
                  ),
                IconButton(
                  key: const ValueKey('buka-pengaturan'),
                  tooltip: 'Pengaturan',
                  onPressed: widget.navigasiAktif
                      ? () => _buka('/pengaturan')
                      : null,
                  icon: const Icon(Icons.settings_outlined),
                ),
                if (ponsel)
                  IconButton(
                    tooltip: 'Keluar',
                    onPressed: widget.navigasiAktif ? _keluar : null,
                    icon: const Icon(Icons.logout, size: 21),
                  )
                else
                  TextButton.icon(
                    onPressed: widget.navigasiAktif ? _keluar : null,
                    icon: const Icon(Icons.logout, size: 19),
                    label: const Text('Keluar'),
                  ),
                const SizedBox(width: 8),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: warna.outlineVariant,
                ),
              ),
            ),
      bottomNavigationBar: ponsel && !papanKetik && rute.length >= 2
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: warna.surface,
                border: Border(top: BorderSide(color: warna.outlineVariant)),
              ),
              child: NavigationBar(
                height: 66,
                animationDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                selectedIndex: math.max(0, rute.indexOf(aktif)),
                onDestinationSelected: widget.navigasiAktif
                    ? (index) => _buka(rute[index])
                    : null,
                destinations: [
                  for (final kunci in rute)
                    NavigationDestination(
                      enabled: widget.navigasiAktif,
                      tooltip: menu[kunci],
                      icon: Icon(_ikon(kunci)),
                      selectedIcon: Icon(_ikon(kunci, aktif: true)),
                      label: _pendek(kunci),
                    ),
                ],
              ),
            )
          : null,
      body: SafeArea(
        top: desktop,
        bottom: !ponsel || papanKetik,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!ponsel)
              _SidebarNavigasi(
                desktop: desktop,
                peran: widget.peran,
                rute: rute,
                menu: menu,
                aktif: aktif,
                navigasiAktif: widget.navigasiAktif,
                ikon: _ikon,
                onPilih: _buka,
              ),
            Expanded(
              child: desktop
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeaderDesktop(
                          peran: widget.peran,
                          judulMenu: menu[aktif] ?? widget.peran.label,
                          bisaKembali: bisaKembali,
                          navigasiAktif: widget.navigasiAktif,
                          onKembali: () => Navigator.maybePop(context),
                          onPengaturan: () => _buka('/pengaturan'),
                          onKeluar: _keluar,
                        ),
                        Expanded(child: widget.child),
                      ],
                    )
                  : widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarNavigasi extends StatelessWidget {
  const _SidebarNavigasi({
    required this.desktop,
    required this.peran,
    required this.rute,
    required this.menu,
    required this.aktif,
    required this.navigasiAktif,
    required this.ikon,
    required this.onPilih,
  });

  final bool desktop;
  final PeranAkun peran;
  final List<String> rute;
  final Map<String, String> menu;
  final String aktif;
  final bool navigasiAktif;
  final IconData Function(String rute, {bool aktif}) ikon;
  final ValueChanged<String> onPilih;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final warna = tema.colorScheme;

    return SizedBox(
      width: desktop ? 256 : 76,
      child: Material(
        color: warna.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: warna.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 16, 16),
                  child: MerekGlow(
                    ukuranLogo: 38,
                    subjudul: 'Pelaporan Sampah Bandung',
                  ),
                ),
                Divider(height: 1, color: warna.outlineVariant),
              ],
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    desktop ? 14 : 10,
                    desktop ? 18 : 16,
                    desktop ? 14 : 10,
                    16,
                  ),
                  children: [
                    if (desktop)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
                        child: Text(
                          'PORTAL ${peran.label.toUpperCase()}',
                          style: tema.textTheme.labelSmall?.copyWith(
                            color: warna.onSurfaceVariant,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    for (final kunci in rute)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: _ItemSidebar(
                          desktop: desktop,
                          label: menu[kunci]!,
                          ikon: ikon(kunci, aktif: kunci == aktif),
                          dipilih: kunci == aktif,
                          aktif: navigasiAktif,
                          onTap: () => onPilih(kunci),
                        ),
                      ),
                  ],
                ),
              ),
              if (desktop)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: warna.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: warna.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        spacing: 8,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppTheme.jinggaBara,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Layanan Kebersihan Kota Bandung',
                              style: tema.textTheme.labelSmall?.copyWith(
                                color: warna.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemSidebar extends StatelessWidget {
  const _ItemSidebar({
    required this.desktop,
    required this.label,
    required this.ikon,
    required this.dipilih,
    required this.aktif,
    required this.onTap,
  });

  final bool desktop;
  final String label;
  final IconData ikon;
  final bool dipilih;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = Theme.of(context).colorScheme;

    return Semantics(
      selected: dipilih,
      child: Tooltip(
        message: label,
        child: TextButton(
          onPressed: aktif ? onTap : null,
          style: TextButton.styleFrom(
            alignment: desktop ? Alignment.centerLeft : Alignment.center,
            minimumSize: const Size(48, 46),
            padding: EdgeInsets.symmetric(horizontal: desktop ? 12 : 4),
            backgroundColor: dipilih ? warna.primaryContainer : null,
            foregroundColor: dipilih
                ? warna.primary
                : warna.onSurfaceVariant,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: desktop
              ? Row(
                  children: [
                    Icon(ikon, size: 20),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: dipilih
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              : Icon(ikon, size: 22),
        ),
      ),
    );
  }
}

class _HeaderDesktop extends StatelessWidget {
  const _HeaderDesktop({
    required this.peran,
    required this.judulMenu,
    required this.bisaKembali,
    required this.navigasiAktif,
    required this.onKembali,
    required this.onPengaturan,
    required this.onKeluar,
  });

  final PeranAkun peran;
  final String judulMenu;
  final bool bisaKembali;
  final bool navigasiAktif;
  final VoidCallback onKembali;
  final VoidCallback onPengaturan;
  final VoidCallback onKeluar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final warna = tema.colorScheme;

    return Material(
      color: warna.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: warna.outlineVariant)),
        ),
        child: SizedBox(
          height: 62,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                if (bisaKembali) ...[
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: navigasiAktif ? onKembali : null,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    judulMenu,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.titleMedium?.copyWith(
                      color: warna.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                LabelGlow(peran.label, icon: Icons.person_outline),
                const SizedBox(width: 8),
                IconButton(
                  key: const ValueKey('buka-pengaturan'),
                  tooltip: 'Pengaturan',
                  onPressed: navigasiAktif ? onPengaturan : null,
                  icon: const Icon(Icons.settings_outlined),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: navigasiAktif ? onKeluar : null,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LabelGlow extends StatelessWidget {
  const LabelGlow(this.label, {super.key, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    final (latar, teks, batas, simbol) = switch (label.toLowerCase()) {
      'diterima' || 'valid' || 'selesai' || 'tersedia' || 'tersimpan' => (
        gelap ? const Color(0xFF173D2E) : const Color(0xFFE6F6EE),
        gelap ? const Color(0xFF9EE8C3) : const Color(0xFF125A3B),
        gelap ? const Color(0xFF28634B) : const Color(0xFFBBE7D2),
        Icons.check_circle_outline,
      ),
      'baru' || 'menunggu verifikasi' => (
        skema.primaryContainer,
        skema.onPrimaryContainer,
        skema.primary.withValues(alpha: 0.22),
        Icons.hourglass_top,
      ),
      'diproses' || 'dikerjakan' || 'terjadwal' => (
        gelap ? const Color(0xFF1C3559) : const Color(0xFFE8F1FE),
        gelap ? const Color(0xFFB8D8FF) : const Color(0xFF144687),
        gelap ? const Color(0xFF2D5182) : const Color(0xFFC2DAFC),
        Icons.schedule,
      ),
      'menunggu klarifikasi' ||
      'klarifikasi masuk' ||
      'belum dibaca' ||
      'belum dapat dipastikan' => (
        gelap ? const Color(0xFF4D2912) : AppTheme.jinggaLembut,
        gelap ? const Color(0xFFFFCBA8) : AppTheme.jinggaTeks,
        gelap ? const Color(0xFF7D431E) : const Color(0xFFFFCEB0),
        Icons.info_outline,
      ),
      'ditolak' || 'dibatalkan' || 'tidak valid' || 'bentrok' => (
        skema.errorContainer,
        skema.onErrorContainer,
        skema.error.withValues(alpha: 0.28),
        Icons.cancel_outlined,
      ),
      _ => (
        skema.surfaceContainerHigh,
        skema.onSurfaceVariant,
        skema.outlineVariant,
        Icons.circle_outlined,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: batas),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon ?? simbol, size: 13.5, color: teks),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: teks,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class JudulHalamanWarga extends StatelessWidget {
  const JudulHalamanWarga({
    super.key,
    required this.judul,
    this.deskripsi,
    this.aksi,
  });

  final String judul;
  final String? deskripsi;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ponsel = MediaQuery.sizeOf(context).width < 760;

    final teks = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(
            judul,
            style: ponsel
                ? tema.textTheme.headlineSmall
                : tema.textTheme.headlineMedium,
          ),
        ),
        if (deskripsi != null)
          Text(
            deskripsi!,
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );

    if (aksi == null) {
      return Padding(padding: const EdgeInsets.only(bottom: 18), child: teks);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LayoutBuilder(
        builder: (context, batas) {
          if (batas.maxWidth >= 600) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Expanded(child: teks),
                aksi!,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              teks,
              Align(alignment: Alignment.centerLeft, child: aksi!),
            ],
          );
        },
      ),
    );
  }
}

class KontenWarga extends StatelessWidget {
  const KontenWarga({
    super.key,
    required this.children,
    this.maxLebar = 1180,
    this.controller,
  });

  final List<Widget> children;
  final double maxLebar;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, batas) {
      final lebar = batas.maxWidth;
      final tepi = lebar < 540
          ? 16.0
          : lebar < 900
          ? 24.0
          : 32.0;

      final samping = math.max(tepi, (lebar - maxLebar) / 2 + tepi);

      return ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(samping, tepi, samping, 32),
        children: children,
      );
    },
  );
}

class PanelGlow extends StatelessWidget {
  const PanelGlow({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

class KisiGlow extends StatelessWidget {
  const KisiGlow({
    super.key,
    required this.children,
    this.lebarMinimum = 220,
    this.kolomMaksimal = 3,
    this.jarak = 12,
  });

  final List<Widget> children;
  final double lebarMinimum;
  final int kolomMaksimal;
  final double jarak;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, batas) {
      final kolom = ((batas.maxWidth + jarak) / (lebarMinimum + jarak))
          .floor()
          .clamp(1, kolomMaksimal)
          .toInt();

      final lebar = (batas.maxWidth - (kolom - 1) * jarak) / kolom;

      return Wrap(
        spacing: jarak,
        runSpacing: jarak,
        children: [
          for (final anak in children) SizedBox(width: lebar, child: anak),
        ],
      );
    },
  );
}

class KeadaanGlow extends StatelessWidget {
  const KeadaanGlow({
    super.key,
    required this.judul,
    required this.pesan,
    required this.icon,
    this.aksi,
  });

  final String judul;
  final String pesan;
  final IconData icon;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return PanelGlow(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: skema.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: skema.primary),
          ),
          Text(judul, style: tema.textTheme.titleMedium),
          Text(pesan, style: tema.textTheme.bodySmall),
          if (aksi != null) Padding(padding: const EdgeInsets.only(top: 4), child: aksi!),
        ],
      ),
    );
  }
}

/// Kartu angka ringkasan bersama untuk Beranda Warga, Admin, dan Petugas.
class KartuRingkasanGlow extends StatelessWidget {
  const KartuRingkasanGlow({
    super.key,
    required this.label,
    required this.angka,
    required this.icon,
    this.onTap,
    this.aksenJingga = false,
  });

  final String label;
  final int angka;
  final IconData icon;
  final VoidCallback? onTap;
  final bool aksenJingga;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final sorot = aksenJingga && angka > 0;
    final latarIkon = sorot
        ? (gelap ? const Color(0xFF4D2912) : AppTheme.jinggaLembut)
        : skema.primaryContainer;
    final warnaIkon = sorot
        ? (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks)
        : skema.primary;

    final isi = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: latarIkon,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: warnaIkon),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                '$angka',
                style: tema.textTheme.headlineSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );

    return Card(
      child: onTap == null ? isi : InkWell(onTap: onTap, child: isi),
    );
  }
}

String tanggalWarga(DateTime tanggal) =>
    '${tanggal.day.toString().padLeft(2, '0')}/'
    '${tanggal.month.toString().padLeft(2, '0')}/'
    '${tanggal.year}';

String waktuWibWarga(DateTime utc) {
  final wib = utc.toUtc().add(const Duration(hours: 7));

  return '${tanggalWarga(wib)} '
      '${wib.hour.toString().padLeft(2, '0')}:'
      '${wib.minute.toString().padLeft(2, '0')} WIB';
}
