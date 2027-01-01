import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Helper konversi dan pemformatan waktu penjadwalan antara WIB (UTC+7) dan UTC.
abstract final class KonversiWaktuJadwal {
  static const Duration offsetWib = Duration(hours: 7);

  static const List<String> _namaHari = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  /// Mengonversi tanggal & jam WIB menjadi [DateTime] UTC.
  static DateTime wibKeUtc(DateTime tanggalWib, TimeOfDay jamWib) =>
      DateTime.utc(
        tanggalWib.year,
        tanggalWib.month,
        tanggalWib.day,
        jamWib.hour,
        jamWib.minute,
      ).subtract(offsetWib);

  /// Mengonversi [DateTime] UTC menjadi komponen tanggal/jam WIB (tanpa offset OS).
  static DateTime utcKeWib(DateTime utc) {
    final wib = utc.toUtc().add(offsetWib);
    return DateTime(
      wib.year,
      wib.month,
      wib.day,
      wib.hour,
      wib.minute,
      wib.second,
    );
  }

  /// Tanggal hari ini (00:00) dalam zona waktu WIB.
  static DateTime hariIniWib([DateTime? sekarangUtc]) {
    final wib = utcKeWib(sekarangUtc ?? DateTime.now().toUtc());
    return DateTime(wib.year, wib.month, wib.day);
  }

  /// Format ISO-8601 UTC bersih tanpa milidetik (`YYYY-MM-DDTHH:mm:ssZ`).
  static String isoUtc(DateTime utc) {
    final u = utc.toUtc();
    String d2(int v) => v.toString().padLeft(2, '0');
    final y = u.year.toString().padLeft(4, '0');
    return '$y-${d2(u.month)}-${d2(u.day)}T${d2(u.hour)}:${d2(u.minute)}:${d2(u.second)}Z';
  }

  static String namaHariWib(DateTime tanggalWib) =>
      _namaHari[tanggalWib.weekday - 1];

  static String formatTanggal(DateTime tanggal) =>
      '${tanggal.day.toString().padLeft(2, '0')}/'
      '${tanggal.month.toString().padLeft(2, '0')}/'
      '${tanggal.year}';

  static String formatJam(TimeOfDay jam) =>
      '${jam.hour.toString().padLeft(2, '0')}.${jam.minute.toString().padLeft(2, '0')}';

  /// Contoh: `Kamis, 24/12/2026 · 09.29 WIB`
  static String formatWaktuWib(DateTime utc) {
    final wib = utcKeWib(utc);
    final jam = formatJam(TimeOfDay(hour: wib.hour, minute: wib.minute));
    return '${namaHariWib(wib)}, ${formatTanggal(wib)} · $jam WIB';
  }

  /// Contoh: `Kamis, 24/12/2026 · 09.00–11.00 WIB`
  static String formatRentangWib(DateTime mulaiUtc, DateTime selesaiUtc) {
    final mulai = utcKeWib(mulaiUtc);
    final selesai = utcKeWib(selesaiUtc);
    final jamMulai = formatJam(TimeOfDay(hour: mulai.hour, minute: mulai.minute));
    final jamSelesai = formatJam(
      TimeOfDay(hour: selesai.hour, minute: selesai.minute),
    );
    final samaHari =
        mulai.year == selesai.year &&
        mulai.month == selesai.month &&
        mulai.day == selesai.day;
    if (samaHari) {
      return '${namaHariWib(mulai)}, ${formatTanggal(mulai)} · '
          '$jamMulai–$jamSelesai WIB';
    }
    return '${namaHariWib(mulai)}, ${formatTanggal(mulai)} $jamMulai – '
        '${namaHariWib(selesai)}, ${formatTanggal(selesai)} $jamSelesai WIB';
  }
}

/// Normalisasi kode dan label peran operasional Petugas untuk kontrak API 6B.1/6B.2.
abstract final class PeranOperasionalApi {
  static const String kodeDriver = 'driver';
  static const String kodePetugasAngkut = 'petugas_angkut';

