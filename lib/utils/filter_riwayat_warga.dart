import '../models/laporan_sampah.dart';

/// Utilitas murni untuk validasi dan penyaringan Riwayat Laporan Warga
/// berdasarkan status dan tanggal laporan dibuat dalam zona waktu WIB (UTC+7).
abstract final class FilterRiwayatWarga {
  static const Duration offsetWib = Duration(hours: 7);

  /// Mengembalikan waktu saat ini dalam representasi kalender/jam WIB
  /// (disimpan sebagai komponen lokal tanpa offset OS agar independen dari
  /// zona waktu perangkat).
  static DateTime sekarangWib([DateTime? sekarangUtc]) {
    final wib = (sekarangUtc ?? DateTime.now().toUtc()).toUtc().add(offsetWib);
    return DateTime(
      wib.year,
      wib.month,
      wib.day,
      wib.hour,
      wib.minute,
      wib.second,
      wib.millisecond,
      wib.microsecond,
    );
  }

  /// Tanggal kalender hari ini dalam zona waktu WIB (00:00:00).
  static DateTime hariIniWib([DateTime? sekarangUtc]) {
    final wib = sekarangWib(sekarangUtc);
    return DateTime(wib.year, wib.month, wib.day);
  }

  /// Menormalisasi [DateTime] menjadi tanggal kalender murni (tahun, bulan, hari).
  static DateTime tanggalKalender(DateTime tanggal) =>
      DateTime(tanggal.year, tanggal.month, tanggal.day);

  /// Mengonversi stempel waktu UTC laporan menjadi tanggal kalender WIB.
  static DateTime tanggalKalenderWib(DateTime waktuUtc) {
    final wib = waktuUtc.toUtc().add(offsetWib);
    return DateTime(wib.year, wib.month, wib.day);
  }

  /// Membatasi [nilai] agar selalu berada dalam rentang [min]..[max] (inklusif)
  /// sehingga `showDatePicker` aman dipanggil meski melewati pergantian hari.
  static DateTime clampKeRentang(
    DateTime nilai, {
    required DateTime min,
    required DateTime max,
  }) {
    final t = tanggalKalender(nilai);
    final bMin = tanggalKalender(min);
    final bMax = tanggalKalender(max);
    if (t.isBefore(bMin)) return bMin;
    if (t.isAfter(bMax)) return bMax;
    return t;
  }

  /// Memvalidasi rentang tanggal (dan jam bila [validasiJam] diaktifkan) dalam WIB.
  /// Mengembalikan pesan galat ramah pengguna, atau `null` jika valid.
  static String? validasiRentangTanggal({
    DateTime? awal,
    DateTime? akhir,
    DateTime? sekarangUtc,
    bool validasiJam = false,
  }) {
    final wibSekarang = sekarangWib(sekarangUtc);
    final hariIni = DateTime(
      wibSekarang.year,
      wibSekarang.month,
      wibSekarang.day,
    );

    final awalHari = awal == null ? null : tanggalKalender(awal);
    final akhirHari = akhir == null ? null : tanggalKalender(akhir);

    if (awalHari != null && awalHari.isAfter(hariIni)) {
      return 'Tanggal awal tidak boleh melebihi hari ini (WIB).';
    }
    if (akhirHari != null && akhirHari.isAfter(hariIni)) {
      return 'Tanggal akhir tidak boleh melebihi hari ini (WIB).';
    }

    if (validasiJam) {
      if (awal != null && awal.isAfter(wibSekarang)) {
        return 'Waktu awal tidak boleh melebihi waktu saat ini (WIB).';
      }
      if (akhir != null && akhir.isAfter(wibSekarang)) {
        return 'Waktu akhir tidak boleh melebihi waktu saat ini (WIB).';
      }
      if (awal != null && akhir != null && akhir.isBefore(awal)) {
        return 'Waktu akhir harus sama atau setelah waktu awal.';
      }
      return null;
    }

    if (awalHari != null && akhirHari != null && akhirHari.isBefore(awalHari)) {
      return 'Tanggal akhir harus sama atau setelah tanggal awal.';
    }
    return null;
  }

  /// Menyaring daftar laporan berdasarkan [status] dan rentang tanggal laporan
  /// dibuat dalam WIB (inklusif sehari penuh: 00:00:00.000–23:59:59.999 WIB).
  static List<LaporanSampah> saring({
    required List<LaporanSampah> sumber,
    StatusPenanganan? status,
    DateTime? tanggalAwalWib,
    DateTime? tanggalAkhirWib,
  }) {
    final awalHari = tanggalAwalWib == null
        ? null
        : tanggalKalender(tanggalAwalWib);
    final akhirHari = tanggalAkhirWib == null
        ? null
        : tanggalKalender(tanggalAkhirWib);

    return sumber
        .where((item) {
          if (status != null && item.statusPenanganan != status) {
            return false;
          }
          if (awalHari != null || akhirHari != null) {
            final hariItemWib = tanggalKalenderWib(item.dibuatAtUtc);
            if (awalHari != null && hariItemWib.isBefore(awalHari)) {
              return false;
            }
            if (akhirHari != null && hariItemWib.isAfter(akhirHari)) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }
}
