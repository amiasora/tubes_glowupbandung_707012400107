import 'dart:async';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/referensi_laporan.dart';
import '../models/titik_laporan.dart';
import '../services/gub_api_service.dart';
import '../services/layanan_foto.dart';
import '../services/layanan_kamera.dart';
import '../services/pemeriksaan_foto.dart';
import '../services/sesi_akun.dart';

const _tetap = Object();

/// Jumlah slot bukti foto pada satu laporan.
const jumlahSlotFoto = 3;

/// Panduan pengambilan untuk tiap slot.
const panduanSlotFoto = <({String judul, String panduan})>[
  (
    judul: 'Area dari jarak jauh',
    panduan: 'Perlihatkan lingkungan sekitar dan patokan lokasi.',
  ),
  (
    judul: 'Sudut lain',
    panduan: 'Perlihatkan kondisi sampah dari arah yang berbeda.',
  ),
  (
    judul: 'Detail sampah',
    panduan: 'Perlihatkan kondisi sampah dari dekat dan jarak aman.',
  ),
];

/// Keadaan satu slot foto. Pesan ditempatkan pada slot yang bermasalah agar
/// Warga cukup memperbaiki slot tersebut.
class SlotFoto {
  const SlotFoto({
    this.foto,
    this.memproses = false,
    this.memuatLokasi = false,
    this.pesan,
    this.pesanLokasi,
    this.pesanMirip,
  });

  final FotoLaporan? foto;
  final bool memproses;
  final bool memuatLokasi;
  final String? pesan;
  final String? pesanLokasi;
  final String? pesanMirip;

  bool get siap => foto != null && pesanMirip == null;
  bool get sibuk => memproses || memuatLokasi;

  SlotFoto copyWith({
    Object? foto = _tetap,
    bool? memproses,
    bool? memuatLokasi,
    Object? pesan = _tetap,
    Object? pesanLokasi = _tetap,
    Object? pesanMirip = _tetap,
  }) => SlotFoto(
    foto: identical(foto, _tetap) ? this.foto : foto as FotoLaporan?,
    memproses: memproses ?? this.memproses,
    memuatLokasi: memuatLokasi ?? this.memuatLokasi,
    pesan: identical(pesan, _tetap) ? this.pesan : pesan as String?,
    pesanLokasi: identical(pesanLokasi, _tetap)
        ? this.pesanLokasi
        : pesanLokasi as String?,
    pesanMirip: identical(pesanMirip, _tetap)
        ? this.pesanMirip
        : pesanMirip as String?,
  );
}

class BuatLaporanState {
  BuatLaporanState({
    required this.idWarga,
    required this.kunciKirim,
    this.namaWarga = '',
    List<KategoriLaporan> daftarKategori = const [],
    List<JenisSampah> daftarJenisSampah = const [],
    this.deskripsiLaporan = '',
    this.deskripsiLokasi = '',
    this.idKategori,
    Set<int> jenisDipilih = const <int>{},
    List<SlotFoto> slotFoto = const [SlotFoto(), SlotFoto(), SlotFoto()],
    this.lokasi,
    this.referensiSiap = false,
    this.memuatReferensi = false,
    this.menyimpan = false,
    this.pesanError,
    Map<String, List<String>> fieldErrors = const <String, List<String>>{},
    this.sesiDitolak = false,
    this.modeApi = false,
    this.hasilSimpan,
  }) : daftarKategori = List<KategoriLaporan>.unmodifiable(daftarKategori),
       daftarJenisSampah = List<JenisSampah>.unmodifiable(daftarJenisSampah),
       jenisDipilih = Set<int>.unmodifiable(jenisDipilih),
       slotFoto = List<SlotFoto>.unmodifiable(slotFoto),
       fieldErrors = Map<String, List<String>>.unmodifiable(fieldErrors);

  final int idWarga;
  final String kunciKirim;
  final String namaWarga;
  final List<KategoriLaporan> daftarKategori;
  final List<JenisSampah> daftarJenisSampah;
  final String deskripsiLaporan;
  final String deskripsiLokasi;
  final int? idKategori;
  final Set<int> jenisDipilih;
  final List<SlotFoto> slotFoto;
  final TitikLaporan? lokasi;
  final bool referensiSiap;
  final bool memuatReferensi;
  final bool menyimpan;
  final String? pesanError;
  final Map<String, List<String>> fieldErrors;
  final bool sesiDitolak;
  final bool modeApi;
  final LaporanSampah? hasilSimpan;

  /// Foto yang sudah terisi, berurutan menurut slot.
  List<FotoLaporan> get foto => [
    for (final slot in slotFoto)
      if (slot.foto != null) slot.foto!,
  ];

