import 'dart:convert';
import 'dart:typed_data';

import 'laporan_sampah.dart';
import 'titik_laporan.dart';

class LokasiKlarifikasi {
  const LokasiKlarifikasi({
    required this.latitude,
    required this.longitude,
    required this.kecamatan,
    this.alamatPeta,
    this.kabupatenKota,
    required this.patokan,
    required this.metode,
    required this.dikonfirmasiUtc,
  });

  factory LokasiKlarifikasi.usulan(TitikLaporan titik, String patokan) =>
      LokasiKlarifikasi(
        latitude: titik.latitude,
        longitude: titik.longitude,
        kecamatan: titik.kecamatan,
        alamatPeta: titik.alamatPeta,
        kabupatenKota: titik.kabupatenKota,
        patokan: patokan.trim(),
        metode: titik.metodeLokasi == MetodeLokasi.perangkat
            ? 'perangkat'
            : 'peta',
        dikonfirmasiUtc: titik.dikonfirmasiAtUtc.toUtc().toIso8601String(),
      );

  factory LokasiKlarifikasi.fromMap(Map<String, Object?> row) =>
      LokasiKlarifikasi(
        latitude: (row['latitude'] as num).toDouble(),
        longitude: (row['longitude'] as num).toDouble(),
        kecamatan: row['kecamatan'] as String,
        alamatPeta: (row['alamat_peta'] ?? row['alamat']) as String?,
        kabupatenKota: row['kabupaten_kota'] as String?,
        patokan: (row['deskripsi_lokasi'] ?? row['patokan'] ?? '') as String,
        metode: (row['metode_lokasi'] ?? 'peta') as String,
        dikonfirmasiUtc:
            (row['lokasi_dikonfirmasi_at_utc'] ??
                    row['waktu_konfirmasi_lokasi_utc'] ??
                    '')
                as String,
      );

  static LokasiKlarifikasi? dariJson(Object? teks) {
    if (teks == null) return null;
    if (teks is Map) {
      return LokasiKlarifikasi.fromMap(teks.cast<String, Object?>());
    }
    return LokasiKlarifikasi.fromMap(
      jsonDecode(teks as String) as Map<String, Object?>,
    );
  }

  Map<String, Object?> toMap() => {
    'latitude': latitude,
    'longitude': longitude,
    'kecamatan': kecamatan,
    'alamat_peta': alamatPeta,
    if (kabupatenKota != null) 'kabupaten_kota': kabupatenKota,
    'deskripsi_lokasi': patokan,
    'metode_lokasi': metode,
    'lokasi_dikonfirmasi_at_utc': dikonfirmasiUtc,
  };

  final double latitude;
  final double longitude;
  final String kecamatan;
  final String? alamatPeta;
  final String? kabupatenKota;
  final String patokan;
  final String metode;
  final String dikonfirmasiUtc;
}

typedef BuktiKlarifikasi = ({String nama, Uint8List bytes});

abstract final class BagianKlarifikasi {
  static const String isianAlamat = 'isian_alamat';
  static const String isianFoto = 'isian_foto';

  static const List<String> semua = <String>[isianAlamat, isianFoto];

  static String label(String kode) => switch (kode.trim().toLowerCase()) {
    isianAlamat => 'Alamat/patokan',
    isianFoto => 'Foto',
    _ => kode,
  };
}

class PerbaikanAlamatKlarifikasi {
  const PerbaikanAlamatKlarifikasi({
    this.alamatSebelumnya,
    this.patokanSebelumnya,
    this.usulanAlamat,
    this.usulanPatokan,
    this.diterapkan = false,
  });

  final String? alamatSebelumnya;
  final String? patokanSebelumnya;
  final String? usulanAlamat;
  final String? usulanPatokan;
  final bool diterapkan;

  bool get adaUsulan =>
      (usulanAlamat != null && usulanAlamat!.trim().isNotEmpty) ||
      (usulanPatokan != null && usulanPatokan!.trim().isNotEmpty);
}

class KlarifikasiLaporan {
  KlarifikasiLaporan.dariApi({
    required this.id,
    required this.idPermintaan,
    this.idTindakLanjut,
    required this.permintaan,
    required this.penjelasan,
    required this.dikirimUtc,
    this.hasilTindakLanjut,
    this.lokasiAwal,
    this.lokasiUsulan,
    this.usulanLokasiDiterapkan = false,
    List<String> bagianDiminta = const <String>[],
    this.perbaikanAlamat,
    bool? adaPerbaikanAlamat,
    this.perbaikanAlamatDiterapkan = false,
    List<BuktiKlarifikasi> foto = const <BuktiKlarifikasi>[],
  }) : bagianDiminta = List<String>.unmodifiable(bagianDiminta),
       adaPerbaikanAlamat =
           adaPerbaikanAlamat ?? (perbaikanAlamat?.adaUsulan ?? false),
       foto = List<BuktiKlarifikasi>.unmodifiable(foto);

  KlarifikasiLaporan.fromMap(
    Map<String, Object?> row,
    List<BuktiKlarifikasi> bukti,
  ) : id = row['id_klarifikasi'] as int,
      idPermintaan = row['id_verifikasi_permintaan'] as int,
      idTindakLanjut = row['id_verifikasi_tindak_lanjut'] as int?,
      permintaan = row['kebutuhan_klarifikasi'] as String,
      penjelasan = row['penjelasan'] as String,
      dikirimUtc = DateTime.parse(row['dibuat_at_utc'] as String),
      hasilTindakLanjut = row['hasil_tindak_lanjut'] as String?,
      lokasiAwal = LokasiKlarifikasi.dariJson(row['lokasi_awal']),
      lokasiUsulan = LokasiKlarifikasi.dariJson(row['lokasi_usulan']),
      usulanLokasiDiterapkan = false,
      bagianDiminta = const <String>[],
      perbaikanAlamat = null,
      adaPerbaikanAlamat = false,
      perbaikanAlamatDiterapkan = false,
      foto = List<BuktiKlarifikasi>.unmodifiable(bukti);

  final int id;
  final int idPermintaan;
  final int? idTindakLanjut;
  final String permintaan;
  final String penjelasan;
  final DateTime dikirimUtc;
  final String? hasilTindakLanjut;
  final LokasiKlarifikasi? lokasiAwal;
  final LokasiKlarifikasi? lokasiUsulan;
  final bool usulanLokasiDiterapkan;
  final List<String> bagianDiminta;
  final PerbaikanAlamatKlarifikasi? perbaikanAlamat;
  final bool adaPerbaikanAlamat;
  final bool perbaikanAlamatDiterapkan;
  final List<BuktiKlarifikasi> foto;
}

class GalatKlarifikasi implements Exception {
  const GalatKlarifikasi(this.pesan);
  final String pesan;
}