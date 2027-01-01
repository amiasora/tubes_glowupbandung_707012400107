import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../pages/beranda.dart';
import '../pages/buat_laporan.dart';
import '../pages/dashboard_operasional.dart';
import '../pages/ketersediaan_petugas.dart';
import '../pages/login.dart';
import '../pages/notifikasi_warga.dart';
import '../pages/preview_redesign_gub.dart';
import '../pages/riwayat_laporan.dart';
import '../pages/route_tidak_dikenal.dart';
import '../services/sesi_akun.dart';
import '../widgets/kerangka_warga.dart';
import 'kerangka_navigasi.dart';

class AppRoutes {
  AppRoutes._();

  static const String kerangka = '/';
  static const String login = '/login';
  static const String beranda = '/beranda';
  static const String laporan = '/laporan';
  static const String profil = '/profil';
  static const String detailLaporan = '/detail-laporan';
  static const String riwayatLaporan = '/riwayat-laporan';
  static const String pengaturan = '/pengaturan';
  static const String tentangAplikasi = '/tentang-aplikasi';
  static const String buatLaporan = '/buat-laporan';
  static const String pratinjauLaporan = '/pratinjau-laporan';
  static const String notifikasi = '/notifikasi';
  static const String daftarLaporanAdmin = '/admin/laporan';
  static const String ketersediaanPetugas = '/petugas/ketersediaan';
  static const String previewRedesign = '/preview-redesign';

  static Map<String, WidgetBuilder> daftarRoute({bool? izinkanPreview}) => {
    kerangka: (_) => const KerangkaNavigasi(),
    login: (_) => const KerangkaNavigasi(),
    beranda: _untukPeran(PeranAkun.warga, (akun) => Beranda(idWarga: akun.id)),
    laporan: _untukPeran(
      PeranAkun.warga,
      (akun) => RiwayatLaporan(idWarga: akun.id),
    ),
    riwayatLaporan: _untukPeran(
      PeranAkun.warga,
      (akun) => RiwayatLaporan(idWarga: akun.id),
    ),
    buatLaporan: _untukPeran(
      PeranAkun.warga,
      (akun) => BuatLaporan(idWarga: akun.id),
    ),
    notifikasi: _untukPeran(
      PeranAkun.warga,
      (akun) => NotifikasiWarga(idWarga: akun.id),
    ),
    '/admin/jadwal': _untukPeran(
      PeranAkun.admin,
      (akun) => DashboardAdmin(akun: akun, khususJadwal: true),
    ),
    '/petugas/jadwal': _untukPeran(
      PeranAkun.petugas,
      (akun) => DashboardPetugas(akun: akun, rute: '/petugas/jadwal'),
    ),
    ketersediaanPetugas: _untukPeran(
      PeranAkun.petugas,
      (akun) => HalamanKetersediaanPetugas(akun: akun),
    ),
    '/petugas/notifikasi': _untukPeran(
      PeranAkun.petugas,
      (akun) => DashboardPetugas(akun: akun, rute: '/petugas/notifikasi'),
    ),
    if (izinkanPreview ?? kDebugMode)
      previewRedesign: (_) => const PreviewRedesignGubPage(),
  };

  static WidgetBuilder _untukPeran(
    PeranAkun peran,
    Widget Function(AkunAktif akun) buatHalaman,
  ) {
    return (_) {
      final akun = SesiAkun.aktif;
      if (akun == null) return const HalamanLogin();
      if (akun.peran != peran) return _AksesTerbatas(peran: peran);
      return buatHalaman(akun);
    };
  }

  static Route<dynamic>? bentukRoute(RouteSettings settings) {
    if (settings.name == daftarLaporanAdmin ||
        settings.name == '/admin/pemeriksaan') {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: _untukPeran(PeranAkun.admin, (akun) {
          final arg = settings.arguments;
          int? idAwal;
          String? kodeAwal;
          if (arg is int && arg > 0) {
            idAwal = arg;
          } else if (arg is String && arg.trim().isNotEmpty) {
            kodeAwal = arg.trim();
          } else if (arg is Map) {
            final rawId = arg['idLaporan'];
            final rawKode = arg['kodeLaporan'];
            if (rawId is int && rawId > 0) idAwal = rawId;
            if (rawKode is String && rawKode.trim().isNotEmpty) {
              kodeAwal = rawKode.trim();
            }
          }
          return DashboardAdmin(
            akun: akun,
            daftarLengkap: true,
            idLaporanAwal: idAwal,
            kodeLaporanAwal: kodeAwal,
          );
        }),
      );
    }
    if (settings.name != detailLaporan) return null;
    return MaterialPageRoute<Object?>(
      settings: settings,
      builder: _untukPeran(PeranAkun.warga, (akun) {
        final argumen = settings.arguments;
        int? idLaporan;
        String? kodeLaporan;
        if (argumen is Map) {
          final rawId = argumen['idLaporan'];
          final rawKode = argumen['kodeLaporan'];
          if (rawId is int && rawId > 0) idLaporan = rawId;
          if (rawKode is String && rawKode.trim().isNotEmpty) {
            kodeLaporan = rawKode.trim();
          }
        } else if (argumen is String && argumen.trim().isNotEmpty) {
          kodeLaporan = argumen.trim();
        }
        if ((idLaporan == null || idLaporan < 1) &&
            (kodeLaporan == null || kodeLaporan.isEmpty)) {
          return const RouteTidakDikenal(
            namaRoute: 'Data detail laporan tidak valid',
          );
        }

        // Pemilik dibaca dari sesi, sehingga argumen rute hanya memilih laporan.
        return DetailLaporanTersimpan(
          idLaporan: idLaporan ?? 0,
          kodeLaporan: kodeLaporan,
          idWarga: akun.id,
          namaWarga: akun.nama,
        );
      }),
    );
  }

  static Route<dynamic> routeTidakDikenal(RouteSettings settings) =>
      MaterialPageRoute<Object?>(
        settings: settings,
        builder: (_) => SesiAkun.aktif == null
            ? const HalamanLogin()
            : RouteTidakDikenal(namaRoute: settings.name),
      );
}

class _AksesTerbatas extends StatelessWidget {
  const _AksesTerbatas({required this.peran});
  final PeranAkun peran;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: KeadaanGlow(
              judul: 'Akses terbatas',
              pesan: 'Halaman ini tersedia untuk akun ${peran.label}.',
              icon: Icons.lock_outline,
              aksi: FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushNamedAndRemoveUntil<Object?>(
                      AppRoutes.kerangka,
                      (_) => false,
                    ),
                child: const Text('Kembali ke Dashboard'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}