  int get jumlahFotoSiap => slotFoto.where((slot) => slot.siap).length;

  /// Pemrosesan foto tidak mengunci formulir; hanya pengiriman yang menunggu.
  bool get memprosesFoto => slotFoto.any((slot) => slot.sibuk);

  bool get sibuk => memuatReferensi || menyimpan;

  /// Hal yang masih perlu dilengkapi sebelum laporan dapat dikirim.
  List<String> get kekurangan {
    final daftar = <String>[];
    if (lokasi == null) daftar.add('Pilih dan konfirmasi titik lokasi sampah.');
    if (idKategori == null) daftar.add('Pilih kategori laporan.');
    if (jenisDipilih.isEmpty) daftar.add('Pilih minimal satu jenis sampah.');
    final panjang = deskripsiLaporan.trim().runes.length;
    if (panjang < 10) {
      daftar.add('Isi deskripsi laporan minimal 10 karakter.');
    }
    final kosong = [
      for (var i = 0; i < slotFoto.length; i++)
        if (slotFoto[i].foto == null) i + 1,
    ];
    if (kosong.isNotEmpty) {
      daftar.add('Ambil Foto ${kosong.join(' dan ')}.');
    }
    for (var i = 0; i < slotFoto.length; i++) {
      if (slotFoto[i].pesanMirip != null) {
        daftar.add('Ganti Foto ${i + 1}: terlalu mirip dengan foto lain.');
      }
    }
    if (memprosesFoto) daftar.add('Tunggu pemeriksaan foto selesai.');
    return daftar;
  }

  String? get pesanValidasi {
    if (!referensiSiap || namaWarga.trim().isEmpty) {
      return 'Data pilihan belum siap. Muat ulang terlebih dahulu.';
    }

    final panjangDeskripsi = deskripsiLaporan.trim().runes.length;
    if (panjangDeskripsi < 10 || panjangDeskripsi > 2000) {
      return 'Deskripsi laporan harus berisi 10 sampai 2.000 karakter.';
    }
    if (memprosesFoto) {
      return 'Foto sedang diperiksa. Tunggu sebentar.';
    }
    if (slotFoto.any((slot) => slot.foto == null)) {
      return 'Ambil ketiga foto laporan. $jumlahFotoSiap dari 3 foto siap.';
    }
    for (var i = 0; i < slotFoto.length; i++) {
      final mirip = slotFoto[i].pesanMirip;
      if (mirip != null) return mirip;
    }
    if (idKategori == null ||
        !daftarKategori.any(
          (item) => item.idKategori == idKategori && item.aktif,
        )) {
      return 'Pilih kategori laporan yang tersedia.';
    }

    final jenisAktif = daftarJenisSampah
        .where((item) => item.aktif)
        .map((item) => item.idJenis)
        .toSet();
    if (jenisDipilih.isEmpty || !jenisDipilih.every(jenisAktif.contains)) {
      return 'Pilih minimal satu jenis sampah yang tersedia.';
    }
    if (lokasi == null) {
      return 'Pilih dan konfirmasi titik lokasi kejadian.';
    }

    final panjangLokasi = deskripsiLokasi.trim().runes.length;
    if (panjangLokasi != 0 && (panjangLokasi < 5 || panjangLokasi > 500)) {
      return 'Jika diisi, patokan harus berisi 5 sampai 500 karakter.';
    }
    return null;
  }

  bool get bolehKirim => !sibuk && hasilSimpan == null && pesanValidasi == null;