  static String? normalisasiKode(String? mentah) {
    final bersih = mentah?.trim().toLowerCase() ?? '';
    if (bersih.isEmpty) return null;
    if (bersih == kodeDriver || bersih == 'supir') return kodeDriver;
    if (bersih == kodePetugasAngkut ||
        bersih == 'petugas angkut' ||
        bersih == 'angkut') {
      return kodePetugasAngkut;
    }
    return null;
  }

  /// Label untuk kartu kandidat petugas pada form Buat Jadwal.
  static String labelUntukKandidat(String? kode, String? labelServer) {
    final label = labelServer?.trim() ?? '';
    if (label.isNotEmpty) return label;
    return switch (normalisasiKode(kode)) {
      kodeDriver => 'Driver',
      kodePetugasAngkut => 'Petugas Angkut',
      _ => 'Belum tercatat',
    };
  }

  /// Label peran operasional untuk anggota di Detail Jadwal (null jika tidak tersedia
  /// pada jadwal lama agar UI tidak mengasumsikan peran seseorang).
  static String? labelUntukAnggotaJikaTersedia(
    String? kode,
    String? labelServer,
  ) {
    final normal = normalisasiKode(kode);
    if (normal == kodeDriver) return 'Driver';
    if (normal == kodePetugasAngkut) return 'Petugas Angkut';
    final label = labelServer?.trim() ?? '';
    if (label.isEmpty) return null;
    final lower = label.toLowerCase();
    if (lower == 'belum tercatat' || lower == 'belum_tercatat') return null;
    return label;
  }
}

class PetugasKandidatApi {
  const PetugasKandidatApi({
    required this.userId,
    required this.nama,
    this.email,
    this.kodePegawai,
    this.peranOperasional,
    this.peranOperasionalLabel,
    required this.tersedia,
    this.tersediaUntukJadwal,
    this.statusKetersediaan,
    this.alasanTidakTersedia,
    this.konflikJadwal = const <String>[],
    this.slotHariIni = const <String>[],
  });

  final int userId;
  final String nama;
  final String? email;
  final String? kodePegawai;
  final String? peranOperasional;
  final String? peranOperasionalLabel;
  final bool tersedia;
  final bool? tersediaUntukJadwal;
  final String? statusKetersediaan;
  final String? alasanTidakTersedia;
  final List<String> konflikJadwal;
  final List<String> slotHariIni;

  String? get kodePeranNormal =>
      PeranOperasionalApi.normalisasiKode(peranOperasional) ??
      PeranOperasionalApi.normalisasiKode(peranOperasionalLabel);

  bool get adalahDriver => kodePeranNormal == PeranOperasionalApi.kodeDriver;

  bool get adalahPetugasAngkut =>
      kodePeranNormal == PeranOperasionalApi.kodePetugasAngkut;

  bool get punyaPeranValid => adalahDriver || adalahPetugasAngkut;

  String get labelPeranOperasional => PeranOperasionalApi.labelUntukKandidat(
    peranOperasional,
    peranOperasionalLabel,
  );

  /// Kandidat hanya dapat dipilih bila tersedia pada slot, memenuhi
  /// `tersedia_untuk_jadwal` (jika dikirim server), dan peran operasionalnya tercatat.
  bool get dapatDipilih =>
      (tersediaUntukJadwal ?? tersedia) && tersedia && punyaPeranValid;

  String get ringkasanAlasan {
    final alasan = alasanTidakTersedia?.trim() ?? '';
    if (alasan.isNotEmpty) return _formatAlasan(alasan);
    if (konflikJadwal.isNotEmpty) return konflikJadwal.join('; ');
    if (!punyaPeranValid) {
      return 'Peran operasional belum tercatat sehingga belum dapat dijadwalkan.';
    }
    final status = statusKetersediaan?.trim() ?? '';
    final statusLower = status.toLowerCase();
    if (!dapatDipilih &&
        status.isNotEmpty &&
        statusLower != 'tersedia' &&
        statusLower != 'available') {
      return _formatAlasan(status);
    }
    return dapatDipilih
        ? 'Tersedia pada slot ini.'
        : 'Tidak tersedia atau bentrok dengan jadwal lain pada slot ini.';
  }

