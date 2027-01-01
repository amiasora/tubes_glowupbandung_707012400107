enum HariKetersediaan {
  senin('Senin', 'Sen'),
  selasa('Selasa', 'Sel'),
  rabu('Rabu', 'Rab'),
  kamis('Kamis', 'Kam'),
  jumat('Jumat', 'Jum'),
  sabtu('Sabtu', 'Sab'),
  minggu('Minggu', 'Min');

  const HariKetersediaan(this.nama, this.singkat);

  final String nama;
  final String singkat;

  static HariKetersediaan dariDatabase(String nilai) => values.firstWhere(
    (item) => item.nama == nilai,
    orElse: () => throw FormatException('Hari "$nilai" tidak valid.'),
  );

  static HariKetersediaan dariTanggalWib(DateTime waktuWib) =>
      values[waktuWib.weekday - 1];
}

/// Kebutuhan slot mingguan per 1 jam untuk sebuah rentang waktu jadwal (WIB).
class KebutuhanSlotWib {
  const KebutuhanSlotWib({
    required this.hari,
    required this.jamMulai,
    required this.lintasHari,
  });

  final HariKetersediaan hari;
  final List<int> jamMulai;
  final bool lintasHari;

  List<String> get labelSlot =>
      jamMulai.map(SlotKetersediaan.labelRentang).toList(growable: false);
}

/// Menghitung hari WIB dan daftar jam mulai slot 1 jam yang dibutuhkan untuk
/// rentang `[mulaiUtc, selesaiUtc)`.
///
/// Contoh: `09.00–11.00 WIB` membutuhkan jam mulai `[9, 10]`
/// (`09.00–10.00` dan `10.00–11.00`).
KebutuhanSlotWib hitungKebutuhanSlotWib(
  DateTime mulaiUtc,
  DateTime selesaiUtc,
) {
  final mulaiWib = mulaiUtc.toUtc().add(const Duration(hours: 7));
  final selesaiWib = selesaiUtc.toUtc().add(const Duration(hours: 7));
  final hari = HariKetersediaan.dariTanggalWib(mulaiWib);

  final akhirHariWib = DateTime.utc(
    mulaiWib.year,
    mulaiWib.month,
    mulaiWib.day,
  ).add(const Duration(days: 1));
  final lintasHari = selesaiWib.isAfter(akhirHariWib);

  final jam = <int>[];
  var kursor = DateTime.utc(
    mulaiWib.year,
    mulaiWib.month,
    mulaiWib.day,
    mulaiWib.hour,
  );
  final batas = lintasHari ? akhirHariWib : selesaiWib;
  while (kursor.isBefore(batas)) {
    jam.add(kursor.hour);
    kursor = kursor.add(const Duration(hours: 1));
  }

  return KebutuhanSlotWib(
    hari: hari,
    jamMulai: List<int>.unmodifiable(jam),
    lintasHari: lintasHari,
  );
}

/// Slot per satu jam pada pola ketersediaan mingguan Petugas.
class SlotKetersediaan {
  const SlotKetersediaan({
    required this.idKetersediaan,
    required this.kodePegawai,
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.diperbaruiAtUtc,
  });

  /// Jam operasional baku yang ditampilkan di UI (06.00–07.00 s.d. 21.00–22.00).
  static const List<int> daftarJamOperasional = [
    6,
    7,
    8,
    9,
    10,
    11,
    12,
    13,
    14,
    15,
    16,
    17,
    18,
    19,
    20,
    21,
  ];

  static String formatJamDb(int jam) => '${jam.toString().padLeft(2, '0')}:00';

  static String formatJamTampil(int jam) =>
      '${jam.toString().padLeft(2, '0')}.00';

  static String labelRentang(int jamMulai) =>
      '${formatJamTampil(jamMulai)}–${formatJamTampil(jamMulai + 1)}';

