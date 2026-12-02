import 'dart:typed_data';

import '../models/foto_laporan.dart';
import 'pemroses_foto_native.dart'
    if (dart.library.js_interop) 'pemroses_foto_web.dart';

typedef PasanganFoto = ({int pertama, int kedua, bool identik, int jarakPola});
typedef _SidikFoto = ({String piksel, List<bool> pola});

class PemeriksaanFoto {
  const PemeriksaanFoto._();

  static final _cache = Expando<Future<_SidikFoto>>('sidik foto laporan');

  /// Ambang jarak Hamming (dari 64 bit dHash) untuk foto yang dianggap terlalu
  /// mirip. Dasar pemilihan ada di test/kemiripan_foto_test.dart.
  static const ambangMiripBit = 6;

  /// Citra yang dihash selalu citra tanpa stempel. Foto kamera boleh lebih
  /// besar dari 2 MB sebelum dikompres, sehingga batas masukan dapat diatur.
  static Future<FotoLaporan> siapkan({
    required String namaBerkas,
    required Uint8List bytes,
    MetadataPengambilan? metadata,
    int batasMasukanByte = FotoLaporan.maksimumUkuranByte,
  }) async {
    if (bytes.isEmpty || bytes.length > batasMasukanByte) {
      final batasMb = (batasMasukanByte / 1000000).round();
      throw FormatException(
        'Ukuran foto harus lebih dari 0 dan maksimal $batasMb MB.',
      );
    }
    final hasil = await prosesFoto(bytes, kompres: true);
    final foto = FotoLaporan.baru(
      namaBerkas: namaBerkas,
      bytes: hasil.hasil ?? bytes,
      metadata: metadata,
    );
    _cache[foto] = Future.value((piksel: hasil.piksel, pola: hasil.pola));
    return foto;
  }

  /// Salinan foto dengan metadata baru. Sidik kemiripan ikut dipindahkan agar
  /// foto tidak perlu diproses ulang.
  static FotoLaporan denganMetadata(
    FotoLaporan foto,
    MetadataPengambilan metadata,
  ) {
    final baru = FotoLaporan.baru(
      namaBerkas: foto.namaBerkas,
      bytes: foto.dataFoto,
      metadata: metadata,
    );
    _cache[baru] = _cache[foto];
    return baru;
  }

  static Future<List<PasanganFoto>> bandingkan(List<FotoLaporan> foto) async {
    final daftar = List<FotoLaporan>.of(foto);
    if (daftar.length < 2) return const [];
    final sidik = <_SidikFoto>[];
    for (final item in daftar) {
      sidik.add(await (_cache[item] ??= _bacaSidik(item)));
    }
    return [
      for (var i = 0; i < sidik.length; i++)
        for (var j = i + 1; j < sidik.length; j++)
          (
            pertama: i + 1,
            kedua: j + 1,
            identik:
                daftar[i].hash == daftar[j].hash ||
                sidik[i].piksel == sidik[j].piksel,
            jarakPola: _jarak(sidik[i].pola, sidik[j].pola),
          ),
    ];
  }

  static Future<_SidikFoto> _bacaSidik(FotoLaporan foto) async {
    try {
      final hasil = await prosesFoto(foto.dataFoto, kompres: false);
      return (piksel: hasil.piksel, pola: hasil.pola);
    } catch (_) {
      _cache[foto] = null;
      rethrow;
    }
  }

  static int _jarak(List<bool> awal, List<bool> akhir) {
    var jarak = 0;
    for (var i = 0; i < awal.length; i++) {
      if (awal[i] != akhir[i]) jarak++;
    }
    return jarak;
  }

  static bool terlaluMirip(PasanganFoto pasangan) =>
      pasangan.identik || pasangan.jarakPola <= ambangMiripBit;

  static String pesanKemiripan(int pertama, int kedua) =>
      'Foto $pertama dan Foto $kedua terlalu mirip. Ganti salah satunya '
      'dengan foto dari sudut atau jarak berbeda.';

  static String? pesanFotoIdentik(List<PasanganFoto> hasil) {
    for (final pasangan in hasil) {
      if (pasangan.identik) {
        return 'Foto ${pasangan.pertama} dan Foto ${pasangan.kedua} sama. Ganti salah satunya.';
      }
    }
    return null;
  }
}