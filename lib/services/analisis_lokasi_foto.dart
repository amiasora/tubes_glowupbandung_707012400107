import 'dart:math' as math;

import '../models/pemeriksaan_lokasi_foto.dart';

/// Satu landmark yang dikembalikan oleh Google Cloud Vision `LANDMARK_DETECTION`.
class LandmarkVision {
  const LandmarkVision({
    required this.nama,
    this.skor,
    this.latitude,
    this.longitude,
  });

  final String nama;
  final double? skor;
  final double? latitude;
  final double? longitude;
}

/// Satu kandidat hasil geocoding untuk frasa teks spesifik hasil OCR Vision.
class KandidatGeocoding {
  const KandidatGeocoding({
    required this.namaTampil,
    required this.latitude,
    required this.longitude,
  });

  final String namaTampil;
  final double latitude;
  final double longitude;
}

/// Mesin murni untuk mengevaluasi hasil Google Cloud Vision
/// (`LANDMARK_DETECTION` + `TEXT_DETECTION`) dan kandidat geocoding terhadap
/// pin laporan secara konservatif.
///
/// Tidak pernah mengarang koordinat atau memakai GPS kamera sebagai hasil
/// analisis visual.
class AnalisisLokasiFoto {
  AnalisisLokasiFoto._();

  static const double batasCocokMeter = 1200;
  static const double batasTidakCocokMeter = 2500;
  static const double jarakGabungSegmenMeter = 250;
  static const double jarakBedaAmbiguMeter = 1500;

  static const Set<String> _frasaTerlaluUmum = {
    'sampah',
    'buang sampah',
    'dilarang buang sampah',
    'dilarang membuang sampah',
    'dilarang membuang sampah disini',
    'dilarang membuang sampah di sini',
    'tempat sampah',
    'tps',
    'parkir',
    'dilarang parkir',
    'buka',
    'tutup',
    'dijual',
    'disewakan',
    'kontrakan',
    'kos',
    'kost',
    'awas',
    'hati hati',
    'toko',
    'warung',
    'kedai',
    'rumah makan',
    'warteg',
    'apotek',
    'bengkel',
    'laundry',
    'cuci motor',
    'cuci mobil',
    'pulsa',
    'counter',
    'masjid',
    'mushola',
    'gereja',
    'sekolah',
    'kantor',
    'pasar',
    'bandung',
    'kota bandung',
    'kabupaten bandung',
    'kab bandung',
    'bandung barat',
    'kabupaten bandung barat',
    'jawa barat',
    'jabar',
    'indonesia',
    'selamat datang',
    'terima kasih',
    'mohon maaf',
  };

  static final RegExp _polaWilayahAdministratifSaja = RegExp(
    r'^(kec\.?|kecamatan|kel\.?|kelurahan|desa|kota|kab\.?|kabupaten)\b',
    caseSensitive: false,
  );

  static final RegExp _polaPenandaJalanAtauTempat = RegExp(
    r'\b('
    r'jl\.?|jln\.?|jalan|gg\.?|gang|'
    r'pasar|stasiun|terminal|alun[\s-]?alun|taman|lapangan|'
    r'rs\.?|rsud|rumah\s+sakit|puskesmas|'
    r'sdn|smpn|sman|smkn|universitas|institut|politeknik|'
    r'polsek|polres|koramil|kantor\s+pos|balai\s+kota|'
    r'masjid\s+(raya|agung)|gedung|monumen|museum|plaza|mall|mal|'
    r'jembatan|flyover|gerbang\s+tol|bunderan|bundaran|simpang'
    r')\b',
    caseSensitive: false,
  );

  static final RegExp _polaBukanTeksLokasi = RegExp(
    r'^(\+?62|08|rp\.?\s*\d|www\.|https?://|@|\d[\d\s./-]*$|rt\.?\s*\d|rw\.?\s*\d)',
    caseSensitive: false,
  );