  // Penanda _tetap membedakan nilai yang tidak diubah dan nilai
  // nullable yang sengaja dikosongkan, misalnya lokasi: null.
  BuatLaporanState copyWith({
    String? namaWarga,
    List<KategoriLaporan>? daftarKategori,
    List<JenisSampah>? daftarJenisSampah,
    String? deskripsiLaporan,
    String? deskripsiLokasi,
    Object? idKategori = _tetap,
    Set<int>? jenisDipilih,
    List<SlotFoto>? slotFoto,
    Object? lokasi = _tetap,
    bool? referensiSiap,
    bool? memuatReferensi,
    bool? menyimpan,
    Object? pesanError = _tetap,
    Map<String, List<String>>? fieldErrors,
    bool? sesiDitolak,
    bool? modeApi,
    Object? hasilSimpan = _tetap,
  }) {
    return BuatLaporanState(
      idWarga: idWarga,
      kunciKirim: kunciKirim,
      namaWarga: namaWarga ?? this.namaWarga,
      daftarKategori: daftarKategori ?? this.daftarKategori,
      daftarJenisSampah: daftarJenisSampah ?? this.daftarJenisSampah,
      deskripsiLaporan: deskripsiLaporan ?? this.deskripsiLaporan,
      deskripsiLokasi: deskripsiLokasi ?? this.deskripsiLokasi,
      idKategori: identical(idKategori, _tetap)
          ? this.idKategori
          : idKategori as int?,
      jenisDipilih: jenisDipilih ?? this.jenisDipilih,
      slotFoto: slotFoto ?? this.slotFoto,
      lokasi: identical(lokasi, _tetap) ? this.lokasi : lokasi as TitikLaporan?,
      referensiSiap: referensiSiap ?? this.referensiSiap,
      memuatReferensi: memuatReferensi ?? this.memuatReferensi,
      menyimpan: menyimpan ?? this.menyimpan,
      pesanError: identical(pesanError, _tetap)
          ? this.pesanError
          : pesanError as String?,
      fieldErrors: fieldErrors ?? this.fieldErrors,
      sesiDitolak: sesiDitolak ?? this.sesiDitolak,
      modeApi: modeApi ?? this.modeApi,
      hasilSimpan: identical(hasilSimpan, _tetap)
          ? this.hasilSimpan
          : hasilSimpan as LaporanSampah?,
    );
  }
}

class BuatLaporanCubit extends Cubit<BuatLaporanState> {
  BuatLaporanCubit({
    required int idWarga,
    DatabaseHelper? databaseHelper,
    GubApiService? apiService,
    String? tokenApi,
    String? namaWargaApi,
    LayananFoto? layananFoto,
    LayananPosisiPengambilan? layananPosisi,
    Future<String?> Function(double latitude, double longitude)? cariKeterangan,
    DateTime Function()? sekarang,
  }) : _database = databaseHelper ?? DatabaseHelper.instance,
       _api = apiService ?? GubApiService.instance,
       _tokenApiOverride = tokenApi,
       _namaWargaApiOverride = namaWargaApi,
       _pakaiModeApi =
           databaseHelper == null &&
           ((tokenApi != null && tokenApi.isNotEmpty) ||
               (SesiAkun.aktif?.modeApi == true)),
       _layananFoto = layananFoto ?? const LayananFoto(),
       _posisi = layananPosisi ?? const LayananPosisiPerangkat(),
       _cariKeterangan = cariKeterangan ?? cariKeteranganLokasiFoto,
       _sekarang = sekarang ?? DateTime.now,
       super(
         BuatLaporanState(
           idWarga: idWarga,
           kunciKirim: _buatKunciKirim(),
           namaWarga:
               namaWargaApi ??
               ((databaseHelper == null && SesiAkun.aktif?.modeApi == true)
                   ? (SesiAkun.aktif?.nama ?? '')
                   : ''),
           modeApi:
               databaseHelper == null &&
               ((tokenApi != null && tokenApi.isNotEmpty) ||
                   (SesiAkun.aktif?.modeApi == true)),
         ),
       );

  /// Jeda terlama antara jepretan dan posisi yang dipakai sebagai lokasi foto.
  static const toleransiPosisi = Duration(minutes: 2);

  /// Batas waktu untuk mencoba ulang lokasi sebuah foto.
  static const batasCobaLagiLokasi = Duration(minutes: 15);

  /// Foto kamera boleh lebih besar dari 2 MB sebelum dikompres.
  static const batasMasukanKameraByte = 12 * 1000 * 1000;

  final DatabaseHelper _database;
  final GubApiService _api;
  final String? _tokenApiOverride;
  final String? _namaWargaApiOverride;
  final bool _pakaiModeApi;
  final LayananFoto _layananFoto;
  final LayananPosisiPengambilan _posisi;
  final Future<String?> Function(double latitude, double longitude)
  _cariKeterangan;
  final DateTime Function() _sekarang;
  Object? _galatTerakhir;
  final _nomorSlot = List<int>.filled(jumlahSlotFoto, 0);

  String? get _tokenAktif => _tokenApiOverride ?? SesiAkun.aktif?.token;

  String get _namaWargaAktif {
    final override = _namaWargaApiOverride?.trim();
    if (override != null && override.isNotEmpty) return override;
    final sesi = SesiAkun.aktif?.nama.trim();
    if (sesi != null && sesi.isNotEmpty) return sesi;
    return 'Warga';
  }

  // Dapat diperiksa melalui debugger tanpa menampilkan SQL kepada pengguna.
  Object? get galatTerakhir => _galatTerakhir;

  bool get _bolehUbah => !state.sibuk && state.hasilSimpan == null;