  factory SlotKetersediaan.fromMap(Map<String, Object?> row) =>
      SlotKetersediaan(
        idKetersediaan: row['id_ketersediaan'] as int,
        kodePegawai: row['kode_pegawai'] as String,
        hari: HariKetersediaan.dariDatabase(row['hari'] as String),
        jamMulai: row['jam_mulai'] as String,
        jamSelesai: row['jam_selesai'] as String,
        diperbaruiAtUtc: DateTime.parse(row['diperbarui_at_utc'] as String),
      );

  final int idKetersediaan;
  final String kodePegawai;
  final HariKetersediaan hari;
  final String jamMulai;
  final String jamSelesai;
  final DateTime diperbaruiAtUtc;

  int get jamMulaiAngka => int.parse(jamMulai.substring(0, 2));

  String get label =>
      '${jamMulai.replaceAll(':', '.')}–${jamSelesai.replaceAll(':', '.')}';
}

/// Pilihan status ketersediaan yang dikirim server pada `GET /api/petugas/ketersediaan`.
class PilihanStatusKetersediaanApi {
  const PilihanStatusKetersediaanApi({
    required this.kode,
    required this.label,
    this.deskripsi,
  });

  final String kode;
  final String label;
  final String? deskripsi;

  static String formatLabelFallback(String kode) {
    final bersih = kode.trim();
    if (bersih.isEmpty) return 'Belum tercatat';
    return switch (bersih.toLowerCase()) {
      'tersedia' => 'Tersedia',
      'tidak_tersedia' => 'Tidak Tersedia',
      'cuti' => 'Cuti',
      'izin' => 'Izin',
      'sakit' => 'Sakit',
      'sedang_bertugas' => 'Sedang Bertugas',
      'nonaktif' => 'Nonaktif',
      _ => bersih
          .split(RegExp(r'[_\-\s]+'))
          .where((kata) => kata.isNotEmpty)
          .map(
            (kata) =>
                '${kata[0].toUpperCase()}${kata.substring(1).toLowerCase()}',
          )
          .join(' '),
    };
  }
}

/// Data profil & status ketersediaan Petugas mode API (`GET/PUT /api/petugas/ketersediaan`).
class KetersediaanPetugasApi {
  const KetersediaanPetugasApi({
    required this.nama,
    required this.statusKetersediaan,
    this.userId,
    this.email,
    this.kodePegawai,
    this.peranOperasional,
    this.peranOperasionalLabel,
    this.aktif = true,
    this.statusKetersediaanLabel,
    this.catatanKetersediaan = '',
    this.jumlahPenugasanAktif = 0,
    this.pilihanStatus = const <PilihanStatusKetersediaanApi>[],
    this.polaMingguan = const <HariKetersediaan, List<int>>{},
    this.mendukungKetersediaanMingguan = false,
    this.polaMingguanTersimpan = false,
    this.zonaWaktu = 'Asia/Jakarta',
    this.daftarHari = const <String>[
      'senin',
      'selasa',
      'rabu',
      'kamis',
      'jumat',
      'sabtu',
      'minggu',
    ],
    this.totalSlotMingguan,
    this.diperbaruiAtUtc,
  });

  final int? userId;
  final String nama;
  final String? email;
  final String? kodePegawai;
  final String? peranOperasional;
  final String? peranOperasionalLabel;
  final bool aktif;
  final String statusKetersediaan;
  final String? statusKetersediaanLabel;
  final String catatanKetersediaan;
  final int jumlahPenugasanAktif;
  final List<PilihanStatusKetersediaanApi> pilihanStatus;
  final Map<HariKetersediaan, List<int>> polaMingguan;
  final bool mendukungKetersediaanMingguan;
  final bool polaMingguanTersimpan;
  final String zonaWaktu;
  final List<String> daftarHari;
  final int? totalSlotMingguan;
  final DateTime? diperbaruiAtUtc;

  /// Alias kompatibilitas dengan kode lama.
  bool get mendukungPolaMingguan => mendukungKetersediaanMingguan;

  int get jumlahSlotMingguanAktif =>
      totalSlotMingguan ??
      polaMingguan.values.fold<int>(0, (total, jam) => total + jam.length);