  static String _formatAlasan(String mentah) {
    return switch (mentah.toLowerCase()) {
      'tidak_tersedia' => 'Tidak tersedia pada slot ini (tidak_tersedia).',
      'peran_operasional_belum_tercatat' || 'belum_tercatat' =>
        'Peran operasional belum tercatat ($mentah).',
      'bentrok_jadwal' || 'schedule_conflict' =>
        'Bentrok dengan jadwal lain pada slot ini ($mentah).',
      'nonaktif' || 'inactive' => 'Akun petugas sedang nonaktif ($mentah).',
      _ => mentah,
    };
  }
}

class AnggotaJadwalApi {
  const AnggotaJadwalApi({
    required this.userId,
    required this.nama,
    this.email,
    this.kodePegawai,
    this.peranOperasional,
    this.peranOperasionalLabel,
    required this.peranTugas,
    required this.isKoordinator,
  });

  final int userId;
  final String nama;
  final String? email;
  final String? kodePegawai;
  final String? peranOperasional;
  final String? peranOperasionalLabel;
  final String peranTugas;
  final bool isKoordinator;

  String? get labelPeranOperasionalTampil =>
      PeranOperasionalApi.labelUntukAnggotaJikaTersedia(
        peranOperasional,
        peranOperasionalLabel,
      );
}

class JadwalAdminApi {
  const JadwalAdminApi({
    required this.id,
    this.laporanId,
    required this.kodeLaporan,
    this.statusLaporan,
    required this.status,
    required this.mulaiUtc,
    required this.selesaiUtc,
    this.catatan = '',
    this.koordinatorUserId,
    this.namaKoordinator,
    this.anggota = const <AnggotaJadwalApi>[],
    this.jumlahAnggota,
    this.kecamatan,
    this.alamat,
    this.patokan,
    this.latitude,
    this.longitude,
    this.dibuatAtUtc,
    this.namaAdmin,
    this.buktiAfter,
    this.riwayatFotoAfter = const <BuktiAfterPenugasanApi>[],
    this.fotoAfterPerluVerifikasi = false,
    this.selesaiPadaUtc,
  });

  final int id;
  final int? laporanId;
  final String kodeLaporan;
  final String? statusLaporan;
  final String status;
  final DateTime mulaiUtc;
  final DateTime selesaiUtc;
  final String catatan;
  final int? koordinatorUserId;
  final String? namaKoordinator;
  final List<AnggotaJadwalApi> anggota;
  final int? jumlahAnggota;
  final String? kecamatan;
  final String? alamat;
  final String? patokan;
  final double? latitude;
  final double? longitude;
  final DateTime? dibuatAtUtc;
  final String? namaAdmin;
  final BuktiAfterPenugasanApi? buktiAfter;
  final List<BuktiAfterPenugasanApi> riwayatFotoAfter;
  final bool fotoAfterPerluVerifikasi;
  final DateTime? selesaiPadaUtc;

  bool get statusSelesai => status.trim().toLowerCase() == 'selesai';

  JadwalAdminApi copyWithBuktiAfter({
    BuktiAfterPenugasanApi? buktiAfter,
    List<BuktiAfterPenugasanApi>? riwayatFotoAfter,
    bool? fotoAfterPerluVerifikasi,
    DateTime? selesaiPadaUtc,
    String? status,
    String? statusLaporan,
  }) {
    return JadwalAdminApi(
      id: id,
      laporanId: laporanId,
      kodeLaporan: kodeLaporan,
      statusLaporan: statusLaporan ?? this.statusLaporan,
      status: status ?? this.status,
      mulaiUtc: mulaiUtc,
      selesaiUtc: selesaiUtc,
      catatan: catatan,
      koordinatorUserId: koordinatorUserId,
      namaKoordinator: namaKoordinator,
      anggota: anggota,
      jumlahAnggota: jumlahAnggota,
      kecamatan: kecamatan,
      alamat: alamat,
      patokan: patokan,
      latitude: latitude,
      longitude: longitude,
      dibuatAtUtc: dibuatAtUtc,
      namaAdmin: namaAdmin,
      buktiAfter: buktiAfter ?? this.buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter ?? this.riwayatFotoAfter,
      fotoAfterPerluVerifikasi:
          fotoAfterPerluVerifikasi ?? this.fotoAfterPerluVerifikasi,
      selesaiPadaUtc: selesaiPadaUtc ?? this.selesaiPadaUtc,
    );
  }

