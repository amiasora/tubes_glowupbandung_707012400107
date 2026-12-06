import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

typedef DetailLokasi = ({
  String kecamatan,
  String? kelurahan,
  String kabupatenKota,
  String alamat,
});

/// Layanan penentuan wilayah layanan (poligon lokal `assets/wilayah_bandung.json`)
/// dan reverse geocoding alamat jalan melalui Google Geocoding API via server
/// proxy lokal (`/api/reverse-geocode`).
///
/// Kebijakan penyimpanan Google Geocoding:
/// - Hasil alamat jalan hanya disimpan sementara di memori sesi aktif (TTL
///   singkat, tanpa penyimpanan permanen lintas sesi) untuk mencegah panggilan
///   duplikat saat pengguna mengetuk titik yang sama.
/// - Validasi cakupan wilayah layanan selalu ditentukan oleh poligon lokal
///   `assets/wilayah_bandung.json`, bukan oleh respons geocoder eksternal.
class LayananLokasi {
  LayananLokasi({
    AssetBundle? aset,
    http.Client? jaringan,
    String? geocoderUrl,
    Duration jedaMinimal = const Duration(milliseconds: 350),
    Duration ttlCacheSesi = const Duration(minutes: 5),
    DateTime Function()? sekarang,
  }) : _aset = aset ?? rootBundle,
       _jaringan = jaringan ?? http.Client(),
       _alamatLayanan = _tentukanEndpoint(geocoderUrl),
       _jedaMinimalMs = jedaMinimal.inMilliseconds,
       _ttlCacheSesi = ttlCacheSesi,
       _sekarang = sekarang ?? _waktuUtcSekarang;

  static final instance = LayananLokasi();

  static const cakupan =
      'Kota Bandung, Kabupaten Bandung, '
      'dan Kabupaten Bandung Barat';

  static const String _envGeocoderUrl = String.fromEnvironment(
    'GUB_GEOCODER_URL',
  );

  static const String _envProxyUrl = String.fromEnvironment(
    'GUB_FOTO_LOKASI_PROXY_URL',
  );

  static DateTime _waktuUtcSekarang() => DateTime.now().toUtc();

  static String _tentukanEndpoint(String? override) {
    final dariOverride = override?.trim() ?? '';
    if (dariOverride.isNotEmpty) {
      return _normalisasiEndpoint(dariOverride);
    }
    final dariGeocoder = _envGeocoderUrl.trim();
    if (dariGeocoder.isNotEmpty) {
      return _normalisasiEndpoint(dariGeocoder);
    }
    final dariProxy = _envProxyUrl.trim();
    if (dariProxy.isNotEmpty) {
      return _normalisasiEndpoint(dariProxy);
    }
    return '';
  }

  static String _normalisasiEndpoint(String nilai) {
    final parsed = Uri.tryParse(nilai);
    if (parsed == null ||
        !parsed.hasScheme ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty) {
      return '';
    }
    if (parsed.path.endsWith('/api/reverse-geocode')) {
      return nilai;
    }
    final dasar = nilai.endsWith('/')
        ? nilai.substring(0, nilai.length - 1)
        : nilai;
    return '$dasar/api/reverse-geocode';
  }

  final AssetBundle _aset;
  final http.Client _jaringan;
  final String _alamatLayanan;
  final int _jedaMinimalMs;
  final Duration _ttlCacheSesi;
  final DateTime Function() _sekarang;

  Future<List<_Wilayah>>? _wilayah;

  // Cache memori sementara sesi saja (TTL singkat, tidak pernah disimpan ke
  // disk/SQLite) agar sesuai ketentuan penggunaan Google Geocoding API.
  final _cacheSesi = <String, _EntriCacheSesi>{};

  final _pencarianAktif = <String, Future<DetailLokasi?>>{};

  final _jedaJaringan = Stopwatch()..start();

  int _jaringanBerikutnya = 0;
  int _nomorAlamat = 0;

  bool get reverseGeocodeTerkonfigurasi => _alamatLayanan.isNotEmpty;

  String get alamatEndpoint => _alamatLayanan;

  void bersihkanCacheSesi() => _cacheSesi.clear();

  Future<List<_Wilayah>> _dataWilayah() async {
    try {
      return await (_wilayah ??= _muat());
    } catch (_) {
      _wilayah = null;
      rethrow;
    }
  }

  Future<List<List<LatLng>>> batasWilayahLayanan() async => [
    for (final wilayah in await _dataWilayah()) wilayah.cincin.first,
  ];