  Future<void> muatReferensi() async {
    if (isClosed || state.sibuk || state.hasilSimpan != null) return;

    _galatTerakhir = null;
    emit(
      state.copyWith(
        memuatReferensi: true,
        referensiSiap: false,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
        sesiDitolak: false,
      ),
    );

    if (_pakaiModeApi) {
      await _muatReferensiApi();
      return;
    }

    try {
      final kategori = await _database.ambilKategoriAktif();
      final jenis = await _database.ambilJenisSampahAktif();
      final warga = await _database.ambilWargaAktif();

      Map<String, Object?>? pemilik;
      for (final item in warga) {
        if (item['id_warga'] == state.idWarga) {
          pemilik = item;
          break;
        }
      }

      if (pemilik == null) {
        throw StateError('Akun warga tidak tersedia atau tidak aktif.');
      }
      if (kategori.isEmpty || jenis.isEmpty) {
        throw StateError('Kategori atau jenis sampah belum tersedia.');
      }
      if (isClosed) return;

      final kategoriMasihAda = kategori.any(
        (item) => item.idKategori == state.idKategori,
      );
      final jenisTersedia = jenis.map((item) => item.idJenis).toSet();

      emit(
        state.copyWith(
          namaWarga: pemilik['nama'] as String,
          daftarKategori: kategori,
          daftarJenisSampah: jenis,
          idKategori: kategoriMasihAda ? state.idKategori : null,
          jenisDipilih: state.jenisDipilih.where(jenisTersedia.contains).toSet(),
          memuatReferensi: false,
          referensiSiap: true,
          pesanError: null,
        ),
      );
    } catch (galat) {
      if (isClosed) return;
      emit(
        state.copyWith(
          memuatReferensi: false,
          referensiSiap: false,
          pesanError: _pesanGalat(
            galat,
            'Data pilihan belum dapat dimuat. Coba muat ulang.',
          ),
        ),
      );
    }
  }