  String get rentangWaktuWib =>
      KonversiWaktuJadwal.formatRentangWib(mulaiUtc, selesaiUtc);

  String get labelKoordinator {
    if (namaKoordinator != null && namaKoordinator!.trim().isNotEmpty) {
      return namaKoordinator!.trim();
    }
    for (final item in anggota) {
      if (item.isKoordinator) return item.nama;
    }
    return '-';
  }

  int? get jumlahAnggotaTampil =>
      anggota.isNotEmpty ? anggota.length : jumlahAnggota;

  String get ringkasanTim {
    final jumlah = jumlahAnggotaTampil;
    if (jumlah != null && jumlah > 0) {
      return 'Koordinator: $labelKoordinator · $jumlah anggota tim';
    }
    return 'Koordinator: $labelKoordinator';
  }

  bool get punyaKoordinat => latitude != null && longitude != null;
}

/// Foto bukti awal laporan pada detail penugasan Petugas (diunduh via Bearer token).
class FotoPenugasanApi {
  const FotoPenugasanApi({
    required this.slot,
    required this.namaBerkas,
    this.url,
    this.bytes,
    this.gagalUnduh = false,
  });

  final int slot;
  final String namaBerkas;
  final String? url;
  final Uint8List? bytes;
  final bool gagalUnduh;
}

/// Bukti foto after dan metadata penyelesaian jadwal dari server (Tahap 7B/7C + Tinjauan Admin).
class BuktiAfterPenugasanApi {
  const BuktiAfterPenugasanApi({
    this.id,
    this.url,
    this.bytes,
    this.gagalUnduh = false,
    this.pesanGagalUnduh,
    this.statusValidasi,
    this.latitude,
    this.longitude,
    this.akurasiMeter,
    this.jarakMeter,
    this.waktuPengambilanUtc,
    this.selesaiPadaUtc,
    this.ditinjauPadaUtc,
    this.catatanPenyelesaian,
    this.catatanAdmin,
    this.namaAdminPeninjau,
    this.namaPengunggah,
    this.aktif,
  });

  final int? id;
  final String? url;
  final Uint8List? bytes;
  final bool gagalUnduh;
  final String? pesanGagalUnduh;
  final String? statusValidasi;
  final double? latitude;
  final double? longitude;
  final double? akurasiMeter;
  final double? jarakMeter;
  final DateTime? waktuPengambilanUtc;
  final DateTime? selesaiPadaUtc;
  final DateTime? ditinjauPadaUtc;
  final String? catatanPenyelesaian;
  final String? catatanAdmin;
  final String? namaAdminPeninjau;
  final String? namaPengunggah;
  final bool? aktif;

  String get _statusNormal =>
      (statusValidasi?.trim().toLowerCase() ?? '').replaceAll('_', ' ');

  bool get isValid => _statusNormal == 'valid';

  bool get isDisetujuiAdmin => _statusNormal == 'disetujui admin';

  bool get isFinalDisetujui => isValid || isDisetujuiAdmin;

  bool get isPerluVerifikasiLokasi => _statusNormal == 'perlu verifikasi lokasi';

  bool get isDimintaFotoUlang => _statusNormal == 'diminta foto ulang';

