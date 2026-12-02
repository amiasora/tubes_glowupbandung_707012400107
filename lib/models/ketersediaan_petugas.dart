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