  Future<void> _muatReferensiApi() async {
    final token = _tokenAktif;
    if (token == null || token.isEmpty) {
      emit(
        state.copyWith(
          memuatReferensi: false,
          referensiSiap: false,
          sesiDitolak: true,
          pesanError: 'Sesi telah berakhir. Silakan masuk kembali.',
        ),
      );
      return;
    }

    try {
      final ref = await _api.ambilReferensiLaporan(token: token);
      if (ref.kategori.isEmpty || ref.jenisSampah.isEmpty) {
        throw StateError('Kategori atau jenis sampah dari server belum tersedia.');
      }
      if (isClosed) return;

      final kategoriMasihAda = ref.kategori.any(
        (item) => item.idKategori == state.idKategori,
      );
      final jenisTersedia = ref.jenisSampah.map((item) => item.idJenis).toSet();

      emit(
        state.copyWith(
          namaWarga: _namaWargaAktif,
          daftarKategori: ref.kategori,
          daftarJenisSampah: ref.jenisSampah,
          idKategori: kategoriMasihAda ? state.idKategori : null,
          jenisDipilih: state.jenisDipilih.where(jenisTersedia.contains).toSet(),
          memuatReferensi: false,
          referensiSiap: true,
          pesanError: null,
          sesiDitolak: false,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed) return;
      _galatTerakhir = galat;
      emit(
        state.copyWith(
          memuatReferensi: false,
          referensiSiap: false,
          sesiDitolak: galat.isUnauthenticated,
          pesanError: galat.message,
        ),
      );
    } catch (galat) {
      if (isClosed) return;
      emit(
        state.copyWith(
          memuatReferensi: false,
          referensiSiap: false,
          pesanError: _pesanGalat(
            galat,
            'Data pilihan dari server belum dapat dimuat. Coba muat ulang.',
          ),
        ),
      );
    }
  }

  void ubahDeskripsi(String nilai) {
    if (isClosed || !_bolehUbah || nilai == state.deskripsiLaporan) return;
    emit(
      state.copyWith(
        deskripsiLaporan: nilai,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void ubahDeskripsiLokasi(String nilai) {
    if (isClosed || !_bolehUbah || nilai == state.deskripsiLokasi) return;
    emit(
      state.copyWith(
        deskripsiLokasi: nilai,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void pilihKategori(int? idKategori) {
    if (isClosed || !_bolehUbah) return;
    if (idKategori != null &&
        !state.daftarKategori.any(
          (item) => item.idKategori == idKategori && item.aktif,
        )) {
      emit(state.copyWith(pesanError: 'Kategori tidak tersedia.'));
      return;
    }
    emit(
      state.copyWith(
        idKategori: idKategori,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void ubahJenisSampah(int idJenis, bool dipilih) {
    if (isClosed || !_bolehUbah) return;
    if (!state.daftarJenisSampah.any(
      (item) => item.idJenis == idJenis && item.aktif,
    )) {
      emit(state.copyWith(pesanError: 'Jenis sampah tidak tersedia.'));
      return;
    }

    final pilihan = Set<int>.of(state.jenisDipilih);
    if (dipilih) {
      pilihan.add(idJenis);
    } else {
      pilihan.remove(idJenis);
    }
    emit(
      state.copyWith(
        jenisDipilih: pilihan,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void tetapkanLokasi(TitikLaporan lokasi) {
    if (isClosed || !_bolehUbah) return;
    emit(
      state.copyWith(
        lokasi: lokasi,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void hapusLokasi() {
    if (isClosed || !_bolehUbah) return;
    emit(
      state.copyWith(
        lokasi: null,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  bool _slotValid(int slot) => slot >= 1 && slot <= jumlahSlotFoto;

  bool get _bolehUbahFoto => !state.menyimpan && state.hasilSimpan == null;

  void _ubahSlot(int slot, SlotFoto Function(SlotFoto lama) ubah) {
    if (isClosed) return;
    final daftar = List<SlotFoto>.of(state.slotFoto);
    daftar[slot - 1] = ubah(daftar[slot - 1]);
    emit(state.copyWith(slotFoto: daftar));
  }

  /// Menerima hasil kamera untuk satu slot. Hanya slot tersebut yang diganti;
  /// slot lain tidak berubah. Jika pemrosesan gagal, foto lama tetap dipakai.
  Future<void> terimaFotoKamera(int slot, HasilKamera hasil) async {
    if (isClosed || !_slotValid(slot) || !_bolehUbahFoto) return;
    if (state.slotFoto[slot - 1].sibuk) return;

    final nomor = ++_nomorSlot[slot - 1];
    _ubahSlot(
      slot,
      (lama) =>
          lama.copyWith(memproses: true, pesan: null, pesanLokasi: null),
    );

    try {
      final lokasiMenunggu = _tungguLokasi(hasil);
      final foto = await PemeriksaanFoto.siapkan(
        namaBerkas: hasil.namaBerkas,
        bytes: hasil.bytes,
        batasMasukanByte: batasMasukanKameraByte,
      );
      final lokasi = await lokasiMenunggu;

      final posisi = lokasi.posisi;
      final selisih = posisi?.waktuUtc.difference(hasil.diambilAtUtc).abs();
      final posisiSah = posisi != null && selisih! <= toleransiPosisi;
      final alasan = posisiSah
          ? null
          : (lokasi.alasan ??
                (posisi == null
                    ? AlasanPosisiGagal.tidakTersedia
                    : AlasanPosisiGagal.kedaluwarsa));
      final keterangan = posisiSah
          ? await _cariKeterangan(posisi.latitude, posisi.longitude)
          : null;

      final metadata = MetadataPengambilan.kamera(
        slot: slot,
        diambilAtUtc: hasil.diambilAtUtc,
        latitude: posisiSah ? posisi.latitude : null,
        longitude: posisiSah ? posisi.longitude : null,
        akurasiMeter: posisiSah ? posisi.akurasiMeter : null,
        keteranganLokasi: keterangan,
      );
      final lengkap = PemeriksaanFoto.denganMetadata(foto, metadata);
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;

      final daftar = List<SlotFoto>.of(state.slotFoto);
      for (var i = 0; i < daftar.length; i++) {
        if (i == slot - 1) {
          daftar[i] = daftar[i].copyWith(
            foto: lengkap,
            memproses: false,
            pesan: null,
            pesanLokasi: alasan?.pesan,
            pesanMirip: null,
          );
        } else if (state.fieldErrors.isNotEmpty) {
          daftar[i] = daftar[i].copyWith(pesan: null);
        }
      }
      emit(
        state.copyWith(
          slotFoto: daftar,
          pesanError: null,
          fieldErrors: const <String, List<String>>{},
        ),
      );
      await _periksaKemiripan();
    } catch (galat) {
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      _galatTerakhir = galat;
      _ubahSlot(
        slot,
        (lama) => lama.copyWith(
          memproses: false,
          pesan: galat is FormatException
              ? galat.message
              : 'Foto belum dapat disiapkan. Ambil ulang foto ini.',
        ),
      );
    }
  }

  /// Memilih satu foto dari galeri untuk slot tertentu. Foto galeri tidak
  /// diberi waktu atau koordinat pengambilan yang tidak tersedia.
  Future<void> pilihFotoGaleri(int slot) async {
    if (isClosed || !_slotValid(slot) || !_bolehUbahFoto) return;
    if (state.slotFoto[slot - 1].sibuk) return;

    final nomor = ++_nomorSlot[slot - 1];
    _ubahSlot(
      slot,
      (lama) => lama.copyWith(memproses: true, pesan: null, pesanLokasi: null),
    );
    try {
      final pilihan = await _layananFoto.pilihFoto(kapasitasTersisa: 1);
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      if (pilihan.isEmpty) {
        _ubahSlot(slot, (lama) => lama.copyWith(memproses: false));
        return;
      }
      await _simpanFotoGaleri(slot, nomor, pilihan.first);
    } catch (galat) {
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      _galatTerakhir = galat;
      _ubahSlot(
        slot,
        (lama) => lama.copyWith(
          memproses: false,
          pesan: galat is FormatException
              ? galat.message
              : 'Foto galeri belum dapat dibuka. Pilih ulang berkasnya.',
        ),
      );
    }
  }

  /// Menerima foto galeri yang sudah disiapkan untuk satu slot (berguna untuk
  /// pengujian maupun alur galeri tanpa pemilih berkas sistem).
  Future<void> terimaFotoGaleri(int slot, FotoLaporan foto) async {
    if (isClosed || !_slotValid(slot) || !_bolehUbahFoto) return;
    if (state.slotFoto[slot - 1].sibuk) return;

    final nomor = ++_nomorSlot[slot - 1];
    _ubahSlot(
      slot,
      (lama) => lama.copyWith(memproses: true, pesan: null, pesanLokasi: null),
    );
    await _simpanFotoGaleri(slot, nomor, foto);
  }

  Future<void> _simpanFotoGaleri(
    int slot,
    int nomor,
    FotoLaporan foto,
  ) async {
    final lengkap = PemeriksaanFoto.denganMetadata(
      foto,
      MetadataPengambilan.galeri(slot: slot),
    );
    if (isClosed || nomor != _nomorSlot[slot - 1]) return;
    final daftar = List<SlotFoto>.of(state.slotFoto);
    for (var i = 0; i < daftar.length; i++) {
      if (i == slot - 1) {
        daftar[i] = daftar[i].copyWith(
          foto: lengkap,
          memproses: false,
          pesan: null,
          pesanLokasi: null,
          pesanMirip: null,
        );
      } else if (state.fieldErrors.isNotEmpty) {
        daftar[i] = daftar[i].copyWith(pesan: null);
      }
    }
    emit(
      state.copyWith(
        slotFoto: daftar,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
    await _periksaKemiripan();
  }

  Future<LokasiPengambilan> _tungguLokasi(HasilKamera hasil) =>
      hasil.lokasi.timeout(
        const Duration(seconds: 20),
        onTimeout: () => (posisi: null, alasan: AlasanPosisiGagal.habisWaktu),
      );

  /// Mencoba lagi lokasi pengambilan sebuah foto kamera. Hasilnya hanya
  /// diterima selama foto belum lama diambil; tidak pernah memakai pin laporan.
  Future<void> cobaLagiLokasi(int slot) async {
    if (isClosed || !_slotValid(slot) || !_bolehUbahFoto) return;
    final saatIni = state.slotFoto[slot - 1];
    final foto = saatIni.foto;
    final metadata = foto?.metadata;
    if (foto == null ||
        metadata == null ||
        metadata.asal != AsalFoto.kamera ||
        metadata.lokasiTersedia ||
        saatIni.sibuk) {
      return;
    }

    final diambil = metadata.diambilAtUtc!;
    if (_sekarang().toUtc().difference(diambil) > batasCobaLagiLokasi) {
      _ubahSlot(
        slot,
        (lama) => lama.copyWith(
          pesanLokasi:
              'Waktu jepretan sudah terlalu lama untuk mencatat lokasi. '
              'Ambil ulang foto ini.',
        ),
      );
      return;
    }

    final nomor = ++_nomorSlot[slot - 1];
    _ubahSlot(
      slot,
      (lama) => lama.copyWith(memuatLokasi: true, pesanLokasi: null),
    );
    try {
      final lokasi = await _posisi.cari();
      final posisi = lokasi.posisi;
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      if (posisi == null) {
        _ubahSlot(
          slot,
          (lama) => lama.copyWith(
            memuatLokasi: false,
            pesanLokasi: (lokasi.alasan ?? AlasanPosisiGagal.tidakTersedia)
                .pesan,
          ),
        );
        return;
      }
      final keterangan = await _cariKeterangan(
        posisi.latitude,
        posisi.longitude,
      );
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      final baru = PemeriksaanFoto.denganMetadata(
        foto,
        MetadataPengambilan.kamera(
          slot: slot,
          diambilAtUtc: diambil,
          latitude: posisi.latitude,
          longitude: posisi.longitude,
          akurasiMeter: posisi.akurasiMeter,
          keteranganLokasi: keterangan,
        ),
      );
      _ubahSlot(
        slot,
        (lama) =>
            lama.copyWith(foto: baru, memuatLokasi: false, pesanLokasi: null),
      );
      await _periksaKemiripan();
    } catch (galat) {
      if (isClosed || nomor != _nomorSlot[slot - 1]) return;
      _galatTerakhir = galat;
      _ubahSlot(
        slot,
        (lama) => lama.copyWith(
          memuatLokasi: false,
          pesanLokasi: AlasanPosisiGagal.tidakTersedia.pesan,
        ),
      );
    }
  }

  /// Membandingkan semua pasangan slot (1-2, 1-3, 2-3) pada citra tanpa
  /// stempel dan menandai kedua slot yang terlalu mirip.
  Future<void> _periksaKemiripan() async {
    if (isClosed) return;
    final terisi = <int>[
      for (var i = 0; i < state.slotFoto.length; i++)
        if (state.slotFoto[i].foto != null) i + 1,
    ];
    final daftarFoto = [
      for (final slot in terisi) state.slotFoto[slot - 1].foto!,
    ];
    final pesanPerSlot = <int, List<String>>{};

    if (daftarFoto.length >= 2) {
      final pasangan = await PemeriksaanFoto.bandingkan(daftarFoto);
      for (final item in pasangan) {
        if (!PemeriksaanFoto.terlaluMirip(item)) continue;
        final a = terisi[item.pertama - 1];
        final b = terisi[item.kedua - 1];
        final pesan = PemeriksaanFoto.pesanKemiripan(a, b);
        pesanPerSlot.putIfAbsent(a, () => []).add(pesan);
        pesanPerSlot.putIfAbsent(b, () => []).add(pesan);
      }
    }
    if (isClosed) return;

    // Foto lain mungkin berubah selama perbandingan; hasil lama dibuang.
    final terisiSekarang = <int>[
      for (var i = 0; i < state.slotFoto.length; i++)
        if (state.slotFoto[i].foto != null) i + 1,
    ];
    var sama = terisiSekarang.length == terisi.length;
    for (var i = 0; sama && i < terisi.length; i++) {
      sama =
          terisiSekarang[i] == terisi[i] &&
          state.slotFoto[terisi[i] - 1].foto?.hash == daftarFoto[i].hash;
    }
    if (!sama) return;

    final daftar = <SlotFoto>[
      for (var i = 0; i < state.slotFoto.length; i++)
        state.slotFoto[i].copyWith(pesanMirip: pesanPerSlot[i + 1]?.first),
    ];
    emit(state.copyWith(slotFoto: daftar));
  }

  Future<LaporanSampah?> kirim() async {
    if (isClosed || state.sibuk) return null;

    final form = state;
    if (form.hasilSimpan != null) return form.hasilSimpan;

    if (form.memprosesFoto) {
      emit(
        state.copyWith(pesanError: 'Foto sedang diperiksa. Tunggu sebentar.'),
      );
      return null;
    }

    // Validasi ulang kemiripan tepat sebelum kirim, termasuk setelah ada foto
    // yang diganti.
    if (form.slotFoto.every((slot) => slot.foto != null)) {
      try {
        await _periksaKemiripan();
      } catch (galat) {
        if (isClosed) return null;
        emit(
          state.copyWith(
            pesanError: _pesanGalat(
              galat,
              'Foto belum dapat diperiksa. Ambil ulang foto yang bermasalah.',
            ),
          ),
        );
        return null;
      }
      if (isClosed) return null;
    }

    final pesan = state.pesanValidasi;
    if (pesan != null) {
      emit(state.copyWith(pesanError: pesan));
      return null;
    }

    final saatKirim = state;
    final titik = saatKirim.lokasi!;
    final laporan = LaporanSampah(
      idWarga: saatKirim.idWarga,
      idKategori: saatKirim.idKategori!,
      deskripsiLaporan: saatKirim.deskripsiLaporan.trim(),
      deskripsiLokasi: saatKirim.deskripsiLokasi.trim().isEmpty
          ? (titik.alamatPeta ?? titik.kecamatan)
          : saatKirim.deskripsiLokasi.trim(),
      alamatPeta: titik.alamatPeta,
      kecamatan: titik.kecamatan,
      latitude: titik.latitude,
      longitude: titik.longitude,
      metodeLokasi: titik.metodeLokasi,
      lokasiDikonfirmasiAtUtc: titik.dikonfirmasiAtUtc,
      dibuatAtUtc: DateTime.now().toUtc(),
      kunciKirim: saatKirim.kunciKirim,
    );

    _galatTerakhir = null;
    final slotBersih = [
      for (final slot in state.slotFoto) slot.copyWith(pesan: null),
    ];
    emit(
      state.copyWith(
        slotFoto: slotBersih,
        menyimpan: true,
        pesanError: null,
        fieldErrors: const <String, List<String>>{},
        sesiDitolak: false,
      ),
    );

    if (_pakaiModeApi) {
      final token = _tokenAktif;
      if (token == null || token.isEmpty) {
        emit(
          state.copyWith(
            menyimpan: false,
            sesiDitolak: true,
            pesanError: 'Sesi telah berakhir. Silakan masuk kembali.',
          ),
        );
        return null;
      }

      try {
        final patokan = saatKirim.deskripsiLokasi.trim();
        final hasil = await _api.kirimLaporanWarga(
          token: token,
          idWarga: saatKirim.idWarga,
          kategoriId: saatKirim.idKategori!,
          jenisSampahIds: saatKirim.jenisDipilih.toList(growable: false),
          latitude: titik.latitude,
          longitude: titik.longitude,
          deskripsi: saatKirim.deskripsiLaporan.trim(),
          metodeLokasi: titik.metodeLokasi,
          waktuKonfirmasiLokasiUtc: titik.dikonfirmasiAtUtc,
          idempotencyKey: saatKirim.kunciKirim,
          kecamatan: titik.kecamatan,
          alamat: titik.alamatPeta,
          patokan: patokan.isEmpty ? null : patokan,
          foto: saatKirim.foto,
        );
        if (isClosed) return null;

        emit(
          state.copyWith(
            menyimpan: false,
            hasilSimpan: hasil,
            pesanError: null,
            fieldErrors: const <String, List<String>>{},
            sesiDitolak: false,
          ),
        );
        return hasil;
      } on ApiException catch (galat) {
        if (isClosed) return null;
        _galatTerakhir = galat;
        final slotDiperbarui = List<SlotFoto>.of(state.slotFoto);
        for (final entry in galat.slotErrors.entries) {
          final idx = entry.key - 1;
          if (idx >= 0 && idx < slotDiperbarui.length) {
            slotDiperbarui[idx] = slotDiperbarui[idx].copyWith(
              pesan: entry.value,
            );
          }
        }
        emit(
          state.copyWith(
            slotFoto: slotDiperbarui,
            menyimpan: false,
            pesanError: galat.message,
            fieldErrors: galat.fieldErrors,
            sesiDitolak: galat.isUnauthenticated,
          ),
        );
        return null;
      } catch (galat) {
        if (isClosed) return null;
        emit(
          state.copyWith(
            menyimpan: false,
            pesanError: _pesanGalat(
              galat,
              'Laporan belum berhasil dikirim ke server. Isian dan foto tetap '
              'ada; coba kirim lagi.',
            ),
          ),
        );
        return null;
      }
    }

    try {
      final hasil = await _database.tambahLaporan(
        laporan,
        idJenisSampah: saatKirim.jenisDipilih.toList(growable: false),
        foto: saatKirim.foto,
      );
      if (isClosed) return null;

      emit(
        state.copyWith(menyimpan: false, hasilSimpan: hasil, pesanError: null),
      );
      return hasil;
    } catch (galat) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpan: false,
          pesanError: _pesanGalat(
            galat,
            'Laporan belum berhasil disimpan. Isian dan foto tetap ada; '
            'coba kirim lagi.',
          ),
        ),
      );
      return null;
    }
  }

  void mulaiFormBaru() {
    if (isClosed || state.sibuk) return;

    _galatTerakhir = null;
    for (var i = 0; i < _nomorSlot.length; i++) {
      _nomorSlot[i]++;
    }
    emit(
      BuatLaporanState(
        idWarga: state.idWarga,
        namaWarga: state.namaWarga,
        daftarKategori: state.daftarKategori,
        daftarJenisSampah: state.daftarJenisSampah,
        referensiSiap: state.referensiSiap,
        modeApi: state.modeApi,
        kunciKirim: _buatKunciKirim(),
      ),
    );
  }

  String _pesanGalat(Object galat, String pesanUmum) {
    _galatTerakhir = galat;
    if (galat is FormatException) return galat.message;
    if (galat is ArgumentError) {
      return galat.message?.toString() ?? pesanUmum;
    }
    if (galat is StateError) return galat.message;
    return pesanUmum;
  }
}

String _buatKunciKirim() {
  final acak = Random.secure();
  return List<String>.generate(
    16,
    (_) => acak.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
