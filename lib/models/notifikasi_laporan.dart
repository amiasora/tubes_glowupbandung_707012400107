class NotifikasiLaporan {
  const NotifikasiLaporan({
    required this.idNotifikasi,
    required this.idWarga,
    required this.idLaporan,
    required this.kodeLaporan,
    required this.jenis,
    required this.judul,
    required this.ringkasan,
    required this.dibuatAtUtc,
    this.dibacaAtUtc,
  });

  final int idNotifikasi;
  final int idWarga;
  final int idLaporan;
  final String kodeLaporan;
  final String jenis;
  final String judul;
  final String ringkasan;
  final DateTime dibuatAtUtc;
  final DateTime? dibacaAtUtc;
  bool get sudahDibaca => dibacaAtUtc != null;

  factory NotifikasiLaporan.fromMap(Map<String, Object?> map) =>
      NotifikasiLaporan(
        idNotifikasi: map['id_notifikasi'] as int,
        idWarga: map['id_warga'] as int,
        idLaporan: map['id_laporan'] as int,
        kodeLaporan: map['kode_laporan'] as String,
        jenis: map['jenis'] as String,
        judul: map['judul'] as String,
        ringkasan: map['ringkasan'] as String,
        dibuatAtUtc: DateTime.parse(map['dibuat_at_utc'] as String).toUtc(),
        dibacaAtUtc: map['dibaca_at_utc'] == null
            ? null
            : DateTime.parse(map['dibaca_at_utc'] as String).toUtc(),
      );
}

/// Item notifikasi Warga pada mode API (`GET /api/warga/notifikasi`).
class NotifikasiWargaApi {
  const NotifikasiWargaApi({
    required this.id,
    required this.judul,
    required this.pesan,
    required this.dibuatAtUtc,
    this.jenis,
    this.kodeLaporan,
    this.laporanId,
    this.dibacaAtUtc,
    this.sudahDibaca = false,
  });

  final int id;
  final String judul;
  final String pesan;
  final String? jenis;
  final String? kodeLaporan;
  final int? laporanId;
  final DateTime dibuatAtUtc;
  final DateTime? dibacaAtUtc;
  final bool sudahDibaca;

  bool get bisaBukaDetail =>
      kodeLaporan != null && kodeLaporan!.trim().isNotEmpty;

  NotifikasiWargaApi copyWith({
    bool? sudahDibaca,
    DateTime? dibacaAtUtc,
    bool hapusDibacaAt = false,
  }) {
    return NotifikasiWargaApi(
      id: id,
      judul: judul,
      pesan: pesan,
      jenis: jenis,
      kodeLaporan: kodeLaporan,
      laporanId: laporanId,
      dibuatAtUtc: dibuatAtUtc,
      dibacaAtUtc: hapusDibacaAt ? null : (dibacaAtUtc ?? this.dibacaAtUtc),
      sudahDibaca: sudahDibaca ?? this.sudahDibaca,
    );
  }
}

/// Respons daftar notifikasi Warga dari server (`data` + `meta`).
class DaftarNotifikasiWargaApi {
  const DaftarNotifikasiWargaApi({
    required this.items,
    required this.total,
    required this.belumDibaca,
  });

  final List<NotifikasiWargaApi> items;
  final int total;
  final int belumDibaca;
}