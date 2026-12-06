import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'pemuat_google_maps.dart';

final ValueNotifier<String?> _galatOtentikasi = ValueNotifier<String?>(null);
final ValueNotifier<String?> _peringatanMaps = ValueNotifier<String?>(null);

ValueListenable<String?> get galatOtentikasi => _galatOtentikasi;

ValueListenable<String?> get peringatanMaps => _peringatanMaps;

Future<HasilPemuatanPeta> siapkanGoogleMapsImpl({
  required String kunciDefine,
  bool paksaUlang = false,
}) async {
  // google_maps_flutter hanya mendukung Android, iOS, dan Web.
  // Pada Dart VM (widget test) atau desktop native, gunakan tampilan
  // peta cadangan interaktif tanpa memanggil platform channel yang tidak ada.
  if (Platform.isAndroid || Platform.isIOS) {
    return const HasilPemuatanPeta(status: StatusPemuatanPeta.siap);
  }
  return const HasilPemuatanPeta(status: StatusPemuatanPeta.modeUjiDesktop);
}