  /// `true` bila backend mendukung ketersediaan mingguan, tetapi petugas
  /// belum pernah menyimpan pola (`ketersediaan_mingguan == null`).
  bool get belumPernahIsiPolaMingguan =>
      mendukungKetersediaanMingguan && !polaMingguanTersimpan;

  /// `true` bila petugas sengaja menyimpan pola kosong (`{}` / 0 jam aktif).
  bool get sengajaTanpaJamAktif =>
      mendukungKetersediaanMingguan &&
      polaMingguanTersimpan &&
      jumlahSlotMingguanAktif == 0;

  static String ringkasRentangJam(Iterable<int> jamSet) {
    final urut = jamSet.toSet().toList()..sort();
    if (urut.isEmpty) return 'Libur';
    final rentang = <String>[];
    var awal = urut.first;
    var sebelum = urut.first;
    for (var i = 1; i < urut.length; i++) {
      if (urut[i] == sebelum + 1) {
        sebelum = urut[i];
      } else {
        rentang.add(
          '${SlotKetersediaan.formatJamTampil(awal)}–${SlotKetersediaan.formatJamTampil(sebelum + 1)}',
        );
        awal = urut[i];
        sebelum = urut[i];
      }
    }
    rentang.add(
      '${SlotKetersediaan.formatJamTampil(awal)}–${SlotKetersediaan.formatJamTampil(sebelum + 1)}',
    );
    return rentang.join(', ');
  }

  String get labelStatusAktif {
    for (final item in pilihanStatus) {
      if (item.kode == statusKetersediaan) return item.label;
    }
    final eksplisit = statusKetersediaanLabel?.trim() ?? '';
    if (eksplisit.isNotEmpty) return eksplisit;
    return PilihanStatusKetersediaanApi.formatLabelFallback(statusKetersediaan);
  }

  String get labelPeranTampil {
    final eksplisit = peranOperasionalLabel?.trim() ?? '';
    if (eksplisit.isNotEmpty) return eksplisit;
    final kode = peranOperasional?.trim().toLowerCase() ?? '';
    return switch (kode) {
      'driver' => 'Driver',
      'petugas_angkut' => 'Petugas Angkut',
      '' => 'Belum tercatat',
      _ => PilihanStatusKetersediaanApi.formatLabelFallback(kode),
    };
  }

  KetersediaanPetugasApi copyWith({
    List<PilihanStatusKetersediaanApi>? pilihanStatus,
    Map<HariKetersediaan, List<int>>? polaMingguan,
    bool? mendukungKetersediaanMingguan,
    bool? polaMingguanTersimpan,
    String? zonaWaktu,
    List<String>? daftarHari,
    int? totalSlotMingguan,
  }) {
    return KetersediaanPetugasApi(
      userId: userId,
      nama: nama,
      email: email,
      kodePegawai: kodePegawai,
      peranOperasional: peranOperasional,
      peranOperasionalLabel: peranOperasionalLabel,
      aktif: aktif,
      statusKetersediaan: statusKetersediaan,
      statusKetersediaanLabel: statusKetersediaanLabel,
      catatanKetersediaan: catatanKetersediaan,
      jumlahPenugasanAktif: jumlahPenugasanAktif,
      pilihanStatus: pilihanStatus ?? this.pilihanStatus,
      polaMingguan: polaMingguan ?? this.polaMingguan,
      mendukungKetersediaanMingguan:
          mendukungKetersediaanMingguan ?? this.mendukungKetersediaanMingguan,
      polaMingguanTersimpan:
          polaMingguanTersimpan ?? this.polaMingguanTersimpan,
      zonaWaktu: zonaWaktu ?? this.zonaWaktu,
      daftarHari: daftarHari ?? this.daftarHari,
      totalSlotMingguan: totalSlotMingguan ?? this.totalSlotMingguan,
      diperbaruiAtUtc: diperbaruiAtUtc,
    );
  }
}
