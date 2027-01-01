import '../db/database_helper.dart';
import 'layanan_pemeriksaan_lokasi_foto.dart';

enum PeranAkun {
  warga('Warga'),
  admin('Admin'),
  petugas('Petugas');

  const PeranAkun(this.label);
  final String label;

  static PeranAkun? dariServer(Object? nilai) {
    final teks = nilai?.toString().trim().toLowerCase();
    return switch (teks) {
      'warga' => PeranAkun.warga,
      'admin' => PeranAkun.admin,
      'petugas' => PeranAkun.petugas,
      _ => null,
    };
  }
}

class AkunAktif {
  const AkunAktif._({
    required this.id,
    required this.nama,
    required this.peran,
    this.email,
    this.token,
  });

  factory AkunAktif.dariApi({
    required int id,
    required String nama,
    required String email,
    required PeranAkun peran,
    required String token,
  }) => AkunAktif._(
    id: id,
    nama: nama,
    email: email,
    peran: peran,
    token: token,
  );

  final int id;
  final String nama;
  final PeranAkun peran;
  final String? email;
  final String? token;

  bool get modeApi => token != null && token!.isNotEmpty;

  @override
  String toString() =>
      'AkunAktif(id: $id, nama: $nama, peran: ${peran.name}, modeApi: $modeApi)';
}

class SesiAkun {
  SesiAkun._();

  // Kredensial contoh terbuka untuk praktikum dalam satu browser.
  static const kataSandiDemo = 'GlowUpDemo8!';
  static const daftarDemo = <String, ({PeranAkun peran, int id, String label})>{
    'warga@glowup.test': (
      peran: PeranAkun.warga,
      id: 1,
      label: 'Warga · Annisa',
    ),
    'warga2@glowup.test': (
      peran: PeranAkun.warga,
      id: 2,
      label: 'Warga · Akun uji',
    ),
    'admin@glowup.test': (peran: PeranAkun.admin, id: 1, label: 'Admin'),
    'petugas@glowup.test': (
      peran: PeranAkun.petugas,
      id: 1,
      label: 'Petugas A',
    ),
    'petugas2@glowup.test': (
      peran: PeranAkun.petugas,
      id: 2,
      label: 'Petugas B',
    ),
  };

  static AkunAktif? _aktif;
  static AkunAktif? get aktif => _aktif;

  static Future<AkunAktif?> periksaKredensial({
    required String email,
    required String kataSandi,
  }) async {
    final akun = daftarDemo[email.trim().toLowerCase()];
    if (akun == null || kataSandi != kataSandiDemo) return null;

    final nama = await DatabaseHelper.instance.ambilNamaAkunDemo(
      peran: akun.peran.name,
      idAkun: akun.id,
    );
    if (nama == null) return null;
    return AkunAktif._(id: akun.id, nama: nama, peran: akun.peran);
  }

  static void aktifkan(AkunAktif akun) => _aktif = akun;

  static void keluar() {
    _aktif = null;
    RiwayatSesiPemeriksaanLokasiFoto.bersihkan();
  }
}