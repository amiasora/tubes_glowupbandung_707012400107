import 'ketersediaan_petugas.dart';

class JadwalPengangkutan {
  const JadwalPengangkutan({
    required this.id,
    required this.mulaiUtc,
    required this.selesaiUtc,
    required this.status,
  });

  factory JadwalPengangkutan.fromMap(Map<String, Object?> row) =>
      JadwalPengangkutan(
        id: row['id_jadwal'] as int,
        mulaiUtc: DateTime.parse(row['mulai_at_utc'] as String),
        selesaiUtc: DateTime.parse(row['estimasi_selesai_at_utc'] as String),
        status: row['status_jadwal'] as String,
      );

  final int id;
  final DateTime mulaiUtc;
  final DateTime selesaiUtc;
  final String status;
}

class PenugasanPetugas {
  const PenugasanPetugas({
    required this.jadwal,
    required this.kodeLaporan,
    required this.peranTugas,
    required this.kecamatan,
    required this.lokasi,
    required this.deskripsi,
    required this.latitude,
    required this.longitude,
    required this.catatan,
    required this.belumDibaca,
  });

  factory PenugasanPetugas.fromMap(Map<String, Object?> row) =>
      PenugasanPetugas(
        jadwal: JadwalPengangkutan.fromMap(row),
        kodeLaporan: row['kode_laporan'] as String,
        peranTugas: row['peran_tugas'] as String,
        kecamatan: row['kecamatan'] as String,
        lokasi: row['deskripsi_lokasi'] as String,
        deskripsi: row['deskripsi_laporan'] as String,
        latitude: (row['latitude'] as num).toDouble(),
        longitude: (row['longitude'] as num).toDouble(),
        catatan: row['catatan'] as String,
        belumDibaca: row['belum_dibaca'] == 1,
      );

  final JadwalPengangkutan jadwal;
  final String kodeLaporan;
  final String peranTugas;
  final String kecamatan;
  final String lokasi;
  final String deskripsi;
  final double latitude;
  final double longitude;
  final String catatan;
  final bool belumDibaca;
}

class GalatJadwal implements Exception {
  const GalatJadwal(this.pesan);
  final String pesan;
}

enum PeranOperasionalPetugas {
  driver('Driver'),
  petugasAngkut('Petugas Angkut');

  const PeranOperasionalPetugas(this.label);
  final String label;

  static PeranOperasionalPetugas? dariDatabase(Object? nilai) {
    if (nilai is! String) return null;
    final bersih = nilai.trim();
    if (bersih.isEmpty) return null;
    for (final item in values) {
      if (item.label == bersih) return item;
    }
    return null;
  }
}

class PetugasOperasional {
  const PetugasOperasional({
    required this.idPetugas,
    required this.kodePegawai,
    required this.nama,
    required this.peranOperasional,
  });

  final int idPetugas;
  final String kodePegawai;
  final String nama;
  final PeranOperasionalPetugas? peranOperasional;

  String get labelPeran => peranOperasional?.label ?? 'Belum diatur';
}

enum StatusKandidatPetugas {
  tersedia('Tersedia'),
  tersediaSebagian('Tersedia sebagian'),
  belumMengisiSlot('Belum mengisi slot'),
  bentrok('Bentrok jadwal');

  const StatusKandidatPetugas(this.label);
  final String label;
}

class BentrokPenugasan {
  const BentrokPenugasan({
    required this.idJadwal,
    required this.kodeLaporan,
    required this.mulaiUtc,
    required this.selesaiUtc,
    required this.status,
  });

  final int idJadwal;
  final String kodeLaporan;
  final DateTime mulaiUtc;
  final DateTime selesaiUtc;
  final String status;
}

class KandidatPetugasJadwal {
  const KandidatPetugasJadwal({
    required this.idPetugas,
    required this.kodePegawai,
    required this.nama,
    required this.peranOperasional,
    required this.status,
    required this.slotHariIni,
    required this.slotKurang,
    required this.totalSlotMingguan,
    required this.bentrok,
  });

  final int idPetugas;
  final String kodePegawai;
  final String nama;

  /// Peran operasional (`Driver` / `Petugas Angkut`) pada data master petugas.
  /// Bernilai `null` bila peran operasional petugas belum diatur oleh Admin.
  final PeranOperasionalPetugas? peranOperasional;

  final StatusKandidatPetugas status;
  final List<SlotKetersediaan> slotHariIni;
  final List<int> slotKurang;
  final int totalSlotMingguan;
  final List<BentrokPenugasan> bentrok;

  String get labelPeranOperasional => peranOperasional?.label ?? 'Belum diatur';

  bool get peranBelumDiatur => peranOperasional == null;

  bool get bisaDipilih =>
      peranOperasional != null && status == StatusKandidatPetugas.tersedia;
}

class HasilKandidatJadwal {
  const HasilKandidatJadwal({
    required this.kebutuhan,
    required this.skemaPeranOperasionalTersedia,
    required this.kandidat,
  });

  final KebutuhanSlotWib kebutuhan;
  final bool skemaPeranOperasionalTersedia;
  final List<KandidatPetugasJadwal> kandidat;

  List<KandidatPetugasJadwal> get daftarDriver => kandidat
      .where((k) => k.peranOperasional == PeranOperasionalPetugas.driver)
      .toList(growable: false);

  List<KandidatPetugasJadwal> get daftarPetugasAngkut => kandidat
      .where(
        (k) => k.peranOperasional == PeranOperasionalPetugas.petugasAngkut,
      )
      .toList(growable: false);

  List<KandidatPetugasJadwal> get daftarBelumDiatur =>
      kandidat.where((k) => k.peranBelumDiatur).toList(growable: false);
}

class AnggotaJadwalAdmin {
  const AnggotaJadwalAdmin({
    required this.idPetugas,
    required this.kodePegawai,
    required this.nama,
    required this.peranTugas,
    this.peranOperasional,
  });

  final int idPetugas;
  final String kodePegawai;
  final String nama;
  final String peranTugas;
  final PeranOperasionalPetugas? peranOperasional;

  String get labelPeranOperasional => peranOperasional?.label ?? 'Belum diatur';
}

class DetailJadwalAktifAdmin {
  const DetailJadwalAktifAdmin({
    required this.jadwal,
    required this.catatan,
    required this.tim,
  });

  final JadwalPengangkutan jadwal;
  final String catatan;
  final List<AnggotaJadwalAdmin> tim;

  int? get idKoordinator {
    for (final anggota in tim) {
      if (anggota.peranTugas == 'Koordinator') return anggota.idPetugas;
    }
    return null;
  }
}