  /// Jarak Haversine dalam meter antara dua koordinat WGS84.
  static double hitungJarakMeter(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const jariJariBumi = 6371000.0;
    final dLat = _keRadian(lat2 - lat1);
    final dLon = _keRadian(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_keRadian(lat1)) *
            math.cos(_keRadian(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return jariJariBumi * c;
  }

  static double _keRadian(double derajat) => derajat * math.pi / 180.0;

  static String formatJarak(double meter) {
    if (meter < 1000) {
      return '${meter.round()} m';
    }
    return '${(meter / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  static String _normalisasi(String teks) => teks
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Memisahkan baris teks OCR menjadi frasa nama jalan/tempat yang cukup
  /// spesifik vs teks umum / nama wilayah administratif saja.
  static ({List<String> spesifik, List<String> terlaluUmum})
  ekstrakKandidatTeksLokasi(
    List<String> barisMentah, {
    String? namaKecamatanPin,
  }) {
    final spesifik = <String>[];
    final terlaluUmum = <String>[];
    final sudah = <String>{};
    final normKecPin = namaKecamatanPin == null
        ? ''
        : _normalisasi(namaKecamatanPin);

    for (final mentah in barisMentah) {
      for (final potongan in mentah.split(RegExp(r'[\r\n|]+'))) {
        final bersih = potongan
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll(RegExp(r'^[\s\-:•.,]+|[\s\-:•.,]+$'), '')
            .trim();
        if (bersih.length < 4) continue;

        final norm = _normalisasi(bersih);
        if (norm.length < 4 || !sudah.add(norm)) continue;

        if (_polaBukanTeksLokasi.hasMatch(bersih) ||
            _frasaTerlaluUmum.contains(norm) ||
            (normKecPin.isNotEmpty && norm == normKecPin) ||
            norm.contains('buang sampah') ||
            norm.contains('dilarang parkir')) {
          terlaluUmum.add(bersih);
          continue;
        }

        if (_polaWilayahAdministratifSaja.hasMatch(bersih) &&
            !_polaPenandaJalanAtauTempat.hasMatch(bersih)) {
          terlaluUmum.add(bersih);
          continue;
        }

        final kata = norm.split(' ').where((k) => k.isNotEmpty).toList();
        if (_polaPenandaJalanAtauTempat.hasMatch(bersih) && kata.length >= 2) {
          final tanpaPenanda = norm
              .replaceAll(_polaPenandaJalanAtauTempat, '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          if (tanpaPenanda.length >= 3 &&
              !_frasaTerlaluUmum.contains(tanpaPenanda)) {
            if (spesifik.length < 5) {
              spesifik.add(bersih);
            }
          } else {
            terlaluUmum.add(bersih);
          }
          continue;
        }

        terlaluUmum.add(bersih);
      }
    }

    return (
      spesifik: List<String>.unmodifiable(spesifik),
      terlaluUmum: List<String>.unmodifiable(terlaluUmum),
    );
  }

  /// Mengevaluasi respons Google Cloud Vision (`landmarks` + `barisTeks` +
  /// hasil `geocoding`) terhadap pin laporan.
  static HasilPemeriksaanLokasiFoto evaluasiHasilVision({
    required SidikPemeriksaanLokasiFoto sidik,
    required List<LandmarkVision> landmarks,
    required List<String> barisTeks,
    Map<String, List<KandidatGeocoding>> geocoding = const {},
    required DateTime diperiksaAtUtc,
    String sumberAnalisis = 'Google Cloud Vision API',
    String? atribusiGeocoding,
    String? catatanPencarianLokasi,
  }) {
    final barisBersih = barisTeks
        .map((b) => b.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((b) => b.isNotEmpty)
        .toList(growable: false);
    final potonganOcr = barisBersih.take(8).toList(growable: false);

    final petunjuk = <PetunjukLokasiVisual>[];
    final sinyalCocok = <PetunjukLokasiVisual>[];
    final sinyalTidakCocok = <PetunjukLokasiVisual>[];
    final sinyalRagu = <PetunjukLokasiVisual>[];

    // 1. Evaluasi landmark dari Google Cloud Vision LANDMARK_DETECTION.
    for (final lm in landmarks) {
      final nama = lm.nama.trim();
      if (nama.isEmpty) continue;
      if (lm.latitude != null && lm.longitude != null) {
        final jarak = hitungJarakMeter(
          sidik.latitudePin,
          sidik.longitudePin,
          lm.latitude!,
          lm.longitude!,
        );
        final item = PetunjukLokasiVisual(
          jenis: JenisPetunjukVisual.landmark,
          teks: nama,
          namaLokasiTeridentifikasi: nama,
          latitude: lm.latitude,
          longitude: lm.longitude,
          jarakMeterDariPin: jarak,
          skorKeyakinan: lm.skor,
        );
        petunjuk.add(item);
        if (jarak <= batasCocokMeter) {
          sinyalCocok.add(item);
        } else if (jarak >= batasTidakCocokMeter) {
          sinyalTidakCocok.add(item);
        } else {
          sinyalRagu.add(item);
        }
      } else {
        final item = PetunjukLokasiVisual(
          jenis: JenisPetunjukVisual.landmark,
          teks: nama,
          skorKeyakinan: lm.skor,
        );
        petunjuk.add(item);
        sinyalRagu.add(item);
      }
    }

    // 2. Evaluasi teks OCR dari Google Cloud Vision TEXT_DETECTION.
    final ekstraksi = ekstrakKandidatTeksLokasi(
      barisBersih,
      namaKecamatanPin: sidik.kecamatanPin,
    );

    for (final frasa in ekstraksi.spesifik) {
      final mentah = _cariGeocoding(geocoding, frasa);
      final unik = _kelompokkanKandidatDekat(mentah);

      if (unik.isEmpty) {
        final p = PetunjukLokasiVisual(
          jenis: JenisPetunjukVisual.teksOcr,
          teks: frasa,
        );
        petunjuk.add(p);
        sinyalRagu.add(p);
        continue;
      }

      var adaBeberapaLokasiJauh = false;
      if (unik.length >= 2) {
        for (var i = 1; i < unik.length; i++) {
          final jarak = hitungJarakMeter(
            unik.first.latitude,
            unik.first.longitude,
            unik[i].latitude,
            unik[i].longitude,
          );
          if (jarak > jarakBedaAmbiguMeter) {
            adaBeberapaLokasiJauh = true;
            break;
          }
        }
      }

      if (adaBeberapaLokasiJauh) {
        final p = PetunjukLokasiVisual(
          jenis: JenisPetunjukVisual.teksOcr,
          teks: frasa,
          namaLokasiTeridentifikasi:
              '${unik.length} lokasi berbeda ditemukan (mis. ${unik.first.namaTampil})',
          ambigu: true,
        );
        petunjuk.add(p);
        sinyalRagu.add(p);
        continue;
      }

      final terpilih = unik.first;
      final jarak = hitungJarakMeter(
        sidik.latitudePin,
        sidik.longitudePin,
        terpilih.latitude,
        terpilih.longitude,
      );
      final p = PetunjukLokasiVisual(
        jenis: JenisPetunjukVisual.teksOcr,
        teks: frasa,
        namaLokasiTeridentifikasi: terpilih.namaTampil,
        latitude: terpilih.latitude,
        longitude: terpilih.longitude,
        jarakMeterDariPin: jarak,
      );
      petunjuk.add(p);

      if (jarak <= batasCocokMeter) {
        sinyalCocok.add(p);
      } else if (jarak >= batasTidakCocokMeter) {
        sinyalTidakCocok.add(p);
      } else {
        sinyalRagu.add(p);
      }
    }

    for (final umum in ekstraksi.terlaluUmum.take(3)) {
      petunjuk.add(
        PetunjukLokasiVisual(
          jenis: JenisPetunjukVisual.teksOcr,
          teks: umum,
          terlaluUmum: true,
        ),
      );
    }

    // 3. Tidak ada landmark maupun teks sama sekali.
    if (landmarks.isEmpty && barisBersih.isEmpty) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
        ringkasan:
            'Tidak ditemukan landmark atau teks lokasi pada foto jarak jauh.',
        alasan:
            'Google Cloud Vision tidak menemukan landmark maupun teks papan '
            'nama jalan/tempat yang terbaca pada foto slot 1. Lakukan '
            'pemeriksaan secara manual atau coba lagi.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: const <PetunjukLokasiVisual>[],
        teksMentahOcr: const <String>[],
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 4. Konflik sinyal cocok & tidak cocok -> konservatif Belum dapat dipastikan.
    if (sinyalCocok.isNotEmpty && sinyalTidakCocok.isNotEmpty) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
        ringkasan: 'Petunjuk visual mengarah ke lokasi yang saling bertentangan.',
        alasan:
            'Sebagian petunjuk dekat dengan pin (${sinyalCocok.first.teks}, '
            '${formatJarak(sinyalCocok.first.jarakMeterDariPin!)}), sedangkan '
            'petunjuk lain mengarah ke area jauh (${sinyalTidakCocok.first.teks}, '
            '${formatJarak(sinyalTidakCocok.first.jarakMeterDariPin!)}).',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 5. Terindikasi cocok.
    if (sinyalCocok.isNotEmpty) {
      final utama = sinyalCocok.first;
      final jenisLabel = utama.jenis == JenisPetunjukVisual.landmark
          ? 'Landmark'
          : 'Teks lokasi';
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.terindikasiCocok,
        ringkasan:
            '$jenisLabel pada foto dekat dengan pin laporan '
            '(${formatJarak(utama.jarakMeterDariPin!)}).',
        alasan:
            '$jenisLabel "${utama.teks}" teridentifikasi di '
            '${utama.namaLokasiTeridentifikasi ?? utama.teks}, berjarak '
            '${formatJarak(utama.jarakMeterDariPin!)} dari pin laporan di '
            'Kecamatan ${sidik.kecamatanPin}.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 6. Terindikasi tidak cocok.
    if (sinyalTidakCocok.isNotEmpty) {
      final utama = sinyalTidakCocok.first;
      final jenisLabel = utama.jenis == JenisPetunjukVisual.landmark
          ? 'Landmark'
          : 'Teks lokasi';
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.terindikasiTidakCocok,
        ringkasan:
            '$jenisLabel pada foto mengarah ke area lain '
            '(${formatJarak(utama.jarakMeterDariPin!)} dari pin).',
        alasan:
            '$jenisLabel "${utama.teks}" teridentifikasi di '
            '${utama.namaLokasiTeridentifikasi ?? utama.teks}, berjarak '
            '${formatJarak(utama.jarakMeterDariPin!)} dari pin laporan di '
            'Kecamatan ${sidik.kecamatanPin}.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 7. Ambigu.
    if (petunjuk.any((p) => p.ambigu)) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
        ringkasan: 'Petunjuk lokasi pada foto cocok dengan beberapa tempat berbeda.',
        alasan:
            'Hasil geocoding menemukan beberapa lokasi yang berbeda untuk teks '
            'pada foto, sehingga kecocokan belum dapat dipastikan secara otomatis.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 8. Rentang jarak menengah (1.2 km – 2.5 km).
    if (sinyalRagu.any((p) => p.jarakMeterDariPin != null)) {
      final contoh = sinyalRagu.firstWhere((p) => p.jarakMeterDariPin != null);
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
        ringkasan:
            'Jarak petunjuk lokasi berada di rentang meragukan '
            '(${formatJarak(contoh.jarakMeterDariPin!)}).',
        alasan:
            'Petunjuk "${contoh.teks}" berjarak '
            '${formatJarak(contoh.jarakMeterDariPin!)} dari pin laporan. '
            'Tinjau foto dan peta secara manual.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 9. Ada teks spesifik atau landmark tanpa koordinat / gagal ditemukan geocoding.
    if (ekstraksi.spesifik.isNotEmpty || landmarks.isNotEmpty) {
      final contoh = landmarks.isNotEmpty
          ? landmarks.first.nama
          : ekstraksi.spesifik.first;
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
        ringkasan:
            'Petunjuk terbaca, tetapi koordinat lokasinya belum dapat dipastikan.',
        alasan:
            'Petunjuk "$contoh" terbaca pada foto, namun tidak ditemukan '
            'koordinat lokasi yang pasti di wilayah Bandung. Gunakan hasil ini '
            'sebagai bahan bantu pemeriksaan manual.',
        sidik: sidik,
        diperiksaAtUtc: diperiksaAtUtc.toUtc(),
        petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
        teksMentahOcr: potonganOcr,
        sumberAnalisis: sumberAnalisis,
        atribusiGeocoding: atribusiGeocoding,
        catatanPencarianLokasi: catatanPencarianLokasi,
      );
    }

    // 10. Teks terlalu umum atau hanya nama wilayah administratif saja.
    return HasilPemeriksaanLokasiFoto(
      status: StatusKecocokanLokasiFoto.belumDapatDipastikan,
      ringkasan:
          'Petunjuk visual terlalu umum untuk memastikan kecocokan lokasi foto.',
      alasan:
          'Teks yang terbaca pada foto terlalu umum atau hanya memuat nama '
          'wilayah administratif umum, sehingga belum dapat dipastikan secara '
          'otomatis.',
      sidik: sidik,
      diperiksaAtUtc: diperiksaAtUtc.toUtc(),
      petunjuk: List<PetunjukLokasiVisual>.unmodifiable(petunjuk),
      teksMentahOcr: potonganOcr,
      sumberAnalisis: sumberAnalisis,
      atribusiGeocoding: atribusiGeocoding,
      catatanPencarianLokasi: catatanPencarianLokasi,
    );
  }

  static List<KandidatGeocoding> _cariGeocoding(
    Map<String, List<KandidatGeocoding>> peta,
    String frasa,
  ) {
    final langsung = peta[frasa];
    if (langsung != null) return langsung;
    final norm = _normalisasi(frasa);
    for (final entry in peta.entries) {
      if (_normalisasi(entry.key) == norm) return entry.value;
    }
    return const <KandidatGeocoding>[];
  }

  static List<KandidatGeocoding> _kelompokkanKandidatDekat(
    List<KandidatGeocoding> daftar,
  ) {
    final hasil = <KandidatGeocoding>[];
    for (final item in daftar) {
      final sudahDekat = hasil.any(
        (lain) =>
            hitungJarakMeter(
              lain.latitude,
              lain.longitude,
              item.latitude,
              item.longitude,
            ) <=
            jarakGabungSegmenMeter,
      );
      if (!sudahDekat) {
        hasil.add(item);
      }
    }
    return hasil;
  }
}
