import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum SumberFoto {
  warga('Warga'),
  petugas('Petugas'),
  klarifikasi('Klarifikasi');

  const SumberFoto(this.nilaiDatabase);
  final String nilaiDatabase;
}

/// Cara foto diperoleh. Hanya kamera yang boleh memuat waktu dan lokasi jepretan.
enum AsalFoto {
  kamera('Kamera'),
  galeri('Galeri');

  const AsalFoto(this.nilaiDatabase);
  final String nilaiDatabase;

  static AsalFoto? dariDatabase(Object? nilai) {
    for (final asal in values) {
      if (asal.nilaiDatabase == nilai) return asal;
    }
    return null;
  }
}

/// Data pengambilan foto. Dipisahkan dari titik lokasi sampah pada laporan.
class MetadataPengambilan {
  const MetadataPengambilan._({
    required this.slot,
    required this.asal,
    this.diambilAtUtc,
    this.latitude,
    this.longitude,
    this.akurasiMeter,
    this.keteranganLokasi,
  });

  /// Foto kamera: waktu jepretan wajib; lokasi opsional (izin bisa ditolak).
  factory MetadataPengambilan.kamera({
    required int slot,
    required DateTime diambilAtUtc,
    double? latitude,
    double? longitude,
    double? akurasiMeter,
    String? keteranganLokasi,
  }) {
    _periksaSlot(slot);
    final adaLokasi = latitude != null && longitude != null;
    if ((latitude == null) != (longitude == null)) {
      throw const FormatException('Koordinat pengambilan tidak lengkap.');
    }
    if (adaLokasi) {
      if (!latitude.isFinite || latitude.abs() > 90) {
        throw const FormatException('Latitude pengambilan tidak valid.');
      }
      if (!longitude.isFinite || longitude.abs() > 180) {
        throw const FormatException('Longitude pengambilan tidak valid.');
      }
    }
    final keterangan = keteranganLokasi?.trim();
    return MetadataPengambilan._(
      slot: slot,
      asal: AsalFoto.kamera,
      diambilAtUtc: diambilAtUtc.toUtc(),
      latitude: latitude,
      longitude: longitude,
      akurasiMeter: adaLokasi ? akurasiMeter : null,
      keteranganLokasi: adaLokasi && keterangan != null && keterangan.isNotEmpty
          ? keterangan
          : null,
    );
  }

  /// Foto galeri tidak punya data pengambilan yang dapat dipercaya.
  factory MetadataPengambilan.galeri({required int slot}) {
    _periksaSlot(slot);
    return MetadataPengambilan._(slot: slot, asal: AsalFoto.galeri);
  }

  factory MetadataPengambilan.dariMap(Map<String, Object?> row) {
    final asal = AsalFoto.dariDatabase(row['asal_foto']);
    final slot = row['slot_foto'];
    if (asal == null || slot is! int) {
      throw const FormatException('Data pengambilan tidak tersedia.');
    }
    final waktu = row['diambil_at_utc'] as String?;
    return MetadataPengambilan._(
      slot: slot,
      asal: asal,
      diambilAtUtc: waktu == null ? null : DateTime.parse(waktu),
      latitude: (row['lat_ambil'] as num?)?.toDouble(),
      longitude: (row['lon_ambil'] as num?)?.toDouble(),
      akurasiMeter: (row['akurasi_ambil_m'] as num?)?.toDouble(),
      keteranganLokasi: row['keterangan_ambil'] as String?,
    );
  }

  static void _periksaSlot(int slot) {
    if (slot < 1 || slot > 3) {
      throw const FormatException('Slot foto harus 1 sampai 3.');
    }
  }

  final int slot;
  final AsalFoto asal;
  final DateTime? diambilAtUtc;
  final double? latitude;
  final double? longitude;
  final double? akurasiMeter;
  final String? keteranganLokasi;

  bool get lokasiTersedia => latitude != null && longitude != null;

  Map<String, Object?> toMap() => {
    'slot_foto': slot,
    'asal_foto': asal.nilaiDatabase,
    'diambil_at_utc': diambilAtUtc?.toIso8601String(),
    'lat_ambil': latitude,
    'lon_ambil': longitude,
    'akurasi_ambil_m': akurasiMeter,
    'keterangan_ambil': keteranganLokasi,
    'status_lokasi_ambil': asal == AsalFoto.galeri
        ? 'Tidak berlaku'
        : lokasiTersedia
        ? 'Tersedia'
        : 'Tidak tersedia',
  };
}

class FotoLaporan {
  FotoLaporan._({
    this.idFoto,
    this.idLaporan,
    this.metadata,
    required this.sumber,
    required this.namaBerkas,
    required this.mimeType,
    required this.hash,
    required Uint8List bytes,
  }) : dataFoto = Uint8List.fromList(bytes).asUnmodifiableView();

  factory FotoLaporan.baru({
    required String namaBerkas,
    required Uint8List bytes,
    MetadataPengambilan? metadata,
  }) {
    if (bytes.isEmpty || bytes.length > maksimumUkuranByte) {
      throw const FormatException(
        'Ukuran foto harus lebih dari 0 dan maksimal 2 MB.',
      );
    }
    final jpg =
        bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff;
    const tandaPng = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
    final png =
        bytes.length >= tandaPng.length &&
        List.generate(
          tandaPng.length,
          (i) => i,
        ).every((i) => bytes[i] == tandaPng[i]);
    if (!jpg && !png) {
      throw FormatException('Foto "$namaBerkas" harus berformat JPG atau PNG.');
    }
    return FotoLaporan._(
      sumber: SumberFoto.warga,
      namaBerkas: namaBerkas,
      mimeType: jpg ? 'image/jpeg' : 'image/png',
      hash: sha256.convert(bytes).toString(),
      bytes: bytes,
      metadata: metadata,
    );
  }

  factory FotoLaporan.fromMap(Map<String, Object?> row) => FotoLaporan._(
    idFoto: row['id_foto'] as int,
    idLaporan: row['id_laporan'] as int,
    sumber: SumberFoto.values.firstWhere(
      (nilai) => nilai.nilaiDatabase == row['sumber'],
    ),
    namaBerkas: row['nama_berkas'] as String,
    mimeType: row['mime_type'] as String,
    hash: row['sha256'] as String,
    bytes: Uint8List.fromList((row['data_foto'] as List).cast<int>()),
    metadata: row['asal_foto'] == null || row['slot_foto'] == null
        ? null
        : MetadataPengambilan.dariMap(row),
  );

  Map<String, Object?> toMap() => {
    'sumber': sumber.nilaiDatabase,
    'nama_berkas': namaBerkas,
    'mime_type': mimeType,
    'ukuran_byte': ukuranByte,
    'sha256': hash,
    'data_foto': dataFoto,
    ...?metadata?.toMap(),
  };

  static const maksimumUkuranByte = 2000000;
  final int? idFoto;
  final int? idLaporan;
  /// Null untuk foto lama atau foto non-warga.
  final MetadataPengambilan? metadata;
  final SumberFoto sumber;
  final String namaBerkas;
  final String mimeType;
  final String hash;
  final Uint8List dataFoto;
  int get ukuranByte => dataFoto.length;
}