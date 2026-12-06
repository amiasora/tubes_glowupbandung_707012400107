/// Status hasil pemeriksaan kecocokan lokasi foto jarak jauh (slot 1)
/// melalui Google Cloud Vision API (`LANDMARK_DETECTION` + `TEXT_DETECTION`).
///
/// Memisahkan secara tegas:
/// - hasil analisis (`terindikasiCocok`, `terindikasiTidakCocok`,
///   `belumDapatDipastikan`),
/// - status konfigurasi (`layananBelumDikonfigurasi`), dan
/// - kegagalan teknis API/jaringan (`gagalMemeriksa`).
enum StatusKecocokanLokasiFoto {
  terindikasiCocok('Terindikasi cocok'),
  terindikasiTidakCocok('Terindikasi tidak cocok'),
  belumDapatDipastikan('Belum dapat dipastikan'),
  layananBelumDikonfigurasi('Layanan belum dikonfigurasi'),
  gagalMemeriksa('Pemeriksaan gagal');

  const StatusKecocokanLokasiFoto(this.label);

  final String label;
}

enum JenisPetunjukVisual {
  landmark('Landmark (Google Cloud Vision)'),
  teksOcr('Teks / papan nama (OCR Vision)');

  const JenisPetunjukVisual(this.label);

  final String label;
}

/// Satu petunjuk lokasi yang diperoleh dari analisis visual Google Cloud Vision
/// (landmark atau teks OCR + geocoding) pada foto asli tanpa stempel.
class PetunjukLokasiVisual {
  const PetunjukLokasiVisual({
    required this.jenis,
    required this.teks,
    this.namaLokasiTeridentifikasi,
    this.latitude,
    this.longitude,
    this.jarakMeterDariPin,
    this.skorKeyakinan,
    this.ambigu = false,
    this.terlaluUmum = false,
  });

  final JenisPetunjukVisual jenis;
  final String teks;
  final String? namaLokasiTeridentifikasi;
  final double? latitude;
  final double? longitude;
  final double? jarakMeterDariPin;
  final double? skorKeyakinan;
  final bool ambigu;
  final bool terlaluUmum;

  bool get teridentifikasi =>
      !ambigu && !terlaluUmum && latitude != null && longitude != null;
}

/// Sidik snapshot foto jarak jauh (slot 1 tanpa stempel) dan pin laporan untuk
/// mendeteksi perubahan yang mengharuskan pemeriksaan ulang.
class SidikPemeriksaanLokasiFoto {
  const SidikPemeriksaanLokasiFoto({
    required this.idLaporan,
    required this.hashFotoJarakJauh,
    required this.latitudePin,
    required this.longitudePin,
    required this.kecamatanPin,
    this.alamatPetaPin,
  });

  final int idLaporan;
  final String hashFotoJarakJauh;
  final double latitudePin;
  final double longitudePin;
  final String kecamatanPin;
  final String? alamatPetaPin;

  bool fotoBerubah(SidikPemeriksaanLokasiFoto saatIni) =>
      hashFotoJarakJauh != saatIni.hashFotoJarakJauh;

  bool pinBerubah(SidikPemeriksaanLokasiFoto saatIni) =>
      (latitudePin - saatIni.latitudePin).abs() > 1e-6 ||
      (longitudePin - saatIni.longitudePin).abs() > 1e-6 ||
      kecamatanPin != saatIni.kecamatanPin ||
      (alamatPetaPin ?? '') != (saatIni.alamatPetaPin ?? '');

  bool cocokDengan(SidikPemeriksaanLokasiFoto saatIni) =>
      idLaporan == saatIni.idLaporan &&
      !fotoBerubah(saatIni) &&
      !pinBerubah(saatIni);

  String? alasanPerluPeriksaUlang(SidikPemeriksaanLokasiFoto saatIni) {
    if (cocokDengan(saatIni)) return null;
    final ubahFoto = fotoBerubah(saatIni);
    final ubahPin = pinBerubah(saatIni);
    if (ubahFoto && ubahPin) {
      return 'Foto jarak jauh dan pin lokasi sampah berubah sejak pemeriksaan terakhir.';
    }
    if (ubahFoto) {
      return 'Foto jarak jauh (slot 1) berubah sejak pemeriksaan terakhir.';
    }
    if (ubahPin) {
      return 'Pin lokasi sampah berubah sejak pemeriksaan terakhir.';
    }
    return 'Data laporan berubah sejak pemeriksaan terakhir.';
  }
}

/// Hasil lengkap satu kali pemeriksaan lokasi foto jarak jauh melalui
/// Google Cloud Vision API.
///
/// Hanya bersifat bahan bantu untuk Admin; tidak pernah mengubah status
/// laporan, keputusan Admin, atau penjadwalan.
class HasilPemeriksaanLokasiFoto {
  const HasilPemeriksaanLokasiFoto({
    required this.status,
    required this.ringkasan,
    required this.alasan,
    required this.sidik,
    required this.diperiksaAtUtc,
    this.petunjuk = const <PetunjukLokasiVisual>[],
    this.teksMentahOcr = const <String>[],
    this.sumberAnalisis,
    this.atribusiGeocoding,
    this.catatanPencarianLokasi,
    this.kodeStatusHttp,
  });

  final StatusKecocokanLokasiFoto status;
  final String ringkasan;
  final String alasan;
  final SidikPemeriksaanLokasiFoto sidik;
  final DateTime diperiksaAtUtc;
  final List<PetunjukLokasiVisual> petunjuk;
  final List<String> teksMentahOcr;
  final String? sumberAnalisis;
  final String? atribusiGeocoding;
  final String? catatanPencarianLokasi;
  final int? kodeStatusHttp;

  bool get perluCobaLagi =>
      status == StatusKecocokanLokasiFoto.gagalMemeriksa ||
      status == StatusKecocokanLokasiFoto.layananBelumDikonfigurasi;
}