  String get labelStatusValidasi {
    if (isValid) return 'VALID';
    if (isDisetujuiAdmin) return 'Disetujui Admin';
    if (isPerluVerifikasiLokasi) return 'Perlu Verifikasi Lokasi';
    if (isDimintaFotoUlang) return 'Diminta Foto Ulang';
    return statusValidasi?.trim() ?? '';
  }
}

/// Penugasan Petugas mode API (`GET /api/petugas/penugasan` dan detailnya).
class PenugasanPetugasApi {
  const PenugasanPetugasApi({
    required this.jadwal,
    this.peranSaya,
    this.peranOperasionalSaya,
    this.peranOperasionalSayaLabel,
    this.kategori,
    this.deskripsiLaporan,
    this.jenisSampah = const <String>[],
    this.fotoAwal = const <FotoPenugasanApi>[],
    this.buktiAfter,
    this.riwayatFotoAfter = const <BuktiAfterPenugasanApi>[],
    this.mulaiPenangananPadaUtc,
    this.selesaiPadaUtc,
  });

  final JadwalAdminApi jadwal;
  final String? peranSaya;
  final String? peranOperasionalSaya;
  final String? peranOperasionalSayaLabel;
  final String? kategori;
  final String? deskripsiLaporan;
  final List<String> jenisSampah;
  final List<FotoPenugasanApi> fotoAwal;
  final BuktiAfterPenugasanApi? buktiAfter;
  final List<BuktiAfterPenugasanApi> riwayatFotoAfter;
  final DateTime? mulaiPenangananPadaUtc;
  final DateTime? selesaiPadaUtc;

  String get _statusNormal => jadwal.status.trim().toLowerCase();

  bool get statusDijadwalkan =>
      _statusNormal == 'dijadwalkan' || _statusNormal == 'terjadwal';

  bool get statusSedangDitangani =>
      _statusNormal == 'sedang ditangani' ||
      _statusNormal == 'sedang_ditangani' ||
      _statusNormal == 'dikerjakan';

  bool get statusSelesai => _statusNormal == 'selesai';

  bool get menungguTinjauanAdmin =>
      !statusSelesai && (buktiAfter?.isPerluVerifikasiLokasi == true);

  bool get dimintaFotoUlang =>
      !statusSelesai && (buktiAfter?.isDimintaFotoUlang == true);

  bool get sayaKoordinator {
    final p = peranSaya?.trim().toLowerCase() ?? '';
    return p == 'koordinator';
  }

  bool get bolehMulaiPenanganan => sayaKoordinator && statusDijadwalkan;

  /// Koordinator boleh mengambil dan mengirim bukti foto after selama jadwal
  /// `Sedang ditangani` dan tidak sedang menunggu tinjauan Admin (termasuk
  /// terbuka kembali ketika Admin meminta foto ulang).
  bool get bolehSelesaikanPenanganan =>
      sayaKoordinator && statusSedangDitangani && !menungguTinjauanAdmin;

  /// Peran dalam jadwal (`Koordinator` atau `Anggota`).
  String get labelPeranSaya {
    if (sayaKoordinator) return 'Koordinator';
    final p = peranSaya?.trim() ?? '';
    if (p.isEmpty) return 'Anggota';
    if (p.toLowerCase() == 'anggota') return 'Anggota';
    return p;
  }

  /// Peran operasional (`Driver` / `Petugas Angkut`) bila tersedia di respons.
  /// Mengembalikan `null` untuk jadwal lama agar tidak mengasumsikan peran seseorang.
  String? get labelPeranOperasionalSaya =>
      PeranOperasionalApi.labelUntukAnggotaJikaTersedia(
        peranOperasionalSaya,
        peranOperasionalSayaLabel,
      );

  /// Ringkasan terpisah antara peran operasional dan peran dalam jadwal,
  /// contoh: `Petugas Angkut · Koordinator`, `Driver · Anggota`, atau `Anggota`.
  String get ringkasanPeranSaya {
    final op = labelPeranOperasionalSaya;
    if (op != null && op.isNotEmpty) {
      return '$op · $labelPeranSaya';
    }
    return labelPeranSaya;
  }
}
