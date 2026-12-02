import 'dart:async';
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'layanan_lokasi.dart';

/// Posisi perangkat saat foto diambil. Terpisah dari titik lokasi sampah.
class PosisiPengambilan {
  const PosisiPengambilan({
    required this.latitude,
    required this.longitude,
    required this.waktuUtc,
    this.akurasiMeter,
  });

  final double latitude;
  final double longitude;
  final double? akurasiMeter;
  final DateTime waktuUtc;
}

enum AlasanPosisiGagal {
  izinDitolak('Izin lokasi ditolak. Aktifkan izin lokasi lalu coba lagi.'),
  layananNonaktif('Layanan lokasi perangkat nonaktif. Aktifkan lalu coba lagi.'),
  habisWaktu('Posisi belum terbaca. Coba lagi di tempat yang lebih terbuka.'),
  kedaluwarsa('Posisi terbaca terlalu lama setelah jepretan. Coba lagi.'),
  tidakTersedia('Lokasi perangkat belum dapat dibaca. Coba lagi.');

  const AlasanPosisiGagal(this.pesan);
  final String pesan;
}

/// Hasil pencarian posisi. Tidak pernah dilempar sebagai galat agar foto tetap
/// dapat dipakai ketika lokasi tidak tersedia.
typedef LokasiPengambilan = ({
  PosisiPengambilan? posisi,
  AlasanPosisiGagal? alasan,
});

/// Hasil kamera. [diambilAtUtc] dicatat saat tombol jepret ditekan, dan
/// [lokasi] dimulai ketika kamera dibuka.
class HasilKamera {
  HasilKamera({
    required this.bytes,
    required this.namaBerkas,
    required this.diambilAtUtc,
    required this.lokasi,
  });

  final Uint8List bytes;
  final String namaBerkas;
  final DateTime diambilAtUtc;
  final Future<LokasiPengambilan> lokasi;
}

abstract class LayananPosisiPengambilan {
  Future<LokasiPengambilan> cari();
}

class LayananPosisiPerangkat implements LayananPosisiPengambilan {
  const LayananPosisiPerangkat({
    this.batasWaktu = const Duration(seconds: 12),
  });

  final Duration batasWaktu;

  @override
  Future<LokasiPengambilan> cari() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (posisi: null, alasan: AlasanPosisiGagal.layananNonaktif);
      }
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }
      if (izin == LocationPermission.denied ||
          izin == LocationPermission.deniedForever) {
        return (posisi: null, alasan: AlasanPosisiGagal.izinDitolak);
      }
      final posisi = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: batasWaktu,
        ),
      );
      if (!posisi.latitude.isFinite ||
          !posisi.longitude.isFinite ||
          posisi.latitude.abs() > 90 ||
          posisi.longitude.abs() > 180) {
        return (posisi: null, alasan: AlasanPosisiGagal.tidakTersedia);
      }
      return (
        posisi: PosisiPengambilan(
          latitude: posisi.latitude,
          longitude: posisi.longitude,
          akurasiMeter: posisi.accuracy.isFinite && posisi.accuracy > 0
              ? posisi.accuracy
              : null,
          waktuUtc: posisi.timestamp.toUtc(),
        ),
        alasan: null,
      );
    } on TimeoutException {
      return (posisi: null, alasan: AlasanPosisiGagal.habisWaktu);
    } catch (_) {
      return (posisi: null, alasan: AlasanPosisiGagal.tidakTersedia);
    }
  }
}

/// Keterangan lokasi berdasarkan koordinat jepretan. Null bila tidak tersedia.
Future<String?> cariKeteranganLokasiFoto(double latitude, double longitude) async {
  try {
    final titik = LatLng(latitude, longitude);
    final lokal = await LayananLokasi.instance.cari(titik);
    final detail = await LayananLokasi.instance
        .cariAlamatPeta(titik, lokal)
        .timeout(const Duration(seconds: 6));
    return (detail ?? lokal)?.alamat;
  } catch (_) {
    return null;
  }
}