  Future<DetailLokasi?> cari(LatLng titik) async {
    if (!titik.latitude.isFinite || !titik.longitude.isFinite) {
      return null;
    }

    final wilayah = await _dataWilayah();

    final cocok = wilayah.where((item) => item.memuat(titik)).toList();

    final identitas = cocok
        .map((item) => (item.kabupatenKota, item.kecamatan))
        .toSet();

    if (identitas.length != 1) {
      return null;
    }

    final (kabupatenKota, namaKecamatan) = identitas.single;

    final kelurahan = cocok.length == 1 ? cocok.single.kelurahan : null;

    return (
      kecamatan: namaKecamatan,
      kelurahan: kelurahan,
      kabupatenKota: kabupatenKota,
      alamat: [
        if (kelurahan != null)
          '${kabupatenKota == 'Kota Bandung' ? 'Kelurahan' : 'Desa/kelurahan'} $kelurahan',
        'Kecamatan $namaKecamatan',
        kabupatenKota,
        'Jawa Barat',
      ].join(', '),
    );
  }

  Future<DetailLokasi?> cariAlamatPeta(LatLng titik, DetailLokasi? lokal) {
    if (_alamatLayanan.isEmpty) {
      return Future.value(lokal);
    }

    final lintang = titik.latitude.toStringAsFixed(6);
    final bujur = titik.longitude.toStringAsFixed(6);
    final kunci = '$lintang,$bujur';

    final sekarang = _sekarang();
    final tersimpan = _cacheSesi[kunci];
    if (tersimpan != null) {
      if (sekarang.difference(tersimpan.dibuatAtUtc) <= _ttlCacheSesi) {
        return Future.value(tersimpan.nilai ?? lokal);
      }
      _cacheSesi.remove(kunci);
    }

    final aktif = _pencarianAktif[kunci];
    if (aktif != null) {
      return aktif;
    }

    final nomor = ++_nomorAlamat;

    return _pencarianAktif[kunci] = _ambilAlamat(
      lintang,
      bujur,
      lokal,
      nomor,
    ).whenComplete(() {
      _pencarianAktif.remove(kunci);
    });
  }

  Future<DetailLokasi?> _ambilAlamat(
    String lintang,
    String bujur,
    DetailLokasi? lokal,
    int nomor,
  ) async {
    final jeda = _jaringanBerikutnya - _jedaJaringan.elapsedMilliseconds;

    if (jeda > 0) {
      await Future<void>.delayed(Duration(milliseconds: jeda));
    }

    if (nomor != _nomorAlamat) {
      return lokal;
    }

    _jaringanBerikutnya = _jedaJaringan.elapsedMilliseconds + _jedaMinimalMs;

    try {
      final dasar = Uri.parse(_alamatLayanan);

      final url = dasar.replace(
        queryParameters: {
          ...dasar.queryParameters,
          'lat': lintang,
          'lng': bujur,
        },
      );

      final respons = await _jaringan
          .get(url, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 5));

      if (nomor != _nomorAlamat) {
        return lokal;
      }

      if (respons.statusCode != 200) {
        return lokal;
      }

      final json = jsonDecode(utf8.decode(respons.bodyBytes));
      if (json is! Map<String, dynamic>) {
        return lokal;
      }

      final mentah = json['hasil'];
      DetailLokasi? hasil = lokal;

      if (mentah is Map<String, dynamic>) {
        hasil = _gabungkanAlamat(mentah, lokal);
      }

      final sekarang = _sekarang();
      _cacheSesi.removeWhere(
        (_, entri) => sekarang.difference(entri.dibuatAtUtc) > _ttlCacheSesi,
      );
      if (_cacheSesi.length >= 32) {
        _cacheSesi.remove(_cacheSesi.keys.first);
      }

      _cacheSesi['$lintang,$bujur'] = _EntriCacheSesi(
        nilai: hasil,
        dibuatAtUtc: sekarang,
      );

      return hasil;
    } on Exception {
      return lokal;
    } on TypeError {
      return lokal;
    }
  }

  DetailLokasi? _gabungkanAlamat(
    Map<String, dynamic> data,
    DetailLokasi? lokal,
  ) {
    String? teks(String kunci) {
      final nilai = data[kunci];
      return nilai is String && nilai.trim().isNotEmpty ? nilai.trim() : null;
    }

    final kota = teks('kabupatenKota');
    final jalan = teks('jalan');
    final nomor = teks('nomor');
    final kecamatan = teks('kecamatan');
    final desa = teks('kelurahan');
    final provinsi = teks('provinsi');

    if (teks('kodeNegara')?.toUpperCase() != 'ID') {
      return lokal;
    }

    String normal(String? nilai) =>
        (nilai ?? '').toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

    String normalWilayah(String? nilai) {
      final bersih = (nilai ?? '')
          .toLowerCase()
          .replaceFirst(
            RegExp(r'^(kecamatan|kec\.?|kelurahan|kel\.?|desa)\s+'),
            '',
          )
          .trim();
      return normal(bersih);
    }

    final provinsiCocok = const {
      'jawabarat',
      'westjava',
    }.contains(normal(provinsi));

    if (lokal != null) {
      final namaKabupaten = normal(kota);

      final kotaCocok = switch (lokal.kabupatenKota) {
        'Kota Bandung' => const {
          'kotabandung',
          'bandungcity',
        }.contains(namaKabupaten),
        'Kabupaten Bandung' => const {
          'bandung',
          'kabbandung',
          'kabupatenbandung',
          'bandungregency',
        }.contains(namaKabupaten),
        'Kabupaten Bandung Barat' => const {
          'bandungbarat',
          'kabbandungbarat',
          'kabupatenbandungbarat',
          'westbandung',
          'westbandungregency',
        }.contains(namaKabupaten),
        _ => false,
      };

      final kelurahanCocok =
          desa != null &&
          normalWilayah(desa) == normalWilayah(lokal.kelurahan) &&
          (normalWilayah(kecamatan) == normalWilayah(lokal.kecamatan) ||
              (lokal.kabupatenKota == 'Kota Bandung' &&
                  normalWilayah(kecamatan) == 'bandung'));

      final jalanCocok = provinsiCocok && (kotaCocok || kelurahanCocok);

      if (!jalanCocok || jalan == null) {
        return lokal;
      }

      return (
        kecamatan: lokal.kecamatan,
        kelurahan: lokal.kelurahan,
        kabupatenKota: lokal.kabupatenKota,
        alamat: [jalan, ?nomor, lokal.alamat].join(', '),
      );
    }

    if (kota == null || kecamatan == null || provinsi == null) {
      return null;
    }

    final namaKec = kecamatan.replaceFirst(
      RegExp(r'^(Kecamatan|Kec\.?)\s+', caseSensitive: false),
      '',
    );

    return (
      kecamatan: namaKec,
      kelurahan: desa,
      kabupatenKota: kota,
      alamat: [
        ?jalan,
        ?nomor,
        ?desa,
        'Kecamatan $namaKec',
        kota,
        provinsi,
      ].join(', '),
    );
  }

  Future<List<_Wilayah>> _muat() async {
    final isi = await _aset.loadString('assets/wilayah_bandung.json');

    final data = jsonDecode(isi) as List<dynamic>;

    return data.map((item) => _Wilayah(item as List<dynamic>)).toList();
  }
}

