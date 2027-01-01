import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'layanan_lokasi.dart';

const _simLatAfter = String.fromEnvironment('GUB_SIMULASI_LOKASI_AFTER_LAT');
const _simLonAfter = String.fromEnvironment('GUB_SIMULASI_LOKASI_AFTER_LON');
const _simAkurasiAfter = String.fromEnvironment(
  'GUB_SIMULASI_LOKASI_AFTER_AKURASI_M',
);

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

/// Antarmuka opsional untuk pemantauan lokasi berkelanjutan (seperti
/// `watchPosition` di Web / Safari iPhone) agar pembacaan akurasi tinggi
/// dapat terus membaik sebelum Petugas mengambil foto.
abstract class PemantauPosisiPengambilan {
  Stream<LokasiPengambilan> pantau();
}

class LayananPosisiPerangkat
    implements LayananPosisiPengambilan, PemantauPosisiPengambilan {
  const LayananPosisiPerangkat({
    this.batasWaktu = const Duration(seconds: 12),
  });

  final Duration batasWaktu;

  static LocationSettings _buatPengaturanLokasi({Duration? timeLimit}) {
    if (kIsWeb) {
      // Pada Safari iPhone & Flutter Web, maximumAge: Duration.zero memaksa
      // browser meminta pembacaan akurasi tinggi yang baru (bukan cache lama).
      return WebSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        maximumAge: Duration.zero,
        timeLimit: timeLimit,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 2),
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      timeLimit: timeLimit,
    );
  }

  static PosisiPengambilan? _konversiPosisi(Position posisi) {
    if (!posisi.latitude.isFinite ||
        !posisi.longitude.isFinite ||
        posisi.latitude.abs() > 90 ||
        posisi.longitude.abs() > 180) {
      return null;
    }
    return PosisiPengambilan(
      latitude: posisi.latitude,
      longitude: posisi.longitude,
      akurasiMeter: posisi.accuracy.isFinite && posisi.accuracy > 0
          ? posisi.accuracy
          : null,
      waktuUtc: posisi.timestamp.toUtc(),
    );
  }

  static Future<AlasanPosisiGagal?> _pastikanIzinLokasi() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return AlasanPosisiGagal.layananNonaktif;
    }
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) {
      izin = await Geolocator.requestPermission();
    }
    if (izin == LocationPermission.denied ||
        izin == LocationPermission.deniedForever) {
      return AlasanPosisiGagal.izinDitolak;
    }
    return null;
  }

  static AlasanPosisiGagal _petakanGalat(Object error) {
    if (error is PermissionDeniedException) {
      return AlasanPosisiGagal.izinDitolak;
    }
    if (error is LocationServiceDisabledException) {
      return AlasanPosisiGagal.layananNonaktif;
    }
    if (error is TimeoutException) {
      return AlasanPosisiGagal.habisWaktu;
    }
    return AlasanPosisiGagal.tidakTersedia;
  }

  static LokasiPengambilan? _lokasiSimulasiDebug() {
    if (!kDebugMode || _simLatAfter.isEmpty || _simLonAfter.isEmpty) {
      return null;
    }
    final lat = double.tryParse(_simLatAfter);
    final lon = double.tryParse(_simLonAfter);
    if (lat == null || lon == null) return null;
    final akurasi = double.tryParse(_simAkurasiAfter) ?? 106.0;
    return (
      posisi: PosisiPengambilan(
        latitude: lat,
        longitude: lon,
        akurasiMeter: akurasi > 0 ? akurasi : null,
        waktuUtc: DateTime.now().toUtc(),
      ),
      alasan: null,
    );
  }

  @override
  Future<LokasiPengambilan> cari() async {
    final simulasi = _lokasiSimulasiDebug();
    if (simulasi != null) return simulasi;
    try {
      final gagalIzin = await _pastikanIzinLokasi();
      if (gagalIzin != null) {
        return (posisi: null, alasan: gagalIzin);
      }
      final posisi = await Geolocator.getCurrentPosition(
        locationSettings: _buatPengaturanLokasi(timeLimit: batasWaktu),
      );
      final hasil = _konversiPosisi(posisi);
      if (hasil == null) {
        return (posisi: null, alasan: AlasanPosisiGagal.tidakTersedia);
      }
      return (posisi: hasil, alasan: null);
    } catch (error) {
      return (posisi: null, alasan: _petakanGalat(error));
    }
  }

  @override
  Stream<LokasiPengambilan> pantau() {
    final simulasi = _lokasiSimulasiDebug();
    if (simulasi != null) {
      return Stream<LokasiPengambilan>.value(simulasi);
    }
    late StreamController<LokasiPengambilan> controller;
    StreamSubscription<Position>? sub;
    var dibatalkan = false;
    var sudahTerimaDariStream = false;

    controller = StreamController<LokasiPengambilan>(
      onListen: () async {
        try {
          final gagalIzin = await _pastikanIzinLokasi();
          if (dibatalkan || controller.isClosed) return;
          if (gagalIzin != null) {
            controller.add((posisi: null, alasan: gagalIzin));
            await controller.close();
            return;
          }

          sub = Geolocator.getPositionStream(
            locationSettings: _buatPengaturanLokasi(),
          ).listen(
            (posisi) {
              if (dibatalkan || controller.isClosed) return;
              final hasil = _konversiPosisi(posisi);
              if (hasil != null) {
                sudahTerimaDariStream = true;
                controller.add((posisi: hasil, alasan: null));
              }
            },
            onError: (Object error) {
              if (dibatalkan || controller.isClosed) return;
              controller.add((posisi: null, alasan: _petakanGalat(error)));
            },
          );

          // Picu pembacaan awal akurasi tinggi yang baru agar Safari iPhone
          // segera mendapat fix pertama sementara stream menunggu GPS mengunci.
          unawaited(
            Geolocator.getCurrentPosition(
              locationSettings: _buatPengaturanLokasi(timeLimit: batasWaktu),
            ).then((posisi) {
              if (dibatalkan || controller.isClosed || sudahTerimaDariStream) {
                return;
              }
              final hasil = _konversiPosisi(posisi);
              if (hasil != null) {
                controller.add((posisi: hasil, alasan: null));
              }
            }).catchError((Object _) {
              // Biarkan stream utama tetap memantau perbaikan posisi.
            }),
          );
        } catch (error) {
          if (dibatalkan || controller.isClosed) return;
          controller.add((posisi: null, alasan: _petakanGalat(error)));
          await controller.close();
        }
      },
      onCancel: () async {
        dibatalkan = true;
        await sub?.cancel();
        sub = null;
      },
    );

    return controller.stream;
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
