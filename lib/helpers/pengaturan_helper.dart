import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/sesi_akun.dart';

class PengaturanHelper {
  PengaturanHelper._();

  static final PengaturanHelper instance = PengaturanHelper._();

  static const String kunciTemaGelap = 'tema_gelap';
  static const String kunciSesiApi = 'sesi_akun_api';

  Future<bool> muatTemaGelap() async {
    final preferensi = await SharedPreferences.getInstance();

    await preferensi.reload();

    return preferensi.getBool(kunciTemaGelap) ?? false;
  }

  Future<void> simpanTemaGelap(bool aktif) async {
    final preferensi = await SharedPreferences.getInstance();

    final berhasil = await preferensi.setBool(
      kunciTemaGelap,
      aktif,
    );

    if (!berhasil) {
      throw StateError(
        'Pilihan tema belum berhasil disimpan. Silakan coba kembali.',
      );
    }
  }

  Future<AkunAktif?> muatSesiApi() async {
    try {
      final preferensi = await SharedPreferences.getInstance();
      final mentah = preferensi.getString(kunciSesiApi);
      if (mentah == null || mentah.trim().isEmpty) return null;
      final peta = jsonDecode(mentah);
      if (peta is! Map<String, dynamic>) return null;

      final id = peta['id'];
      final nama = peta['nama']?.toString().trim() ?? '';
      final email = peta['email']?.toString().trim() ?? '';
      final token = peta['token']?.toString().trim() ?? '';
      final peran = PeranAkun.dariServer(peta['peran']);
      if (id is! int || id < 1 || nama.isEmpty || token.isEmpty || peran == null) {
        return null;
      }

      return AkunAktif.dariApi(
        id: id,
        nama: nama,
        email: email,
        peran: peran,
        token: token,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> simpanSesiApi(AkunAktif akun) async {
    if (!akun.modeApi) return;
    try {
      final preferensi = await SharedPreferences.getInstance();
      final payload = jsonEncode(<String, Object?>{
        'id': akun.id,
        'nama': akun.nama,
        'email': akun.email ?? '',
        'peran': akun.peran.name,
        'token': akun.token,
      });
      await preferensi.setString(kunciSesiApi, payload);
    } catch (_) {
      // Abaikan jika SharedPreferences belum tersedia pada lingkungan uji murni.
    }
  }

  Future<void> hapusSesiApi() async {
    try {
      final preferensi = await SharedPreferences.getInstance();
      await preferensi.remove(kunciSesiApi);
    } catch (_) {
      // Abaikan jika SharedPreferences belum tersedia pada lingkungan uji murni.
    }
  }
}