class _EntriCacheSesi {
  const _EntriCacheSesi({required this.nilai, required this.dibuatAtUtc});

  final DetailLokasi? nilai;
  final DateTime dibuatAtUtc;
}

class _Wilayah {
  _Wilayah(List<dynamic> data)
    : kelurahan = data[0] as String,
      kabupatenKota = data[3] as String,
      kecamatan = switch (data[1] as String) {
        'Astanaanyar' => 'Astana Anyar',
        'Buahbatu' => 'Buah Batu',
        'Ujungberung' => 'Ujung Berung',
        final nama => nama,
      },
      cincin = (data[2] as List<dynamic>)
          .map(
            (ring) => (ring as List<dynamic>)
                .map((pair) {
                  final xy = pair as List<dynamic>;

                  return LatLng(
                    (xy[1] as num).toDouble(),
                    (xy[0] as num).toDouble(),
                  );
                })
                .toList(growable: false),
          )
          .toList(growable: false) {
    final luar = cincin.first;

    selatan = utara = luar.first.latitude;
    barat = timur = luar.first.longitude;

    for (final titik in luar) {
      if (titik.latitude < selatan) {
        selatan = titik.latitude;
      }

      if (titik.latitude > utara) {
        utara = titik.latitude;
      }

      if (titik.longitude < barat) {
        barat = titik.longitude;
      }

      if (titik.longitude > timur) {
        timur = titik.longitude;
      }
    }
  }

  final String kelurahan;
  final String kabupatenKota;
  final String kecamatan;

  final List<List<LatLng>> cincin;

  late double selatan;
  late double utara;
  late double barat;
  late double timur;

  bool memuat(LatLng titik) {
    if (titik.latitude < selatan ||
        titik.latitude > utara ||
        titik.longitude < barat ||
        titik.longitude > timur) {
      return false;
    }

    return _diDalam(titik, cincin.first) &&
        !cincin.skip(1).any((lubang) => _diDalam(titik, lubang));
  }

  bool _diDalam(LatLng titik, List<LatLng> batas) {
    var diDalam = false;

    for (int i = 0, j = batas.length - 1; i < batas.length; j = i++) {
      final awal = batas[i];
      final akhir = batas[j];

      if ((awal.latitude > titik.latitude) ==
          (akhir.latitude > titik.latitude)) {
        continue;
      }

      final perpotongan =
          awal.longitude +
          (titik.latitude - awal.latitude) *
              (akhir.longitude - awal.longitude) /
              (akhir.latitude - awal.latitude);

      if (titik.longitude < perpotongan) {
        diDalam = !diDalam;
      }
    }

    return diDalam;
  }
}
