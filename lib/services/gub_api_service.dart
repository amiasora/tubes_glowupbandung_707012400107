import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_admin_api.dart';
import '../models/ketersediaan_petugas.dart';
import '../models/klarifikasi_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/notifikasi_laporan.dart';
import '../models/pemeriksaan_lokasi_foto.dart';
import '../models/penanganan_laporan.dart';
import '../models/referensi_laporan.dart';
import '../models/titik_laporan.dart';
import '../models/verifikasi_laporan.dart';
import 'layanan_pemeriksaan_lokasi_foto.dart';
import 'sesi_akun.dart';

class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.conflictCode,
    this.fieldErrors = const <String, List<String>>{},
    this.slotErrors = const <int, String>{},
    this.unavailableReasons = const <String>[],
  });

  final int? statusCode;
  final String? conflictCode;
  final String message;
  final Map<String, List<String>> fieldErrors;
  final Map<int, String> slotErrors;
  final List<String> unavailableReasons;

  bool get isUnauthenticated => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 422;
  bool get isNetworkError => statusCode == null;

  @override
  String toString() =>
      'ApiException(statusCode: $statusCode, conflictCode: $conflictCode, message: $message)';
}

class IzinEditKlarifikasi {
  const IzinEditKlarifikasi({
    this.isianAlamat = false,
    this.isianFoto = false,
  });

  final bool isianAlamat;
  final bool isianFoto;

  bool get adaIzinEdit => isianAlamat || isianFoto;
}

class PermintaanKlarifikasiApi {
  const PermintaanKlarifikasiApi({
    required this.id,
    required this.status,
    required this.kebutuhanKlarifikasi,
    this.dimintaAtUtc,
    this.namaAdmin,
    this.balasanId,
    this.bagianDiminta = const <String>[],
    this.izinEdit = const IzinEditKlarifikasi(),
  });

  final int id;
  final String status;
  final String kebutuhanKlarifikasi;
  final DateTime? dimintaAtUtc;
  final String? namaAdmin;
  final int? balasanId;
  final List<String> bagianDiminta;
  final IzinEditKlarifikasi izinEdit;

  bool get menungguBalasan => status.trim().toLowerCase() == 'menunggu_balasan';
  bool get terarah => bagianDiminta.isNotEmpty || izinEdit.adaIzinEdit;
}

class ReferensiLaporanApi {
  const ReferensiLaporanApi({
    required this.kategori,
    required this.jenisSampah,
  });

  final List<KategoriLaporan> kategori;
  final List<JenisSampah> jenisSampah;
}

class RingkasanLaporanApi {
  const RingkasanLaporanApi({
    required this.idLaporan,
    required this.kodeLaporan,
    required this.statusPenanganan,
    required this.statusMentah,
    required this.kecamatan,
    required this.deskripsiLokasi,
    required this.namaKategori,
    required this.dibuatAtUtc,
    this.idWarga = 0,
    this.idKategori = 0,
    this.deskripsiLaporan = '',
    this.alamatPeta,
    this.latitude = 0,
    this.longitude = 0,
    this.metodeLokasi = MetodeLokasi.peta,
    this.lokasiDikonfirmasiAtUtc,
    this.hasilVerifikasi,
    this.klarifikasiMasukAtUtc,
    this.adaBalasanBelumDitinjau = false,
    this.menungguBalasanWarga = false,
    this.fotoAfterPerluVerifikasi = false,
    this.versi = 1,
    this.namaPelapor,
  });

  final int idLaporan;
  final String kodeLaporan;
  final StatusPenanganan statusPenanganan;
  final String statusMentah;
  final String kecamatan;
  final String deskripsiLokasi;
  final String namaKategori;
  final DateTime dibuatAtUtc;
  final int idWarga;
  final int idKategori;
  final String deskripsiLaporan;
  final String? alamatPeta;
  final double latitude;
  final double longitude;
  final MetodeLokasi metodeLokasi;
  final DateTime? lokasiDikonfirmasiAtUtc;
  final String? hasilVerifikasi;
  final DateTime? klarifikasiMasukAtUtc;
  final bool adaBalasanBelumDitinjau;
  final bool menungguBalasanWarga;
  final bool fotoAfterPerluVerifikasi;
  final int versi;
  final String? namaPelapor;

  LaporanSampah toLaporanSampah() => LaporanSampah(
    idLaporan: idLaporan,
    kodeLaporan: kodeLaporan,
    idWarga: idWarga,
    idKategori: idKategori,
    namaKategoriSaatKirim: namaKategori,
    deskripsiLaporan: deskripsiLaporan,
    deskripsiLokasi: deskripsiLokasi,
    kecamatan: kecamatan,
    alamatPeta: alamatPeta,
    latitude: latitude,
    longitude: longitude,
    metodeLokasi: metodeLokasi,
    lokasiDikonfirmasiAtUtc: lokasiDikonfirmasiAtUtc ?? dibuatAtUtc,
    dibuatAtUtc: dibuatAtUtc,
    kunciKirim: kodeLaporan,
    statusPenanganan: statusPenanganan,
  );

  Map<String, Object?> toAdminMap() => <String, Object?>{
    'id_laporan': idLaporan,
    'kode_laporan': kodeLaporan,
    'status_penanganan': statusPenanganan.nilaiDatabase,
    'kecamatan': kecamatan,
    'dibuat_at_utc': dibuatAtUtc.toUtc().toIso8601String(),
    'deskripsi_lokasi': deskripsiLokasi,
    'nama_kategori': namaKategori,
    'hasil_verifikasi': hasilVerifikasi,
    'klarifikasi_masuk_at_utc': klarifikasiMasukAtUtc?.toUtc().toIso8601String(),
    'ada_balasan_belum_ditinjau': adaBalasanBelumDitinjau,
    'menunggu_balasan_warga': menungguBalasanWarga,
    'foto_after_perlu_verifikasi': fotoAfterPerluVerifikasi,
    'versi': versi,
  };
}

class MetaDaftarLaporanAdminApi {
  const MetaDaftarLaporanAdminApi({
    this.total,
    this.filteredTotal,
    this.ringkasanStatus = const <String, int>{},
    this.balasanBelumDitinjau,
    this.fotoAfterPerluVerifikasi,
  });

  final int? total;
  final int? filteredTotal;
  final Map<String, int> ringkasanStatus;
  final int? balasanBelumDitinjau;
  final int? fotoAfterPerluVerifikasi;

  static String _normStatus(String nilai) =>
      nilai.trim().toLowerCase().replaceAll('_', ' ');

  int? jumlahStatus(StatusPenanganan status) {
    final target = _normStatus(status.nilaiDatabase);
    for (final entry in ringkasanStatus.entries) {
      if (_normStatus(entry.key) == target) {
        return entry.value;
      }
    }
    return null;
  }

  int? get jumlahBaru => jumlahStatus(StatusPenanganan.baru);
  int? get jumlahDiterima => jumlahStatus(StatusPenanganan.diterima);
  int? get jumlahDijadwalkan => jumlahStatus(StatusPenanganan.dijadwalkan);
  int? get jumlahSedangDitangani =>
      jumlahStatus(StatusPenanganan.sedangDitangani);
  int? get jumlahSelesai => jumlahStatus(StatusPenanganan.selesai);
}

class HasilDaftarLaporanAdminApi {
  const HasilDaftarLaporanAdminApi({
    required this.daftar,
    this.meta,
  });

  final List<RingkasanLaporanApi> daftar;
  final MetaDaftarLaporanAdminApi? meta;
}

class DetailLaporanApi {
  const DetailLaporanApi({
    required this.laporan,
    required this.versi,
    required this.kategori,
    required this.namaPelapor,
    required this.foto,
    required this.jenis,
    required this.riwayatStatus,
    this.keputusan = const <Map<String, Object?>>[],
    this.keputusanTerakhir,
    this.permintaanKlarifikasiAktif,
    this.adaBalasanBelumDitinjau = false,
    this.menungguBalasanWarga = false,
    this.checklist = const <Map<String, Object?>>[],
    this.klarifikasi = const <KlarifikasiLaporan>[],
    this.aktivitas = const <AktivitasPengangkutan>[],
    this.jadwalAktif,
    this.buktiAfter,
    this.riwayatFotoAfter = const <BuktiAfterPenugasanApi>[],
    this.fotoAfterPerluVerifikasi = false,
  });

  final LaporanSampah laporan;
  final int versi;
  final String kategori;
  final String namaPelapor;
  final List<({FotoLaporan foto, DateTime diunggah, String? url})> foto;
  final List<JenisSampah> jenis;
  final List<Map<String, Object?>> riwayatStatus;
  final List<Map<String, Object?>> keputusan;
  final Map<String, Object?>? keputusanTerakhir;
  final PermintaanKlarifikasiApi? permintaanKlarifikasiAktif;
  final bool adaBalasanBelumDitinjau;
  final bool menungguBalasanWarga;
  final List<Map<String, Object?>> checklist;
  final List<KlarifikasiLaporan> klarifikasi;
  final List<AktivitasPengangkutan> aktivitas;
  final JadwalAdminApi? jadwalAktif;
  final BuktiAfterPenugasanApi? buktiAfter;
  final List<BuktiAfterPenugasanApi> riwayatFotoAfter;
  final bool fotoAfterPerluVerifikasi;

  bool get bolehBuatJadwal =>
      laporan.statusPenanganan == StatusPenanganan.diterima &&
      jadwalAktif == null;

  bool get bolehVerifikasiFotoAfter =>
      jadwalAktif != null &&
      buktiAfter != null &&
      buktiAfter!.id != null &&
      (buktiAfter!.isPerluVerifikasiLokasi || fotoAfterPerluVerifikasi);

  DetailLaporanApi copyWithVerifikasiFotoAfter({
    LaporanSampah? laporan,
    int? versi,
    JadwalAdminApi? jadwalAktif,
    BuktiAfterPenugasanApi? buktiAfter,
    List<BuktiAfterPenugasanApi>? riwayatFotoAfter,
    bool? fotoAfterPerluVerifikasi,
    List<Map<String, Object?>>? riwayatStatus,
  }) {
    return DetailLaporanApi(
      laporan: laporan ?? this.laporan,
      versi: versi ?? this.versi,
      kategori: kategori,
      namaPelapor: namaPelapor,
      foto: foto,
      jenis: jenis,
      riwayatStatus: riwayatStatus ?? this.riwayatStatus,
      keputusan: keputusan,
      keputusanTerakhir: keputusanTerakhir,
      permintaanKlarifikasiAktif: permintaanKlarifikasiAktif,
      adaBalasanBelumDitinjau: adaBalasanBelumDitinjau,
      menungguBalasanWarga: menungguBalasanWarga,
      checklist: checklist,
      klarifikasi: klarifikasi,
      aktivitas: aktivitas,
      jadwalAktif: jadwalAktif ?? this.jadwalAktif,
      buktiAfter: buktiAfter ?? this.buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter ?? this.riwayatFotoAfter,
      fotoAfterPerluVerifikasi:
          fotoAfterPerluVerifikasi ?? this.fotoAfterPerluVerifikasi,
    );
  }

  bool get bolehSimpanKeputusan {
    final status = laporan.statusPenanganan;
    if (status == StatusPenanganan.baru) return true;
    if (status == StatusPenanganan.menungguKlarifikasi &&
        adaBalasanBelumDitinjau &&
        !menungguBalasanWarga) {
      return true;
    }
    return false;
  }

  bool get bolehBalasKlarifikasiWarga =>
      permintaanKlarifikasiAktif?.menungguBalasan == true;

  IzinEditKlarifikasi get izinEditAktif =>
      permintaanKlarifikasiAktif?.menungguBalasan == true
      ? permintaanKlarifikasiAktif!.izinEdit
      : const IzinEditKlarifikasi();

  bool get bolehEditAlamatWarga => izinEditAktif.isianAlamat;
  bool get bolehEditFotoWarga => izinEditAktif.isianFoto;

  bool get modeKlarifikasiTerarah =>
      permintaanKlarifikasiAktif?.terarah ?? false;

  List<BuktiKlarifikasi> get semuaFotoKoreksi => <BuktiKlarifikasi>[
    for (final item in klarifikasi) ...item.foto,
  ];

  KlarifikasiLaporan? get balasanAktifUntukDitinjau {
    if (!adaBalasanBelumDitinjau || klarifikasi.isEmpty) return null;
    final balasanId = permintaanKlarifikasiAktif?.balasanId;
    if (balasanId != null) {
      for (final item in klarifikasi) {
        if (item.id == balasanId && item.idTindakLanjut == null) return item;
      }
    }
    final permintaanId = permintaanKlarifikasiAktif?.id;
    if (permintaanId != null) {
      for (final item in klarifikasi.reversed) {
        if (item.idPermintaan == permintaanId && item.idTindakLanjut == null) {
          return item;
        }
      }
    }
    for (final item in klarifikasi.reversed) {
      if (item.idTindakLanjut == null) return item;
    }
    return null;
  }

  BahanPemeriksaan toBahanPemeriksaan() => (
    laporan: laporan,
    versi: versi,
    kategori: kategori,
    foto: foto
        .map((item) => (foto: item.foto, diunggah: item.diunggah))
        .toList(growable: false),
    jenis: jenis,
    riwayatStatus: riwayatStatus,
    keputusan: keputusan,
    checklist: checklist,
    klarifikasi: klarifikasi,
    aktivitas: aktivitas,
  );
}

class GubApiService {
  GubApiService({
    http.Client? client,
    String? baseUrl,
    Duration timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client(),
       _baseUrlOverride = baseUrl,
       _timeout = timeout;

  static final GubApiService instance = GubApiService();

  final http.Client _client;
  final String? _baseUrlOverride;
  final Duration _timeout;

  String get baseUrl => _baseUrlOverride ?? GubApiConfig.baseUrl;

  Uri _uri(String path, [Map<String, String>? query]) =>
      GubApiConfig.buildUri(
        path,
        baseUrlOverride: _baseUrlOverride,
        queryParameters: query,
      );

  Map<String, String> _headersJson({String? token}) => <String, String>{
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  Map<String, String> _headersAuth(String token) => <String, String>{
    'Accept': 'application/json',
    'Authorization': 'Bearer $token',
  };

  Future<AkunAktif> login({
    required String email,
    required String password,
    String deviceName = 'flutter-glowup-bandung',
  }) async {
    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/auth/login'),
            headers: _headersJson(),
            body: jsonEncode(<String, Object?>{
              'email': email.trim(),
              'password': password,
              'device_name': deviceName,
            }),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final token = _bacaString(data, const ['token', 'access_token']) ??
        _bacaString(body, const ['token', 'access_token']);
    if (token == null || token.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        message: 'Respons login tidak memuat token sesi.',
      );
    }

    // Pastikan identitas dan role berasal langsung dari profil server /api/user.
    try {
      return await ambilProfil(token: token);
    } on ApiException catch (galat) {
      if (galat.isUnauthenticated || galat.isForbidden) rethrow;
      final userMap = _bacaMap(data, const ['user']) ??
          _bacaMap(body, const ['user']);
      if (userMap != null) {
        return _parseAkun(userMap, token);
      }
      rethrow;
    }
  }

  Future<AkunAktif> ambilProfil({required String token}) async {
    final respons = await _jalankan(() {
      return _client
          .get(_uri('/api/user'), headers: _headersAuth(token))
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final userMap = _bacaMap(data, const ['user']) ?? data;
    return _parseAkun(userMap, token);
  }

  Future<void> logout({required String token}) async {
    try {
      final respons = await _jalankan(() {
        return _client
            .post(_uri('/api/auth/logout'), headers: _headersAuth(token))
            .timeout(_timeout);
      });
      if (respons.statusCode == 401 ||
          (respons.statusCode >= 200 && respons.statusCode < 300)) {
        return;
      }
    } catch (_) {
      // Sesi lokal tetap dibersihkan walaupun logout server gagal jaringan.
    }
  }

  Future<ReferensiLaporanApi> ambilReferensiLaporan({
    required String token,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(_uri('/api/referensi/laporan'), headers: _headersAuth(token))
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final rawKategori =
        _bacaList(data, const ['kategori_laporan', 'kategori', 'categories']) ??
        _bacaList(body, const ['kategori_laporan', 'kategori', 'categories']) ??
        const <dynamic>[];
    final rawJenis =
        _bacaList(data, const ['jenis_sampah', 'jenis', 'waste_types']) ??
        _bacaList(body, const ['jenis_sampah', 'jenis', 'waste_types']) ??
        const <dynamic>[];

    final kategori = <KategoriLaporan>[];
    for (final item in rawKategori) {
      if (item is! Map) continue;
      final map = item.cast<String, Object?>();
      final id = _bacaInt(map, const ['id', 'id_kategori', 'kategori_id']);
      final nama = _bacaString(map, const ['nama', 'nama_kategori']);
      final aktif = _bacaBool(map, const ['aktif', 'is_active']) ?? true;
      if (id != null && nama != null && aktif) {
        kategori.add(KategoriLaporan(id, nama, aktif));
      }
    }

    final jenis = <JenisSampah>[];
    for (final item in rawJenis) {
      if (item is! Map) continue;
      final map = item.cast<String, Object?>();
      final id = _bacaInt(map, const ['id', 'id_jenis', 'jenis_sampah_id']);
      final nama = _bacaString(map, const ['nama', 'nama_jenis']);
      final aktif = _bacaBool(map, const ['aktif', 'is_active']) ?? true;
      if (id != null && nama != null && aktif) {
        jenis.add(JenisSampah(id, nama, aktif));
      }
    }

    return ReferensiLaporanApi(
      kategori: List<KategoriLaporan>.unmodifiable(kategori),
      jenisSampah: List<JenisSampah>.unmodifiable(jenis),
    );
  }

  Future<LaporanSampah> kirimLaporanWarga({
    required String token,
    required int idWarga,
    required int kategoriId,
    required List<int> jenisSampahIds,
    required double latitude,
    required double longitude,
    required String deskripsi,
    required MetodeLokasi metodeLokasi,
    required DateTime waktuKonfirmasiLokasiUtc,
    required String idempotencyKey,
    String? kecamatan,
    String? alamat,
    String? patokan,
    required List<FotoLaporan> foto,
  }) async {
    final request = http.MultipartRequest('POST', _uri('/api/warga/laporan'));
    request.headers['Accept'] = 'application/json';
    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Idempotency-Key'] = idempotencyKey;

    request.fields['kategori_id'] = kategoriId.toString();
    final jenisUnik = jenisSampahIds.toSet().toList(growable: false);
    for (var i = 0; i < jenisUnik.length; i++) {
      request.fields['jenis_sampah_ids[$i]'] = jenisUnik[i].toString();
    }

    request.fields['latitude'] = latitude.toString();
    request.fields['longitude'] = longitude.toString();
    request.fields['deskripsi'] = deskripsi.trim();
    request.fields['metode_lokasi'] = metodeLokasi.name;
    request.fields['waktu_konfirmasi_lokasi_utc'] = waktuKonfirmasiLokasiUtc
        .toUtc()
        .toIso8601String();

    final kec = kecamatan?.trim();
    if (kec != null && kec.isNotEmpty) {
      request.fields['kecamatan'] = kec;
    }
    final alm = alamat?.trim();
    if (alm != null && alm.isNotEmpty) {
      request.fields['alamat'] = alm;
    }
    final ptk = patokan?.trim();
    if (ptk != null && ptk.isNotEmpty) {
      request.fields['patokan'] = ptk;
    }

    final urut = List<FotoLaporan>.of(foto);
    if (urut.every((item) => item.metadata != null)) {
      urut.sort((a, b) => a.metadata!.slot.compareTo(b.metadata!.slot));
    }

    for (var i = 0; i < urut.length; i++) {
      final item = urut[i];
      final slot = item.metadata?.slot ?? (i + 1);
      final namaBerkas = _pastikanEkstensiNama(item.namaBerkas, item.mimeType);
      request.files.add(
        http.MultipartFile.fromBytes(
          'foto_$slot',
          Uint8List.fromList(item.dataFoto),
          filename: namaBerkas,
          contentType: http.MediaType.parse(item.mimeType),
        ),
      );

      final meta = item.metadata;
      if (meta != null) {
        final dariKamera = meta.asal == AsalFoto.kamera;
        request.fields['foto_metadata[$slot][asal]'] =
            dariKamera ? 'kamera' : 'galeri';
        if (!dariKamera) {
          request.fields['foto_metadata[$slot][status_lokasi]'] =
              'tidak_berlaku';
        } else {
          request.fields['foto_metadata[$slot][status_lokasi]'] =
              meta.lokasiTersedia ? 'tersedia' : 'tidak_tersedia';
          if (meta.diambilAtUtc case final waktuJepret?) {
            request.fields['foto_metadata[$slot][waktu_jepret_utc]'] =
                waktuJepret.toUtc().toIso8601String();
          }
          if (meta.lokasiTersedia) {
            request.fields['foto_metadata[$slot][latitude]'] =
                meta.latitude!.toString();
            request.fields['foto_metadata[$slot][longitude]'] =
                meta.longitude!.toString();
            if (meta.akurasiMeter case final akurasi?) {
              request.fields['foto_metadata[$slot][akurasi_meter]'] =
                  akurasi.toString();
            }
            final ket = meta.keteranganLokasi?.trim();
            if (ket != null && ket.isNotEmpty) {
              request.fields['foto_metadata[$slot][keterangan]'] = ket;
            }
          }
        }
      }
    }

    final streamed = await _jalankan(() => _client.send(request).timeout(_timeout));
    final respons = await http.Response.fromStream(streamed);
    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final laporanMap = _bacaMap(data, const ['laporan']) ?? data;
    return _parseLaporanSampah(
      laporanMap,
      fallbackIdWarga: idWarga,
      fallbackIdKategori: kategoriId,
      fallbackDeskripsi: deskripsi.trim(),
      fallbackPatokan: (ptk != null && ptk.isNotEmpty)
          ? ptk
          : (alm ?? kec ?? ''),
      fallbackKecamatan: kec ?? '',
      fallbackAlamat: alm,
      fallbackLatitude: latitude,
      fallbackLongitude: longitude,
      fallbackMetode: metodeLokasi,
      fallbackKonfirmasiUtc: waktuKonfirmasiLokasiUtc,
      fallbackKunciKirim: idempotencyKey,
    );
  }

  Future<List<RingkasanLaporanApi>> ambilDaftarLaporanWarga({
    required String token,
    String? status,
  }) async {
    final query = <String, String>{
      if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
    };
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/warga/laporan', query.isEmpty ? null : query),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return _parseDaftarRingkasan(body);
  }

  Future<DetailLaporanApi> ambilDetailLaporanWarga({
    required String token,
    required String kodeLaporan,
    String fallbackNamaWarga = '',
  }) async {
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/warga/laporan/$kode'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return _parseDetailLaporan(
      body,
      token: token,
      fallbackNamaPelapor: fallbackNamaWarga,
      modeWarga: true,
    );
  }

  Future<HasilDaftarLaporanAdminApi> ambilDaftarLaporanAdminDenganMeta({
    required String token,
    String? status,
    bool balasanBelumDitinjau = false,
    bool fotoAfterPerluVerifikasi = false,
  }) async {
    final query = <String, String>{
      if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
      if (balasanBelumDitinjau) 'balasan_belum_ditinjau': '1',
      if (fotoAfterPerluVerifikasi) 'foto_after_perlu_verifikasi': '1',
    };
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/admin/laporan', query.isEmpty ? null : query),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return HasilDaftarLaporanAdminApi(
      daftar: _parseDaftarRingkasan(body),
      meta: _parseMetaDaftarAdmin(body),
    );
  }

  Future<List<RingkasanLaporanApi>> ambilDaftarLaporanAdmin({
    required String token,
    String? status,
    bool balasanBelumDitinjau = false,
    bool fotoAfterPerluVerifikasi = false,
  }) async {
    final hasil = await ambilDaftarLaporanAdminDenganMeta(
      token: token,
      status: status,
      balasanBelumDitinjau: balasanBelumDitinjau,
      fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
    );
    return hasil.daftar;
  }

  Future<DetailLaporanApi> ambilDetailLaporanAdmin({
    required String token,
    required String kodeLaporan,
  }) async {
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/admin/laporan/$kode'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return _parseDetailLaporan(body, token: token);
  }

  /// Memanggil endpoint Laravel `POST /api/admin/laporan/{kodeLaporan}/analisis-lokasi-foto`
  /// dengan Bearer token Admin dan body kosong. Server membaca foto asli slot 1
  /// dari penyimpanan privat lalu mengembalikan hasil Cloud Vision + Places.
  Future<HasilPemeriksaanLokasiFoto> analisisLokasiFotoAdmin({
    required String token,
    required String kodeLaporan,
    required SidikPemeriksaanLokasiFoto sidik,
    DateTime? diperiksaAtUtc,
  }) async {
    final waktu = (diperiksaAtUtc ?? DateTime.now()).toUtc();
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final uri = _uri('/api/admin/laporan/$kode/analisis-lokasi-foto');

    http.Response respons;
    try {
      respons = await _client
          .post(uri, headers: _headersAuth(token))
          .timeout(const Duration(seconds: 35));
    } on TimeoutException {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan:
            'Permintaan analisis lokasi foto ke server melebihi batas waktu.',
        alasan:
            'Server tidak merespons tepat waktu saat memproses Google Cloud '
            'Vision. Coba lagi atau periksa foto secara manual.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
      );
    } catch (_) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan: 'Tidak dapat menghubungi server analisis lokasi foto.',
        alasan:
            'Periksa koneksi ke server API (${uri.origin}) lalu tekan Coba lagi.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
      );
    }

    final payload = _parseJsonBody(respons);
    final kodeGalat = payload['kode']?.toString();
    final statusHttpDilaporkan = payload['statusHttp'] is int
        ? payload['statusHttp'] as int
        : respons.statusCode;
    final pesanAman = LayananPemeriksaanLokasiFotoVision.bersihkanPesan(
      (payload['pesan'] ?? payload['message'])?.toString(),
    );

    if (respons.statusCode == 401) {
      throw ApiException(
        statusCode: 401,
        message: pesanAman ?? 'Sesi telah berakhir. Silakan masuk kembali.',
      );
    }

    if (respons.statusCode == 503 &&
        kodeGalat == 'LAYANAN_BELUM_DIKONFIGURASI') {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.layananBelumDikonfigurasi,
        ringkasan:
            'Layanan Google Cloud Vision belum dikonfigurasi pada server.',
        alasan:
            pesanAman ??
            'GOOGLE_CLOUD_VISION_API_KEY belum disetel pada server API.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
        kodeStatusHttp: statusHttpDilaporkan,
      );
    }

    if (respons.statusCode == 403) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan:
            'Akses analisis lokasi foto ditolak (HTTP $statusHttpDilaporkan).',
        alasan:
            pesanAman ??
            'Akun Anda tidak memiliki izin untuk menjalankan analisis lokasi foto.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
        kodeStatusHttp: statusHttpDilaporkan,
      );
    }

    if (respons.statusCode == 404) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan:
            'Foto slot 1 atau laporan tidak ditemukan (HTTP $statusHttpDilaporkan).',
        alasan:
            pesanAman ??
            'Server tidak menemukan laporan atau foto slot 1 pada penyimpanan privat.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
        kodeStatusHttp: statusHttpDilaporkan,
      );
    }

    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      return HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan:
            'Pemeriksaan Google Cloud Vision gagal (HTTP $statusHttpDilaporkan).',
        alasan:
            pesanAman ??
            'Server mengembalikan respons HTTP $statusHttpDilaporkan. '
                'Coba lagi atau periksa foto secara manual.',
        sidik: sidik,
        diperiksaAtUtc: waktu,
        sumberAnalisis: 'Google Cloud Vision API',
        kodeStatusHttp: statusHttpDilaporkan,
      );
    }

    return LayananPemeriksaanLokasiFotoVision.evaluasiPayloadVision(
      payload: payload,
      sidik: sidik,
      diperiksaAtUtc: waktu,
    );
  }

  Future<DetailLaporanApi> simpanVerifikasiAdmin({
    required String token,
    required String kodeLaporan,
    required int versi,
    required HasilVerifikasi hasil,
    String? catatan,
    String? kebutuhanKlarifikasi,
    List<String> bagianDiminta = const <String>[],
    required bool terapkanUsulanLokasi,
    bool terapkanPerbaikanAlamat = false,
  }) async {
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final catatanBersih = catatan?.trim() ?? '';
    final kebutuhanBersih = kebutuhanKlarifikasi?.trim() ?? '';
    final bagianBersih = bagianDiminta
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final payload = <String, Object?>{
      'versi': versi,
      'hasil': hasil.label,
      'catatan': catatanBersih.isEmpty ? null : catatanBersih,
      'kebutuhan_klarifikasi': hasil == HasilVerifikasi.belumDapatDipastikan
          ? kebutuhanBersih
          : null,
      if (hasil == HasilVerifikasi.belumDapatDipastikan &&
          bagianBersih.isNotEmpty)
        'bagian_diminta': bagianBersih,
      'terapkan_usulan_lokasi':
          hasil == HasilVerifikasi.sesuai ? terapkanUsulanLokasi : false,
      'terapkan_perbaikan_alamat':
          hasil == HasilVerifikasi.sesuai ? terapkanPerbaikanAlamat : false,
    };

    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/admin/laporan/$kode/verifikasi'),
            headers: _headersJson(token: token),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final laporanMap = _bacaMap(data, const ['laporan']) ?? data;
    if (_bacaString(laporanMap, const ['kode_laporan', 'kode']) != null) {
      return _parseDetailLaporan(body, token: token);
    }
    return ambilDetailLaporanAdmin(token: token, kodeLaporan: kodeLaporan);
  }

  Future<List<PetugasKandidatApi>> ambilKandidatPetugasAdmin({
    required String token,
    required DateTime mulaiUtc,
    required DateTime selesaiUtc,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/admin/petugas', <String, String>{
              'mulai_utc': KonversiWaktuJadwal.isoUtc(mulaiUtc),
              'selesai_utc': KonversiWaktuJadwal.isoUtc(selesaiUtc),
            }),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return _parseDaftarPetugasKandidat(body);
  }

  Future<JadwalAdminApi> buatJadwalAdmin({
    required String token,
    required String kodeLaporan,
    required int versi,
    required DateTime mulaiUtc,
    required DateTime selesaiUtc,
    required int koordinatorUserId,
    required List<int> anggotaUserIds,
    String? catatan,
  }) async {
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final catatanBersih = catatan?.trim() ?? '';
    final anggotaUnik = <int>[];
    for (final id in anggotaUserIds) {
      if (!anggotaUnik.contains(id)) anggotaUnik.add(id);
    }
    final payload = <String, Object?>{
      'versi': versi,
      'mulai_utc': KonversiWaktuJadwal.isoUtc(mulaiUtc),
      'selesai_utc': KonversiWaktuJadwal.isoUtc(selesaiUtc),
      'koordinator_user_id': koordinatorUserId,
      'anggota_user_ids': anggotaUnik,
      if (catatanBersih.isNotEmpty) 'catatan': catatanBersih,
    };

    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/admin/laporan/$kode/jadwal'),
            headers: _headersJson(token: token),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final jadwalMap = _bacaMap(data, const ['jadwal', 'jadwal_aktif']) ?? data;
    final laporanMap = _bacaMap(data, const ['laporan']);
    return _parseJadwalAdminApi(
      jadwalMap,
      fallbackKodeLaporan: kodeLaporan.trim(),
      laporanMapTambahan: laporanMap,
    );
  }

  Future<List<JadwalAdminApi>> ambilDaftarJadwalAdmin({
    required String token,
    String? status,
  }) async {
    final query = <String, String>{
      if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
    };
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/admin/jadwal', query.isEmpty ? null : query),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final raw = body['data'] is List
        ? body['data'] as List
        : (_bacaList(_unwrapDataMap(body), const ['jadwal', 'items', 'data']) ??
              const <dynamic>[]);
    final daftar = <JadwalAdminApi>[];
    for (final item in raw) {
      if (item is! Map) continue;
      daftar.add(_parseJadwalAdminApi(item.cast<String, Object?>()));
    }
    return List<JadwalAdminApi>.unmodifiable(daftar);
  }

  Future<JadwalAdminApi> ambilDetailJadwalAdmin({
    required String token,
    required int jadwalId,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/admin/jadwal/$jadwalId'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final jadwalMap = _bacaMap(data, const ['jadwal']) ?? data;
    final laporanMap = _bacaMap(data, const ['laporan']);
    final jadwal = _parseJadwalAdminApi(
      jadwalMap,
      laporanMapTambahan: laporanMap,
    );
    final buktiAfter = await _parseBuktiAfterApi(
      token: token,
      unduhFoto: true,
      sudahSelesai: jadwal.statusSelesai,
      fallbackUrlFotoAfter: jadwal.id > 0
          ? '/api/admin/jadwal/${jadwal.id}/foto-after'
          : null,
      mapUtama: jadwalMap,
      rootMap: data,
      fallbackSelesaiPadaUtc: jadwal.selesaiPadaUtc,
    );
    final riwayatFotoAfter = await _parseRiwayatFotoAfterApi(
      token: token,
      unduhFoto: true,
      fallbackBaseUrl: jadwal.id > 0
          ? '/api/admin/jadwal/${jadwal.id}/foto-after'
          : null,
      tambahkanQueryFotoId: true,
      mapUtama: jadwalMap,
      rootMap: data,
    );
    final perluVerifikasiAfter =
        _bacaBool(jadwalMap, const ['foto_after_perlu_verifikasi']) ??
        _bacaBool(data, const ['foto_after_perlu_verifikasi']) ??
        (buktiAfter?.isPerluVerifikasiLokasi == true);
    return jadwal.copyWithBuktiAfter(
      buktiAfter: buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter,
      fotoAfterPerluVerifikasi: perluVerifikasiAfter,
      selesaiPadaUtc: buktiAfter?.selesaiPadaUtc ?? jadwal.selesaiPadaUtc,
    );
  }

  /// Admin menyetujui atau meminta foto ulang untuk bukti foto after pada jadwal.
  /// Memanggil `POST /api/admin/jadwal/{jadwalId}/foto-after/verifikasi` dengan JSON
  /// `{"foto_id": ..., "keputusan": "setujui_bukti" | "minta_foto_ulang", "catatan": "..."}`.
  Future<
    ({
      DetailLaporanApi? detailLaporan,
      JadwalAdminApi? jadwal,
      BuktiAfterPenugasanApi? buktiAfter,
      List<BuktiAfterPenugasanApi> riwayatFotoAfter,
      String? pesan,
    })
  >
  verifikasiFotoAfterAdmin({
    required String token,
    required int jadwalId,
    required int fotoId,
    required String keputusan,
    String catatan = '',
    DetailLaporanApi? detailSaatIni,
  }) async {
    final payload = <String, Object?>{
      'foto_id': fotoId,
      'keputusan': keputusan.trim(),
      'catatan': catatan.trim(),
    };

    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/admin/jadwal/$jadwalId/foto-after/verifikasi'),
            headers: _headersJson(token: token),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final pesan =
        _bacaString(body, const ['message', 'pesan']) ??
        _bacaString(data, const ['message', 'pesan']);
    final jadwalMap = _bacaMap(data, const ['jadwal', 'jadwal_aktif']);
    final laporanMap = _bacaMap(data, const ['laporan']);

    final jadwalParsed = jadwalMap != null
        ? _parseJadwalAdminApi(
            jadwalMap,
            fallbackKodeLaporan:
                detailSaatIni?.laporan.kodeLaporan ?? 'Jadwal #$jadwalId',
            fallbackLaporan: detailSaatIni?.laporan,
            laporanMapTambahan: laporanMap,
          )
        : detailSaatIni?.jadwalAktif;

    final statusLaporanBaru = _bacaString(laporanMap, const [
      'status_penanganan',
      'status',
    ]) ?? jadwalParsed?.statusLaporan;
    final laporanSudahSelesai =
        (statusLaporanBaru?.trim().toLowerCase() == 'selesai') ||
        (jadwalParsed?.statusSelesai == true);

    final fallbackAfterUrl = '/api/admin/jadwal/$jadwalId/foto-after';
    final buktiAfter = await _parseBuktiAfterApi(
      token: token,
      unduhFoto: true,
      sudahSelesai: laporanSudahSelesai,
      fallbackUrlFotoAfter: fallbackAfterUrl,
      mapUtama: jadwalMap ?? laporanMap ?? data,
      jadwalMap: jadwalMap,
      rootMap: data,
      fallbackSelesaiPadaUtc: jadwalParsed?.selesaiPadaUtc,
    );
    final riwayatFotoAfter = await _parseRiwayatFotoAfterApi(
      token: token,
      unduhFoto: true,
      fallbackBaseUrl: fallbackAfterUrl,
      tambahkanQueryFotoId: true,
      mapUtama: laporanMap ?? data,
      jadwalMap: jadwalMap,
      rootMap: data,
    );
    final perluVerifikasiAfter =
        _bacaBool(laporanMap, const ['foto_after_perlu_verifikasi']) ??
        _bacaBool(jadwalMap, const ['foto_after_perlu_verifikasi']) ??
        _bacaBool(data, const ['foto_after_perlu_verifikasi']) ??
        (buktiAfter?.isPerluVerifikasiLokasi == true);

    final jadwalFinal = jadwalParsed?.copyWithBuktiAfter(
      buktiAfter: buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter.isNotEmpty
          ? riwayatFotoAfter
          : detailSaatIni?.riwayatFotoAfter,
      fotoAfterPerluVerifikasi: perluVerifikasiAfter,
      selesaiPadaUtc: buktiAfter?.selesaiPadaUtc ?? jadwalParsed.selesaiPadaUtc,
      statusLaporan: statusLaporanBaru ?? jadwalParsed.statusLaporan,
    );

    DetailLaporanApi? detailBaru;
    if (detailSaatIni != null) {
      final laporanLama = detailSaatIni.laporan;
      final statusBaruEnum = statusLaporanBaru != null
          ? _parseStatus(statusLaporanBaru)
          : laporanLama.statusPenanganan;
      final selesaiAtBaru =
          _bacaWaktuUtc(laporanMap, const [
            'selesai_pada_utc',
            'selesai_at_utc',
          ]) ??
          buktiAfter?.selesaiPadaUtc ??
          jadwalFinal?.selesaiPadaUtc ??
          laporanLama.selesaiAtUtc;
      final versiBaru =
          _bacaInt(laporanMap, const ['versi']) ??
          _bacaInt(data, const ['versi']) ??
          detailSaatIni.versi;

      final laporanDiperbarui = LaporanSampah(
        idLaporan: laporanLama.idLaporan,
        kodeLaporan: laporanLama.kodeLaporan,
        idWarga: laporanLama.idWarga,
        idKategori: laporanLama.idKategori,
        namaKategoriSaatKirim: laporanLama.namaKategoriSaatKirim,
        deskripsiLaporan: laporanLama.deskripsiLaporan,
        deskripsiLokasi: laporanLama.deskripsiLokasi,
        kecamatan: laporanLama.kecamatan,
        alamatPeta: laporanLama.alamatPeta,
        latitude: laporanLama.latitude,
        longitude: laporanLama.longitude,
        metodeLokasi: laporanLama.metodeLokasi,
        lokasiDikonfirmasiAtUtc: laporanLama.lokasiDikonfirmasiAtUtc,
        dibuatAtUtc: laporanLama.dibuatAtUtc,
        kunciKirim: laporanLama.kunciKirim,
        statusPenanganan: statusBaruEnum,
        idVerifikasiTerakhir: laporanLama.idVerifikasiTerakhir,
        diterimaAtUtc: laporanLama.diterimaAtUtc,
        selesaiAtUtc: selesaiAtBaru,
      );

      final rawRiwayatStatus =
          _bacaList(laporanMap, const ['riwayat_status', 'riwayat']) ??
          _bacaList(data, const ['riwayat_status', 'riwayat']);
      List<Map<String, Object?>>? riwayatStatusBaru;
      if (rawRiwayatStatus != null && rawRiwayatStatus.isNotEmpty) {
        riwayatStatusBaru = <Map<String, Object?>>[
          for (final item in rawRiwayatStatus)
            if (item is Map)
              <String, Object?>{
                'status_lama': item['status_lama'],
                'status_baru':
                    item['status_baru'] ??
                    item['status'] ??
                    laporanDiperbarui.statusPenanganan.nilaiDatabase,
                'diubah_at_utc':
                    _bacaString(item.cast<String, Object?>(), const [
                      'diubah_pada_utc',
                      'dicatat_pada_utc',
                      'dibuat_pada_utc',
                      'diubah_at_utc',
                      'created_at',
                    ]) ??
                    DateTime.now().toUtc().toIso8601String(),
              },
        ];
      }

      detailBaru = detailSaatIni.copyWithVerifikasiFotoAfter(
        laporan: laporanDiperbarui,
        versi: versiBaru,
        jadwalAktif: jadwalFinal,
        buktiAfter: buktiAfter ?? detailSaatIni.buktiAfter,
        riwayatFotoAfter: riwayatFotoAfter.isNotEmpty
            ? riwayatFotoAfter
            : detailSaatIni.riwayatFotoAfter,
        fotoAfterPerluVerifikasi: perluVerifikasiAfter,
        riwayatStatus: riwayatStatusBaru,
      );
    }

    return (
      detailLaporan: detailBaru,
      jadwal: jadwalFinal,
      buktiAfter: buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter,
      pesan: pesan,
    );
  }

  Future<List<PenugasanPetugasApi>> ambilDaftarPenugasanPetugas({
    required String token,
    int? currentUserId,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/petugas/penugasan'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final raw = body['data'] is List
        ? body['data'] as List
        : (_bacaList(_unwrapDataMap(body), const [
              'penugasan',
              'jadwal',
              'items',
              'data',
            ]) ??
            const <dynamic>[]);
    final daftar = <PenugasanPetugasApi>[];
    for (final item in raw) {
      if (item is! Map) continue;
      daftar.add(
        await _parsePenugasanPetugasApi(
          item.cast<String, Object?>(),
          token: token,
          currentUserId: currentUserId,
          unduhFoto: false,
        ),
      );
    }
    return List<PenugasanPetugasApi>.unmodifiable(daftar);
  }

  Future<PenugasanPetugasApi> ambilDetailPenugasanPetugas({
    required String token,
    required int jadwalId,
    int? currentUserId,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/petugas/penugasan/$jadwalId'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final penugasanMap =
        _bacaMap(data, const ['penugasan', 'jadwal']) ?? data;
    final laporanMap = _bacaMap(data, const ['laporan']);
    return _parsePenugasanPetugasApi(
      penugasanMap,
      token: token,
      currentUserId: currentUserId,
      unduhFoto: true,
      laporanMapTambahan: laporanMap,
      rootMapTambahan: data,
    );
  }

  Future<PenugasanPetugasApi> mulaiPenugasanPetugas({
    required String token,
    required int jadwalId,
    int? currentUserId,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/petugas/penugasan/$jadwalId/mulai'),
            headers: _headersJson(token: token),
            body: jsonEncode(const <String, Object?>{}),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return ambilDetailPenugasanPetugas(
      token: token,
      jadwalId: jadwalId,
      currentUserId: currentUserId,
    );
  }

  Future<PenugasanPetugasApi> selesaikanPenugasanPetugas({
    required String token,
    required int jadwalId,
    required Uint8List fotoBytes,
    required String namaBerkas,
    required String mimeType,
    required double latitude,
    required double longitude,
    required DateTime waktuPengambilanUtc,
    required double akurasiMeter,
    String? catatanPenyelesaian,
    required String idempotencyKey,
    int? currentUserId,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _uri('/api/petugas/penugasan/$jadwalId/selesai'),
    );
    request.headers.addAll(<String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Idempotency-Key': idempotencyKey.trim(),
    });
    request.fields['latitude'] = latitude.toString();
    request.fields['longitude'] = longitude.toString();
    request.fields['waktu_pengambilan_utc'] = KonversiWaktuJadwal.isoUtc(
      waktuPengambilanUtc,
    );
    request.fields['akurasi_meter'] = akurasiMeter.toString();
    final catatanBersih = catatanPenyelesaian?.trim() ?? '';
    if (catatanBersih.isNotEmpty) {
      request.fields['catatan_penyelesaian'] = catatanBersih;
    }

    final namaValid = _pastikanEkstensiNama(namaBerkas, mimeType);
    request.files.add(
      http.MultipartFile.fromBytes(
        'foto_after',
        Uint8List.fromList(fotoBytes),
        filename: namaValid,
        contentType: http.MediaType.parse(mimeType),
      ),
    );

    final streamed = await _jalankan(
      () => _client.send(request).timeout(_timeout),
    );
    final respons = await http.Response.fromStream(streamed);
    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    return ambilDetailPenugasanPetugas(
      token: token,
      jadwalId: jadwalId,
      currentUserId: currentUserId,
    );
  }

  Future<DetailLaporanApi> kirimKlarifikasiWarga({
    required String token,
    required String kodeLaporan,
    required int permintaanId,
    String? penjelasan,
    List<FotoLaporan> fotoTambahan = const <FotoLaporan>[],
    TitikLaporan? usulanLokasi,
    String? usulanAlamat,
    String? usulanPatokan,
    String fallbackNamaWarga = '',
  }) async {
    final kode = Uri.encodeComponent(kodeLaporan.trim());
    final penjelasanBersih = penjelasan?.trim() ?? '';
    final patokanBersih = usulanPatokan?.trim() ?? '';
    final alamatBersih =
        (usulanAlamat?.trim().isNotEmpty ?? false)
            ? usulanAlamat!.trim()
            : usulanLokasi?.alamatPeta?.trim();
    final kabKotaBersih = usulanLokasi?.kabupatenKota?.trim();

    final http.Response respons;
    if (fotoTambahan.isEmpty) {
      final payload = <String, Object?>{
        'permintaan_id': permintaanId,
        if (penjelasanBersih.isNotEmpty) 'penjelasan': penjelasanBersih,
        if (usulanLokasi != null) ...<String, Object?>{
          'usulan_latitude': usulanLokasi.latitude,
          'usulan_longitude': usulanLokasi.longitude,
          'usulan_kecamatan': usulanLokasi.kecamatan,
          'usulan_patokan': patokanBersih,
          'usulan_metode_lokasi': usulanLokasi.metodeLokasi.name,
          'usulan_waktu_konfirmasi_lokasi_utc':
              usulanLokasi.dikonfirmasiAtUtc.toUtc().toIso8601String(),
          if (alamatBersih != null && alamatBersih.isNotEmpty)
            'usulan_alamat': alamatBersih,
          if (kabKotaBersih != null && kabKotaBersih.isNotEmpty)
            'usulan_kabupaten_kota': kabKotaBersih,
        } else ...<String, Object?>{
          if (alamatBersih != null && alamatBersih.isNotEmpty)
            'usulan_alamat': alamatBersih,
          if (patokanBersih.isNotEmpty) 'usulan_patokan': patokanBersih,
        },
      };
      respons = await _jalankan(() {
        return _client
            .post(
              _uri('/api/warga/laporan/$kode/klarifikasi'),
              headers: _headersJson(token: token),
              body: jsonEncode(payload),
            )
            .timeout(_timeout);
      });
    } else {
      final request = http.MultipartRequest(
        'POST',
        _uri('/api/warga/laporan/$kode/klarifikasi'),
      );
      request.headers['Accept'] = 'application/json';
      request.headers['Authorization'] = 'Bearer $token';

      request.fields['permintaan_id'] = permintaanId.toString();
      if (penjelasanBersih.isNotEmpty) {
        request.fields['penjelasan'] = penjelasanBersih;
      }
      if (usulanLokasi != null) {
        request.fields['usulan_latitude'] = usulanLokasi.latitude.toString();
        request.fields['usulan_longitude'] = usulanLokasi.longitude.toString();
        request.fields['usulan_kecamatan'] = usulanLokasi.kecamatan;
        request.fields['usulan_patokan'] = patokanBersih;
        request.fields['usulan_metode_lokasi'] = usulanLokasi.metodeLokasi.name;
        request.fields['usulan_waktu_konfirmasi_lokasi_utc'] =
            usulanLokasi.dikonfirmasiAtUtc.toUtc().toIso8601String();
        if (alamatBersih != null && alamatBersih.isNotEmpty) {
          request.fields['usulan_alamat'] = alamatBersih;
        }
        if (kabKotaBersih != null && kabKotaBersih.isNotEmpty) {
          request.fields['usulan_kabupaten_kota'] = kabKotaBersih;
        }
      } else {
        if (alamatBersih != null && alamatBersih.isNotEmpty) {
          request.fields['usulan_alamat'] = alamatBersih;
        }
        if (patokanBersih.isNotEmpty) {
          request.fields['usulan_patokan'] = patokanBersih;
        }
      }

      for (final item in fotoTambahan) {
        final namaBerkas = _pastikanEkstensiNama(
          item.namaBerkas,
          item.mimeType,
        );
        request.files.add(
          http.MultipartFile.fromBytes(
            'foto_tambahan[]',
            Uint8List.fromList(item.dataFoto),
            filename: namaBerkas,
            contentType: http.MediaType.parse(item.mimeType),
          ),
        );
      }

      final streamed = await _jalankan(
        () => _client.send(request).timeout(_timeout),
      );
      respons = await http.Response.fromStream(streamed);
    }

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(respons.statusCode, body);
    }

    final data = _unwrapDataMap(body);
    final laporanMap = _bacaMap(data, const ['laporan']) ?? data;
    if (_bacaString(laporanMap, const ['kode_laporan', 'kode']) != null) {
      return _parseDetailLaporan(
        body,
        token: token,
        fallbackNamaPelapor: fallbackNamaWarga,
      );
    }
    return ambilDetailLaporanWarga(
      token: token,
      kodeLaporan: kodeLaporan,
      fallbackNamaWarga: fallbackNamaWarga,
    );
  }

  Future<Uint8List> unduhFotoPrivat({
    required String token,
    required String url,
  }) async {
    final uri = GubApiConfig.resolveMediaUri(
      url,
      baseUrlOverride: _baseUrlOverride,
    );
    final respons = await _jalankan(() {
      return _client
          .get(
            uri,
            headers: <String, String>{
              'Authorization': 'Bearer $token',
              'Accept': 'image/jpeg, image/png, image/*, application/octet-stream',
            },
          )
          .timeout(_timeout);
    });

    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      Map<String, Object?>? body;
      try {
        body = _parseJsonBody(respons);
      } catch (_) {}
      throw _buatException(
        respons.statusCode,
        body ?? const <String, Object?>{},
        fallbackMessage: 'Foto privat gagal dimuat (HTTP ${respons.statusCode}).',
      );
    }

    if (respons.bodyBytes.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        message: 'Berkas foto dari server kosong.',
      );
    }

    return Uint8List.fromList(respons.bodyBytes);
  }

  /// Membaca daftar notifikasi Warga (`GET /api/warga/notifikasi`).
  /// Kirim `?belum_dibaca=1` bila [hanyaBelumDibaca] bernilai `true`.
  Future<DaftarNotifikasiWargaApi> ambilNotifikasiWarga({
    required String token,
    bool hanyaBelumDibaca = false,
  }) async {
    final query = hanyaBelumDibaca
        ? const <String, String>{'belum_dibaca': '1'}
        : null;
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/warga/notifikasi', query),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(
        respons.statusCode,
        body,
        fallbackMessage: 'Notifikasi belum dapat dimuat dari server.',
      );
    }

    return _parseDaftarNotifikasiWarga(body);
  }

  /// Menandai satu notifikasi Warga sudah dibaca (`POST /api/warga/notifikasi/{id}/baca`)
  /// dengan body kosong.
  Future<({NotifikasiWargaApi? notifikasi, int? total, int? belumDibaca})>
  tandaiNotifikasiWargaDibaca({
    required String token,
    required int notifikasiId,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/warga/notifikasi/$notifikasiId/baca'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(
        respons.statusCode,
        body,
        fallbackMessage: 'Notifikasi belum dapat ditandai dibaca.',
      );
    }

    final meta = _bacaMap(body, const ['meta']);
    final dataObj = _bacaMap(body, const ['data']);
    final notifObj =
        _bacaMap(dataObj, const ['notifikasi', 'item']) ?? dataObj;
    final notifikasi =
        notifObj != null &&
            _bacaInt(notifObj, const ['id', 'notifikasi_id', 'id_notifikasi']) !=
                null
        ? _parseNotifikasiWargaItem(notifObj)
        : null;
    final total =
        _bacaInt(meta, const ['total']) ?? _bacaInt(body, const ['total']);
    final belumDibaca =
        _bacaInt(meta, const ['belum_dibaca', 'unread_count']) ??
        _bacaInt(body, const ['belum_dibaca', 'unread_count']) ??
        _bacaInt(dataObj, const ['belum_dibaca', 'unread_count']);

    return (notifikasi: notifikasi, total: total, belumDibaca: belumDibaca);
  }

  /// Menandai semua notifikasi Warga sudah dibaca (`POST /api/warga/notifikasi/baca-semua`)
  /// dengan body kosong.
  Future<({int? total, int? belumDibaca, int? diperbarui})>
  tandaiSemuaNotifikasiWargaDibaca({required String token}) async {
    final respons = await _jalankan(() {
      return _client
          .post(
            _uri('/api/warga/notifikasi/baca-semua'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(
        respons.statusCode,
        body,
        fallbackMessage: 'Semua notifikasi belum dapat ditandai dibaca.',
      );
    }

    final meta = _bacaMap(body, const ['meta']);
    final dataObj = _bacaMap(body, const ['data']);
    final total =
        _bacaInt(meta, const ['total']) ??
        _bacaInt(dataObj, const ['total']) ??
        _bacaInt(body, const ['total']);
    final belumDibaca =
        _bacaInt(meta, const ['belum_dibaca', 'unread_count']) ??
        _bacaInt(dataObj, const ['belum_dibaca', 'unread_count']) ??
        _bacaInt(body, const ['belum_dibaca', 'unread_count']);
    final diperbarui =
        _bacaInt(meta, const ['diperbarui', 'updated_count', 'ditandai']) ??
        _bacaInt(dataObj, const ['diperbarui', 'updated_count', 'ditandai']) ??
        _bacaInt(body, const ['diperbarui', 'updated_count', 'ditandai']);

    return (total: total, belumDibaca: belumDibaca, diperbarui: diperbarui);
  }

  /// Membaca profil & status ketersediaan Petugas (`GET /api/petugas/ketersediaan`).
  Future<KetersediaanPetugasApi> ambilKetersediaanPetugas({
    required String token,
  }) async {
    final respons = await _jalankan(() {
      return _client
          .get(
            _uri('/api/petugas/ketersediaan'),
            headers: _headersAuth(token),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode == 404) {
      final ex = _buatException(respons.statusCode, body);
      final pesanServer = _bacaString(body, const ['message', 'pesan', 'error']);
      throw ApiException(
        statusCode: 404,
        conflictCode: ex.conflictCode,
        message: (pesanServer != null && pesanServer.isNotEmpty)
            ? pesanServer
            : 'Profil Petugas belum tersedia di server. Hubungi Admin untuk melengkapi data profil Petugas Anda.',
        fieldErrors: ex.fieldErrors,
      );
    }
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(
        respons.statusCode,
        body,
        fallbackMessage: 'Ketersediaan Petugas belum dapat dimuat.',
      );
    }

    return _parseKetersediaanPetugasApi(body);
  }

  /// Menyimpan perubahan status, catatan, dan ketersediaan mingguan (bila diubah)
  /// pada `PUT /api/petugas/ketersediaan`.
  Future<KetersediaanPetugasApi> simpanKetersediaanPetugas({
    required String token,
    required String statusKetersediaan,
    String? catatanKetersediaan,
    Map<HariKetersediaan, List<int>>? ketersediaanMingguan,
  }) async {
    final catatanBersih = catatanKetersediaan?.trim() ?? '';
    Map<String, List<int>>? mapMingguan;
    if (ketersediaanMingguan != null) {
      mapMingguan = <String, List<int>>{};
      for (final hari in HariKetersediaan.values) {
        final jamUnik = (ketersediaanMingguan[hari] ?? const <int>[])
            .where((j) => j >= 0 && j <= 23)
            .toSet()
            .toList()
          ..sort();
        if (jamUnik.isNotEmpty) {
          mapMingguan[hari.name] = jamUnik;
        }
      }
    }
    final payload = <String, Object?>{
      'status_ketersediaan': statusKetersediaan.trim(),
      'catatan_ketersediaan': catatanBersih.isEmpty ? null : catatanBersih,
      'ketersediaan_mingguan': ?mapMingguan,
    };

    final respons = await _jalankan(() {
      return _client
          .put(
            _uri('/api/petugas/ketersediaan'),
            headers: _headersJson(token: token),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    });

    final body = _parseJsonBody(respons);
    if (respons.statusCode == 404) {
      final ex = _buatException(respons.statusCode, body);
      final pesanServer = _bacaString(body, const ['message', 'pesan', 'error']);
      throw ApiException(
        statusCode: 404,
        conflictCode: ex.conflictCode,
        message: (pesanServer != null && pesanServer.isNotEmpty)
            ? pesanServer
            : 'Profil Petugas belum tersedia di server. Hubungi Admin untuk melengkapi data profil Petugas Anda.',
        fieldErrors: ex.fieldErrors,
      );
    }
    if (respons.statusCode < 200 || respons.statusCode >= 300) {
      throw _buatException(
        respons.statusCode,
        body,
        fallbackMessage: 'Perubahan ketersediaan belum dapat disimpan.',
      );
    }

    return _parseKetersediaanPetugasApi(body);
  }

  DaftarNotifikasiWargaApi _parseDaftarNotifikasiWarga(
    Map<String, Object?> body,
  ) {
    final rawData = body['data'];
    final List<dynamic> listMentah;
    Map<String, Object?>? meta = _bacaMap(body, const ['meta']);

    if (rawData is List) {
      listMentah = rawData;
    } else if (rawData is Map) {
      final dataMap = rawData.cast<String, Object?>();
      meta ??= _bacaMap(dataMap, const ['meta']);
      listMentah =
          _bacaList(dataMap, const ['items', 'notifikasi', 'data']) ??
          const <dynamic>[];
    } else {
      listMentah =
          _bacaList(body, const ['items', 'notifikasi']) ?? const <dynamic>[];
    }

    final items = <NotifikasiWargaApi>[];
    for (final raw in listMentah) {
      if (raw is! Map) continue;
      items.add(_parseNotifikasiWargaItem(raw.cast<String, Object?>()));
    }

    final total =
        _bacaInt(meta, const ['total']) ??
        _bacaInt(body, const ['total']) ??
        items.length;
    final belumDibaca =
        _bacaInt(meta, const ['belum_dibaca', 'unread_count']) ??
        _bacaInt(body, const ['belum_dibaca', 'unread_count']) ??
        items.where((e) => !e.sudahDibaca).length;

    return DaftarNotifikasiWargaApi(
      items: List<NotifikasiWargaApi>.unmodifiable(items),
      total: total < 0 ? 0 : total,
      belumDibaca: belumDibaca < 0 ? 0 : belumDibaca,
    );
  }

  NotifikasiWargaApi _parseNotifikasiWargaItem(Map<String, Object?> map) {
    final laporanMap = _bacaMap(map, const ['laporan']);
    final id =
        _bacaInt(map, const ['id', 'notifikasi_id', 'id_notifikasi']) ?? 0;
    final judul =
        _bacaString(map, const ['judul', 'title']) ?? 'Pembaruan Laporan';
    final pesan =
        _bacaString(map, const ['pesan', 'ringkasan', 'isi', 'message', 'body']) ??
        '';
    final jenis = _bacaString(map, const ['jenis', 'tipe', 'type']);
    final kodeLaporan =
        _bacaString(map, const ['kode_laporan', 'kode']) ??
        _bacaString(laporanMap, const ['kode_laporan', 'kode']);
    final laporanId =
        _bacaInt(map, const ['laporan_id', 'id_laporan']) ??
        _bacaInt(laporanMap, const ['id', 'laporan_id', 'id_laporan']);
    final dibuatAtUtc =
        _bacaWaktuUtc(map, const [
          'dibuat_pada_utc',
          'dibuat_at_utc',
          'created_at_utc',
          'created_at',
          'waktu_utc',
        ]) ??
        DateTime.now().toUtc();
    final dibacaAtUtc = _bacaWaktuUtc(map, const [
      'dibaca_pada_utc',
      'dibaca_at_utc',
      'read_at_utc',
      'read_at',
    ]);
    final sudahDibaca =
        _bacaBool(map, const ['sudah_dibaca', 'is_read', 'dibaca']) ??
        (dibacaAtUtc != null);

    return NotifikasiWargaApi(
      id: id,
      judul: judul,
      pesan: pesan,
      jenis: jenis,
      kodeLaporan: kodeLaporan,
      laporanId: laporanId,
      dibuatAtUtc: dibuatAtUtc,
      dibacaAtUtc: dibacaAtUtc,
      sudahDibaca: sudahDibaca,
    );
  }

  KetersediaanPetugasApi _parseKetersediaanPetugasApi(
    Map<String, Object?> body,
  ) {
    final data = _unwrapDataMap(body);
    final profil =
        _bacaMap(data, const ['profil', 'petugas', 'user']) ??
        _bacaMap(body, const ['profil', 'petugas']);
    final meta = _bacaMap(body, const ['meta']);

    final userId =
        _bacaInt(profil, const ['user_id', 'id']) ??
        _bacaInt(data, const ['user_id', 'id']);
    final nama =
        _bacaString(profil, const ['nama', 'name']) ??
        _bacaString(data, const ['nama', 'name']) ??
        'Petugas';
    final email =
        _bacaString(profil, const ['email']) ??
        _bacaString(data, const ['email']);
    final kodePegawai =
        _bacaString(profil, const ['kode_pegawai']) ??
        _bacaString(data, const ['kode_pegawai']);
    final peranOperasional =
        _bacaString(profil, const ['peran_operasional']) ??
        _bacaString(data, const ['peran_operasional']);
    final peranOperasionalLabel =
        _bacaString(profil, const ['peran_operasional_label']) ??
        _bacaString(data, const ['peran_operasional_label']);
    final aktif =
        _bacaBool(profil, const ['aktif', 'is_active']) ??
        _bacaBool(data, const ['aktif', 'is_active']) ??
        true;

    final statusKetersediaan =
        _bacaString(data, const ['status_ketersediaan', 'status']) ??
        _bacaString(profil, const ['status_ketersediaan', 'status']) ??
        'tersedia';
    final statusKetersediaanLabel =
        _bacaString(data, const ['status_ketersediaan_label', 'status_label']) ??
        _bacaString(profil, const ['status_ketersediaan_label', 'status_label']);
    final catatanKetersediaan =
        _bacaString(data, const ['catatan_ketersediaan', 'catatan']) ??
        _bacaString(profil, const ['catatan_ketersediaan', 'catatan']) ??
        '';
    final jumlahPenugasanAktif =
        _bacaInt(data, const ['jumlah_penugasan_aktif']) ??
        _bacaInt(profil, const ['jumlah_penugasan_aktif']) ??
        _bacaInt(meta, const ['jumlah_penugasan_aktif']) ??
        _bacaInt(body, const ['jumlah_penugasan_aktif']) ??
        0;
    final diperbaruiAtUtc =
        _bacaWaktuUtc(data, const [
          'diperbarui_pada_utc',
          'diperbarui_at_utc',
          'updated_at_utc',
          'updated_at',
        ]) ??
        _bacaWaktuUtc(profil, const [
          'diperbarui_pada_utc',
          'diperbarui_at_utc',
          'updated_at_utc',
          'updated_at',
        ]);

    final rawPilihan =
        data['pilihan_status'] ??
        body['pilihan_status'] ??
        meta?['pilihan_status'] ??
        profil?['pilihan_status'];
    final pilihanStatus = _parsePilihanStatusKetersediaan(rawPilihan);

    final rawPola =
        data['ketersediaan_mingguan'] ??
        profil?['ketersediaan_mingguan'] ??
        data['pola_mingguan'] ??
        data['slot_mingguan'] ??
        data['jadwal_mingguan'] ??
        profil?['pola_mingguan'];
    final flagMendukung =
        _bacaBool(data, const ['mendukung_ketersediaan_mingguan']) ??
        _bacaBool(body, const ['mendukung_ketersediaan_mingguan']) ??
        _bacaBool(meta, const ['mendukung_ketersediaan_mingguan']) ??
        _bacaBool(profil, const ['mendukung_ketersediaan_mingguan']);
    final mendukungMingguan = flagMendukung ?? (rawPola != null);

    final flagTersimpan =
        _bacaBool(data, const ['pola_mingguan_tersimpan']) ??
        _bacaBool(body, const ['pola_mingguan_tersimpan']) ??
        _bacaBool(meta, const ['pola_mingguan_tersimpan']) ??
        _bacaBool(profil, const ['pola_mingguan_tersimpan']);
    final polaTersimpan = mendukungMingguan && (flagTersimpan ?? (rawPola != null));

    final hasilPola = _parsePolaMingguanKetersediaan(rawPola);
    final zonaWaktu =
        _bacaString(data, const ['zona_waktu']) ??
        _bacaString(meta, const ['zona_waktu']) ??
        _bacaString(body, const ['zona_waktu']) ??
        'Asia/Jakarta';
    final rawDaftarHari =
        _bacaList(data, const ['daftar_hari']) ??
        _bacaList(meta, const ['daftar_hari']) ??
        _bacaList(body, const ['daftar_hari']);
    final daftarHari = rawDaftarHari != null && rawDaftarHari.isNotEmpty
        ? rawDaftarHari
              .map((e) => e.toString().trim().toLowerCase())
              .where((e) => e.isNotEmpty)
              .toList(growable: false)
        : const <String>[
            'senin',
            'selasa',
            'rabu',
            'kamis',
            'jumat',
            'sabtu',
            'minggu',
          ];
    final totalSlotMingguan =
        _bacaInt(data, const ['total_slot_mingguan']) ??
        _bacaInt(meta, const ['total_slot_mingguan']) ??
        _bacaInt(body, const ['total_slot_mingguan']);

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
      jumlahPenugasanAktif: jumlahPenugasanAktif < 0 ? 0 : jumlahPenugasanAktif,
      pilihanStatus: List<PilihanStatusKetersediaanApi>.unmodifiable(
        pilihanStatus,
      ),
      polaMingguan: hasilPola.pola,
      mendukungKetersediaanMingguan: mendukungMingguan,
      polaMingguanTersimpan: polaTersimpan,
      zonaWaktu: zonaWaktu,
      daftarHari: List<String>.unmodifiable(daftarHari),
      totalSlotMingguan: totalSlotMingguan,
      diperbaruiAtUtc: diperbaruiAtUtc,
    );
  }

  ({bool tersedia, Map<HariKetersediaan, List<int>> pola})
  _parsePolaMingguanKetersediaan(Object? raw) {
    if (raw == null) {
      return (tersedia: false, pola: const <HariKetersediaan, List<int>>{});
    }
    final hasil = <HariKetersediaan, Set<int>>{
      for (final h in HariKetersediaan.values) h: <int>{},
    };
    HariKetersediaan? parseHari(Object? nilai) {
      final t = nilai?.toString().trim().toLowerCase() ?? '';
      return switch (t) {
        'senin' || 'sen' || '1' || 'monday' => HariKetersediaan.senin,
        'selasa' || 'sel' || '2' || 'tuesday' => HariKetersediaan.selasa,
        'rabu' || 'rab' || '3' || 'wednesday' => HariKetersediaan.rabu,
        'kamis' || 'kam' || '4' || 'thursday' => HariKetersediaan.kamis,
        'jumat' || 'jum' || '5' || 'friday' => HariKetersediaan.jumat,
        'sabtu' || 'sab' || '6' || 'saturday' => HariKetersediaan.sabtu,
        'minggu' || 'min' || '7' || '0' || 'sunday' => HariKetersediaan.minggu,
        _ => null,
      };
    }

    int? parseJamAngka(Object? nilai) {
      if (nilai is int) return nilai;
      if (nilai is num) return nilai.toInt();
      if (nilai is String) {
        final bersih = nilai.trim();
        final langsung = int.tryParse(bersih);
        if (langsung != null) return langsung;
        final match = RegExp(r'^(\d{1,2})[:\.]').firstMatch(bersih);
        if (match != null) return int.tryParse(match.group(1)!);
      }
      return null;
    }

    if (raw is Map) {
      for (final entry in raw.entries) {
        final hari = parseHari(entry.key);
        if (hari == null) continue;
        final val = entry.value;
        if (val is List) {
          for (final item in val) {
            if (item is Map) {
              final m = item.cast<String, Object?>();
              final mulai = parseJamAngka(m['jam_mulai'] ?? m['mulai']);
              final selesai = parseJamAngka(m['jam_selesai'] ?? m['selesai']);
              if (mulai != null && selesai != null && selesai > mulai) {
                for (var j = mulai; j < selesai; j++) {
                  if (j >= 0 && j <= 23) hasil[hari]!.add(j);
                }
              } else if (mulai != null && mulai >= 0 && mulai <= 23) {
                hasil[hari]!.add(mulai);
              }
            } else {
              final jam = parseJamAngka(item);
              if (jam != null && jam >= 0 && jam <= 23) hasil[hari]!.add(jam);
            }
          }
        }
      }
    } else if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final m = item.cast<String, Object?>();
        final hari = parseHari(m['hari'] ?? m['day'] ?? m['hari_ke']);
        if (hari == null) continue;
        final slotList =
            m['slot'] ??
            m['jam'] ??
            m['jam_mulai_daftar'] ??
            (m['jam_mulai'] is List ? m['jam_mulai'] : null);
        if (slotList is List) {
          for (final s in slotList) {
            final jam = parseJamAngka(s);
            if (jam != null && jam >= 0 && jam <= 23) hasil[hari]!.add(jam);
          }
        } else {
          final mulai = parseJamAngka(m['jam_mulai'] ?? m['mulai']);
          final selesai = parseJamAngka(m['jam_selesai'] ?? m['selesai']);
          if (mulai != null && selesai != null && selesai > mulai) {
            for (var j = mulai; j < selesai; j++) {
              if (j >= 0 && j <= 23) hasil[hari]!.add(j);
            }
          } else if (mulai != null && mulai >= 0 && mulai <= 23) {
            hasil[hari]!.add(mulai);
          }
        }
      }
    }

    return (
      tersedia: true,
      pola: Map<HariKetersediaan, List<int>>.unmodifiable({
        for (final entry in hasil.entries)
          entry.key: List<int>.unmodifiable(entry.value.toList()..sort()),
      }),
    );
  }

  List<PilihanStatusKetersediaanApi> _parsePilihanStatusKetersediaan(
    Object? raw,
  ) {
    final hasil = <PilihanStatusKetersediaanApi>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          final kode = item.trim();
          hasil.add(
            PilihanStatusKetersediaanApi(
              kode: kode,
              label: PilihanStatusKetersediaanApi.formatLabelFallback(kode),
            ),
          );
        } else if (item is Map) {
          final m = item.cast<String, Object?>();
          final kode = _bacaString(m, const ['kode', 'value', 'status', 'id']);
          if (kode == null || kode.isEmpty) continue;
          final label =
              _bacaString(m, const ['label', 'nama', 'name']) ??
              PilihanStatusKetersediaanApi.formatLabelFallback(kode);
          final deskripsi = _bacaString(m, const [
            'deskripsi',
            'keterangan',
            'description',
          ]);
          hasil.add(
            PilihanStatusKetersediaanApi(
              kode: kode,
              label: label,
              deskripsi: deskripsi,
            ),
          );
        }
      }
    } else if (raw is Map) {
      for (final entry in raw.entries) {
        final kode = entry.key.toString().trim();
        if (kode.isEmpty) continue;
        final val = entry.value;
        final label = (val is String && val.trim().isNotEmpty)
            ? val.trim()
            : PilihanStatusKetersediaanApi.formatLabelFallback(kode);
        hasil.add(PilihanStatusKetersediaanApi(kode: kode, label: label));
      }
    }
    return hasil;
  }

  Future<T> _jalankan<T>(Future<T> Function() aksi) async {
    try {
      return await aksi();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        message:
            'Koneksi ke server melebihi batas waktu. Pastikan backend aktif dan coba lagi.',
      );
    } catch (_) {
      throw const ApiException(
        message:
            'Tidak dapat terhubung ke server API. Periksa koneksi atau pastikan backend berjalan.',
      );
    }
  }

  Map<String, Object?> _parseJsonBody(http.Response respons) {
    if (respons.bodyBytes.isEmpty) return const <String, Object?>{};
    try {
      final decoded = jsonDecode(utf8.decode(respons.bodyBytes));
      if (decoded is Map) {
        return decoded.cast<String, Object?>();
      }
      if (decoded is List) {
        return <String, Object?>{'data': decoded};
      }
      return const <String, Object?>{};
    } catch (_) {
      return const <String, Object?>{};
    }
  }

  Map<String, Object?> _unwrapDataMap(Map<String, Object?> body) {
    final inner = body['data'];
    if (inner is Map) return inner.cast<String, Object?>();
    return body;
  }

  ApiException _buatException(
    int statusCode,
    Map<String, Object?> body, {
    String? fallbackMessage,
  }) {
    final fieldErrors = <String, List<String>>{};
    final rawErrors = body['errors'] ?? body['galat'];
    if (rawErrors is Map) {
      for (final entry in rawErrors.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is List) {
          final list = value
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList(growable: false);
          if (list.isNotEmpty) fieldErrors[key] = list;
        } else if (value != null && value.toString().trim().isNotEmpty) {
          fieldErrors[key] = [value.toString().trim()];
        }
      }
    }

    final dataMap = _unwrapDataMap(body);
    final conflictCode =
        _bacaString(body, const ['conflict_code', 'code']) ??
        _bacaString(dataMap, const ['conflict_code', 'code']);

    final pesanServer =
        _bacaString(body, const ['message', 'pesan', 'error']) ??
        (fieldErrors.isNotEmpty ? fieldErrors.values.first.first : null);

    final slotErrors = _ekstrakGalatSlot(fieldErrors, pesanServer);
    final unavailableReasons = _ekstrakUnavailableReasons(body, dataMap);

    final pesanDefault = switch (statusCode) {
      401 => 'Sesi tidak valid atau telah berakhir. Silakan masuk kembali.',
      403 => 'Akun Anda tidak memiliki akses ke sumber daya ini.',
      404 => 'Data laporan tidak ditemukan di server.',
      409 => _pesanKonflikDefault(conflictCode),
      422 => 'Data yang dikirim belum memenuhi ketentuan. Periksa kembali isian Anda.',
      _ => fallbackMessage ?? 'Terjadi gangguan pada server (HTTP $statusCode).',
    };

    return ApiException(
      statusCode: statusCode,
      conflictCode: conflictCode,
      message: (pesanServer != null && pesanServer.isNotEmpty)
          ? pesanServer
          : pesanDefault,
      fieldErrors: Map<String, List<String>>.unmodifiable(fieldErrors),
      slotErrors: Map<int, String>.unmodifiable(slotErrors),
      unavailableReasons: List<String>.unmodifiable(unavailableReasons),
    );
  }

  List<String> _ekstrakUnavailableReasons(
    Map<String, Object?> body,
    Map<String, Object?> dataMap,
  ) {
    final raw =
        body['unavailable_reasons'] ??
        dataMap['unavailable_reasons'];
    final hasil = <String>[];
    void tambah(String teks) {
      final bersih = teks.trim();
      if (bersih.isNotEmpty && !hasil.contains(bersih)) {
        hasil.add(bersih);
      }
    }

    String? formatItemMap(Map<String, Object?> m, {String? keyFallback}) {
      final nama = _bacaString(m, const ['nama', 'name', 'petugas_nama']);
      final alasan = _bacaString(m, const [
        'reason',
        'alasan',
        'alasan_tidak_tersedia',
        'message',
        'pesan',
      ]);
      if (nama != null && alasan != null) return '$nama — $alasan';
      if (alasan != null) {
        return keyFallback != null ? 'Petugas #$keyFallback — $alasan' : alasan;
      }
      if (nama != null) return nama;
      return null;
    }

    if (raw is List) {
      for (final item in raw) {
        if (item is String) {
          tambah(item);
        } else if (item is Map) {
          final teks = formatItemMap(item.cast<String, Object?>());
          if (teks != null) tambah(teks);
        } else if (item != null) {
          tambah(item.toString());
        }
      }
    } else if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key.toString().trim();
        final val = entry.value;
        if (val is String) {
          tambah(
            RegExp(r'^\d+$').hasMatch(key)
                ? (val.contains('—') || val.contains(':')
                    ? val
                    : 'Petugas #$key — $val')
                : '$key — $val',
          );
        } else if (val is List) {
          for (final item in val) {
            if (item != null) tambah(item.toString());
          }
        } else if (val is Map) {
          final teks = formatItemMap(
            val.cast<String, Object?>(),
            keyFallback: key.isEmpty ? null : key,
          );
          if (teks != null) tambah(teks);
        }
      }
    }
    return hasil;
  }

  static String _pesanKonflikDefault(String? conflictCode) =>
      switch (conflictCode?.trim().toLowerCase()) {
        'stale_version' =>
          'Versi laporan sudah berubah karena ada pembaruan lain. Detail dimuat ulang; tinjau ulang sebelum menyimpan.',
        'stale_permintaan' =>
          'Permintaan klarifikasi sudah berubah ke putaran terbaru. Detail dan formulir telah diperbarui.',
        'already_replied' =>
          'Permintaan klarifikasi ini sudah dibalas sebelumnya. Detail telah dimuat ulang.',
        'menunggu_balasan_warga' || 'awaiting_warga_reply' =>
          'Laporan masih menunggu balasan klarifikasi dari Warga.',
        'status_final' || 'already_finalized' =>
          'Laporan sudah memiliki keputusan akhir dan tidak dapat diubah lagi.',
        'invalid_laporan_status' =>
          'Status laporan saat ini tidak memungkinkan pembuatan jadwal. Detail laporan dimuat ulang.',
        'active_schedule_exists' =>
          'Laporan ini sudah memiliki jadwal aktif. Detail laporan dimuat ulang.',
        'petugas_unavailable' =>
          'Sebagian petugas terpilih tidak tersedia pada slot waktu ini. Daftar ketersediaan petugas dimuat ulang.',
        'petugas_schedule_conflict' =>
          'Sebagian petugas terpilih bentrok dengan jadwal lain pada waktu ini. Daftar ketersediaan petugas dimuat ulang.',
        'awaiting_admin_review' =>
          'Bukti foto after sebelumnya masih menunggu tinjauan Admin. Detail penugasan dimuat ulang.',
        'already_completed' =>
          'Penugasan ini sudah selesai sebelumnya. Detail penugasan dimuat ulang.',
        'stale_foto_after' =>
          'Bukti foto after yang ditinjau sudah terganti oleh bukti terbaru. Detail dimuat ulang; tinjau foto terbaru sebelum mengambil keputusan.',
        'no_pending_foto_after' =>
          'Tidak ada bukti foto after yang sedang menunggu tinjauan pada jadwal ini. Detail dimuat ulang.',
        _ =>
          'Data di server telah berubah. Detail dimuat ulang untuk menyesuaikan status terbaru.',
      };

  Map<int, String> _ekstrakGalatSlot(
    Map<String, List<String>> fieldErrors,
    String? pesanUmum,
  ) {
    final hasil = <int, String>{};
    final polaSlotKey = RegExp(r'(?:foto[_\.](\d)|foto_metadata\.(\d))');
    final polaSlotPesan = RegExp(
      r'(?:foto|slot)\s*([123])',
      caseSensitive: false,
    );

    void tambahSlot(int slot, String pesan) {
      if (slot < 1 || slot > 3) return;
      hasil.putIfAbsent(slot, () => pesan);
    }

    for (final entry in fieldErrors.entries) {
      final pesan = entry.value.first;
      final matchKey = polaSlotKey.firstMatch(entry.key);
      if (matchKey != null) {
        final rawNum = matchKey.group(1) ?? matchKey.group(2);
        final angka = int.tryParse(rawNum ?? '');
        if (angka != null) {
          // foto.0 -> slot 1, foto_1 -> slot 1
          final slot = entry.key.startsWith('foto.') ? angka + 1 : angka;
          tambahSlot(slot, pesan);
        }
      }

      for (final m in polaSlotPesan.allMatches(pesan)) {
        final slot = int.tryParse(m.group(1) ?? '');
        if (slot != null) tambahSlot(slot, pesan);
      }
    }

    if (pesanUmum != null) {
      for (final m in polaSlotPesan.allMatches(pesanUmum)) {
        final slot = int.tryParse(m.group(1) ?? '');
        if (slot != null) tambahSlot(slot, pesanUmum);
      }
    }

    return hasil;
  }

  AkunAktif _parseAkun(Map<String, Object?> map, String token) {
    final id = _bacaInt(map, const ['id', 'user_id', 'id_user']) ?? 0;
    final nama = _bacaString(map, const ['name', 'nama']) ?? 'Pengguna';
    final email = _bacaString(map, const ['email']) ?? '';
    final peran = PeranAkun.dariServer(map['role'] ?? map['peran']);
    if (peran == null) {
      throw const ApiException(
        statusCode: 403,
        message: 'Role akun dari server tidak dikenali.',
      );
    }
    return AkunAktif.dariApi(
      id: id,
      nama: nama,
      email: email,
      peran: peran,
      token: token,
    );
  }

  MetaDaftarLaporanAdminApi? _parseMetaDaftarAdmin(Map<String, Object?> body) {
    final metaRaw = _bacaMap(body, const ['meta']);
    if (metaRaw == null) return null;

    final total = _bacaInt(metaRaw, const ['total']);
    final filteredTotal = _bacaInt(metaRaw, const ['filtered_total']);
    final balasanBelumDitinjau = _bacaInt(metaRaw, const [
      'balasan_belum_ditinjau',
    ]);
    final fotoAfterPerluVerifikasi = _bacaInt(metaRaw, const [
      'foto_after_perlu_verifikasi',
    ]);

    final ringkasanRaw = _bacaMap(metaRaw, const ['ringkasan_status']);
    final ringkasan = <String, int>{};
    if (ringkasanRaw != null) {
      for (final entry in ringkasanRaw.entries) {
        final key = entry.key.trim();
        final rawVal = entry.value;
        int? angka;
        if (rawVal is int) {
          angka = rawVal;
        } else if (rawVal is num) {
          angka = rawVal.toInt();
        } else if (rawVal is String) {
          angka = int.tryParse(rawVal.trim());
        }
        if (key.isNotEmpty && angka != null && angka >= 0) {
          ringkasan[key] = angka;
        }
      }
    }

    if (total == null &&
        filteredTotal == null &&
        ringkasan.isEmpty &&
        balasanBelumDitinjau == null &&
        fotoAfterPerluVerifikasi == null) {
      return null;
    }

    return MetaDaftarLaporanAdminApi(
      total: total,
      filteredTotal: filteredTotal,
      ringkasanStatus: Map<String, int>.unmodifiable(ringkasan),
      balasanBelumDitinjau: balasanBelumDitinjau,
      fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
    );
  }

  List<RingkasanLaporanApi> _parseDaftarRingkasan(Map<String, Object?> body) {
    final raw = body['data'] is List
        ? body['data'] as List
        : (_bacaList(_unwrapDataMap(body), const ['laporan', 'items', 'data']) ??
              const <dynamic>[]);

    final daftar = <RingkasanLaporanApi>[];
    for (final item in raw) {
      if (item is! Map) continue;
      daftar.add(_parseRingkasanItem(item.cast<String, Object?>()));
    }
    return List<RingkasanLaporanApi>.unmodifiable(daftar);
  }

  RingkasanLaporanApi _parseRingkasanItem(Map<String, Object?> map) {
    final id = _bacaInt(map, const ['id', 'id_laporan']) ?? 0;
    final kode = _bacaString(map, const ['kode_laporan', 'kode']) ?? 'GUB-$id';
    final statusMentah =
        _bacaString(map, const ['status_penanganan', 'status']) ?? 'Baru';
    final status = _parseStatus(statusMentah);
    final kategoriObj = _bacaMap(map, const ['kategori']);
    final namaKategori =
        _bacaString(map, const [
          'kategori_nama_snapshot',
          'nama_kategori_saat_kirim',
          'nama_kategori',
        ]) ??
        _bacaString(kategoriObj, const ['nama', 'nama_kategori']) ??
        'Kategori';
    final lokasiObj = _bacaMap(map, const ['lokasi']);
    final kecamatan =
        _bacaString(lokasiObj, const ['kecamatan']) ??
        _bacaString(map, const ['kecamatan']) ??
        '-';
    final alamat =
        _bacaString(lokasiObj, const ['alamat', 'alamat_peta']) ??
        _bacaString(map, const ['alamat', 'alamat_peta']);
    final patokan =
        _bacaString(lokasiObj, const ['patokan', 'deskripsi_lokasi']) ??
        _bacaString(map, const ['patokan', 'deskripsi_lokasi']) ??
        alamat ??
        kecamatan;
    final dibuat =
        _bacaWaktuUtc(map, const [
          'dibuat_pada_utc',
          'dibuat_at_utc',
          'created_at',
          'waktu_kirim_utc',
        ]) ??
        DateTime.now().toUtc();
    final konfirmasi =
        _bacaWaktuUtc(lokasiObj, const [
          'waktu_konfirmasi_lokasi_utc',
          'dikonfirmasi_pada_utc',
          'lokasi_dikonfirmasi_at_utc',
        ]) ??
        _bacaWaktuUtc(map, const [
          'waktu_konfirmasi_lokasi_utc',
          'dikonfirmasi_pada_utc',
          'lokasi_dikonfirmasi_at_utc',
        ]);
    final klarifikasiMasuk = _bacaWaktuUtc(map, const [
      'klarifikasi_masuk_pada_utc',
      'klarifikasi_masuk_at_utc',
      'balasan_terakhir_pada_utc',
      'balasan_terakhir_at_utc',
    ]);
    final adaBalasanBelumDitinjau =
        _bacaBool(map, const ['ada_balasan_belum_ditinjau']) ??
        (klarifikasiMasuk != null);
    final menungguBalasanWarga =
        _bacaBool(map, const ['menunggu_balasan_warga']) ??
        (status == StatusPenanganan.menungguKlarifikasi &&
            !adaBalasanBelumDitinjau);
    final keputusanTerakhirObj = _bacaMap(map, const ['keputusan_terakhir']);
    final pelaporObj = _bacaMap(map, const ['warga', 'pelapor', 'user']);
    final fotoAfterRingkas = _bacaMap(map, const ['foto_after', 'penyelesaian']);
    final statusAfterRingkas = _bacaString(fotoAfterRingkas, const [
      'status_validasi',
      'status_validasi_after',
      'status',
    ])?.trim().toLowerCase().replaceAll('_', ' ');
    final fotoAfterPerluVerifikasi =
        _bacaBool(map, const [
          'foto_after_perlu_verifikasi',
          'ada_foto_after_perlu_verifikasi',
          'perlu_verifikasi_foto_after',
        ]) ??
        (statusAfterRingkas == 'perlu verifikasi lokasi');

    return RingkasanLaporanApi(
      idLaporan: id,
      kodeLaporan: kode,
      statusPenanganan: status,
      statusMentah: statusMentah,
      kecamatan: kecamatan,
      deskripsiLokasi: patokan,
      namaKategori: namaKategori,
      dibuatAtUtc: dibuat,
      idWarga: _bacaInt(map, const ['warga_user_id', 'id_warga', 'user_id']) ?? 0,
      idKategori: _bacaInt(map, const ['kategori_id', 'id_kategori']) ??
          _bacaInt(kategoriObj, const ['id', 'id_kategori']) ??
          0,
      deskripsiLaporan:
          _bacaString(map, const ['deskripsi', 'deskripsi_laporan']) ?? '',
      alamatPeta: alamat,
      latitude:
          _bacaDouble(lokasiObj, const ['latitude']) ??
          _bacaDouble(map, const ['latitude']) ??
          0,
      longitude:
          _bacaDouble(lokasiObj, const ['longitude']) ??
          _bacaDouble(map, const ['longitude']) ??
          0,
      metodeLokasi: _parseMetodeLokasi(
        _bacaString(lokasiObj, const ['metode_lokasi']) ??
            _bacaString(map, const ['metode_lokasi']),
      ),
      lokasiDikonfirmasiAtUtc: konfirmasi,
      hasilVerifikasi:
          _bacaString(map, const ['hasil_verifikasi', 'hasil_revisi']) ??
          _bacaString(keputusanTerakhirObj, const ['hasil', 'hasil_verifikasi']),
      klarifikasiMasukAtUtc: klarifikasiMasuk,
      adaBalasanBelumDitinjau: adaBalasanBelumDitinjau,
      menungguBalasanWarga: menungguBalasanWarga,
      fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
      versi: _bacaInt(map, const ['versi']) ?? 1,
      namaPelapor:
          _bacaString(map, const ['nama_pelapor', 'nama_warga']) ??
          _bacaString(pelaporObj, const ['name', 'nama']),
    );
  }

  Future<DetailLaporanApi> _parseDetailLaporan(
    Map<String, Object?> body, {
    required String token,
    String fallbackNamaPelapor = '',
    bool modeWarga = false,
  }) async {
    final data = _unwrapDataMap(body);
    final laporanMap = _bacaMap(data, const ['laporan']) ?? data;
    final kategoriObj = _bacaMap(laporanMap, const ['kategori']) ??
        _bacaMap(data, const ['kategori']);
    final namaKategori =
        _bacaString(laporanMap, const [
          'kategori_nama_snapshot',
          'nama_kategori_saat_kirim',
          'nama_kategori',
        ]) ??
        _bacaString(data, const [
          'kategori_nama_snapshot',
          'nama_kategori_saat_kirim',
          'nama_kategori',
        ]) ??
        _bacaString(kategoriObj, const ['nama', 'nama_kategori']) ??
        'Kategori';

    final pelaporObj = _bacaMap(laporanMap, const ['warga', 'pelapor', 'user']) ??
        _bacaMap(data, const ['warga', 'pelapor', 'user']);
    final namaPelapor =
        _bacaString(laporanMap, const ['nama_pelapor', 'nama_warga']) ??
        _bacaString(data, const ['nama_pelapor', 'nama_warga']) ??
        _bacaString(pelaporObj, const ['name', 'nama']) ??
        fallbackNamaPelapor;

    final laporan = _parseLaporanSampah(
      laporanMap,
      fallbackNamaKategori: namaKategori,
    );

    final rawJenis =
        _bacaList(data, const ['jenis_sampah', 'jenis']) ??
        _bacaList(laporanMap, const ['jenis_sampah', 'jenis']) ??
        const <dynamic>[];
    final jenis = <JenisSampah>[];
    for (final item in rawJenis) {
      if (item is Map) {
        final m = item.cast<String, Object?>();
        final id = _bacaInt(m, const ['id', 'id_jenis', 'jenis_sampah_id']) ?? 0;
        final nama = _bacaString(m, const ['nama', 'nama_jenis']);
        final aktif = _bacaBool(m, const ['aktif', 'is_active']) ?? true;
        if (nama != null) {
          jenis.add(JenisSampah(id, nama, aktif));
        }
      } else if (item is String && item.trim().isNotEmpty) {
        jenis.add(JenisSampah(0, item.trim(), true));
      }
    }

    final rawFoto =
        _bacaList(data, const ['foto', 'fotos', 'photos']) ??
        _bacaList(laporanMap, const ['foto', 'fotos', 'photos']) ??
        const <dynamic>[];

    final fotoEntries = <({FotoLaporan foto, DateTime diunggah, String? url})>[];
    for (var i = 0; i < rawFoto.length; i++) {
      final rawItem = rawFoto[i];
      if (rawItem is! Map) continue;
      final m = rawItem.cast<String, Object?>();
      final url = _bacaString(m, const [
        'url',
        'foto_url',
        'download_url',
        'media_url',
      ]);
      if (url == null || url.isEmpty) continue;

      final bytes = await unduhFotoPrivat(token: token, url: url);
      final slot = _bacaInt(m, const ['slot', 'slot_foto']) ?? (i + 1);
      final namaBerkas =
          _bacaString(m, const ['nama_berkas', 'original_name', 'filename']) ??
          'foto_$slot.jpg';
      final diunggah =
          _bacaWaktuUtc(m, const ['diunggah_at_utc', 'created_at']) ??
          laporan.dibuatAtUtc;
      final metadata = _parseMetadataFotoApi(m, slot);

      final fotoObj = FotoLaporan.baru(
        namaBerkas: namaBerkas,
        bytes: bytes,
        metadata: metadata,
      );
      fotoEntries.add((foto: fotoObj, diunggah: diunggah, url: url));
    }

    fotoEntries.sort((a, b) {
      final sa = a.foto.metadata?.slot ?? 99;
      final sb = b.foto.metadata?.slot ?? 99;
      return sa.compareTo(sb);
    });

    final rawRiwayat =
        _bacaList(data, const ['riwayat_status', 'riwayat']) ??
        _bacaList(laporanMap, const ['riwayat_status', 'riwayat']) ??
        const <dynamic>[];
    final riwayatStatus = <Map<String, Object?>>[
      for (final item in rawRiwayat)
        if (item is Map)
          <String, Object?>{
            'status_lama': item['status_lama'],
            'status_baru':
                item['status_baru'] ??
                item['status'] ??
                laporan.statusPenanganan.nilaiDatabase,
            'diubah_at_utc':
                _bacaString(item.cast<String, Object?>(), const [
                  'diubah_pada_utc',
                  'dicatat_pada_utc',
                  'dibuat_pada_utc',
                  'diubah_at_utc',
                  'created_at',
                ]) ??
                laporan.dibuatAtUtc.toUtc().toIso8601String(),
          },
    ];

    if (riwayatStatus.isEmpty) {
      riwayatStatus.add(<String, Object?>{
        'status_lama': null,
        'status_baru': laporan.statusPenanganan.nilaiDatabase,
        'diubah_at_utc': laporan.dibuatAtUtc.toUtc().toIso8601String(),
      });
    }

    final permintaanAktifMap =
        _bacaMap(laporanMap, const ['permintaan_klarifikasi_aktif']) ??
        _bacaMap(data, const ['permintaan_klarifikasi_aktif']);
    final izinEditFallbackMap =
        _bacaMap(laporanMap, const ['izin_edit']) ??
        _bacaMap(data, const ['izin_edit']);
    final permintaanAktif = _parsePermintaanKlarifikasi(
      permintaanAktifMap,
      izinEditFallback: izinEditFallbackMap,
    );

    final rawRiwayatVerifikasi =
        _bacaList(laporanMap, const ['riwayat_verifikasi', 'verifikasi', 'keputusan']) ??
        _bacaList(data, const ['riwayat_verifikasi', 'verifikasi', 'keputusan']) ??
        const <dynamic>[];
    final keputusanTerakhirMap =
        _bacaMap(laporanMap, const ['keputusan_terakhir']) ??
        _bacaMap(data, const ['keputusan_terakhir']);

    final keputusan = <Map<String, Object?>>[
      for (final item in rawRiwayatVerifikasi)
        if (item is Map)
          _normalisasiVerifikasiApi(
            item.cast<String, Object?>(),
            fallbackWaktu: laporan.dibuatAtUtc,
          ),
    ];
    final keputusanTerakhir = keputusanTerakhirMap != null
        ? _normalisasiVerifikasiApi(
            keputusanTerakhirMap,
            fallbackWaktu: laporan.dibuatAtUtc,
          )
        : (keputusan.isNotEmpty ? keputusan.first : null);
    if (keputusan.isEmpty && keputusanTerakhir != null) {
      keputusan.add(keputusanTerakhir);
    }

    final kebutuhanByPermintaanId = <int, String>{
      if (permintaanAktif != null)
        permintaanAktif.id: permintaanAktif.kebutuhanKlarifikasi,
      for (final item in keputusan)
        if (item['id_verifikasi'] is int &&
            item['kebutuhan_klarifikasi'] is String &&
            (item['kebutuhan_klarifikasi'] as String).trim().isNotEmpty)
          item['id_verifikasi'] as int:
              (item['kebutuhan_klarifikasi'] as String).trim(),
    };

    final rawKlarifikasi =
        _bacaList(laporanMap, const ['klarifikasi', 'balasan_klarifikasi']) ??
        _bacaList(data, const ['klarifikasi', 'balasan_klarifikasi']) ??
        const <dynamic>[];
    final klarifikasi = <KlarifikasiLaporan>[];
    for (final rawItem in rawKlarifikasi) {
      if (rawItem is! Map) continue;
      final parsed = await _parseItemKlarifikasiApi(
        rawItem.cast<String, Object?>(),
        token: token,
        kebutuhanByPermintaanId: kebutuhanByPermintaanId,
        permintaanAktif: permintaanAktif,
        fallbackWaktu: laporan.dibuatAtUtc,
      );
      if (parsed != null) {
        klarifikasi.add(parsed);
      }
    }
    if (klarifikasi.isEmpty &&
        permintaanAktifMap != null &&
        _bacaMap(permintaanAktifMap, const ['balasan']) != null) {
      final parsed = await _parseItemKlarifikasiApi(
        permintaanAktifMap,
        token: token,
        kebutuhanByPermintaanId: kebutuhanByPermintaanId,
        permintaanAktif: permintaanAktif,
        fallbackWaktu: laporan.dibuatAtUtc,
      );
      if (parsed != null) {
        klarifikasi.add(parsed);
      }
    }

    final adaBalasanBelumDitinjau =
        _bacaBool(laporanMap, const ['ada_balasan_belum_ditinjau']) ??
        _bacaBool(data, const ['ada_balasan_belum_ditinjau']) ??
        klarifikasi.any((item) => item.idTindakLanjut == null);
    final menungguBalasanWarga =
        _bacaBool(laporanMap, const ['menunggu_balasan_warga']) ??
        _bacaBool(data, const ['menunggu_balasan_warga']) ??
        (permintaanAktif?.menungguBalasan == true);

    final idVerifikasiTerakhir =
        permintaanAktif?.id ??
        (keputusanTerakhir?['id_verifikasi'] as int?) ??
        laporan.idVerifikasiTerakhir;
    final laporanLengkap = LaporanSampah(
      idLaporan: laporan.idLaporan,
      kodeLaporan: laporan.kodeLaporan,
      idWarga: laporan.idWarga,
      idKategori: laporan.idKategori,
      namaKategoriSaatKirim: laporan.namaKategoriSaatKirim,
      deskripsiLaporan: laporan.deskripsiLaporan,
      deskripsiLokasi: laporan.deskripsiLokasi,
      kecamatan: laporan.kecamatan,
      alamatPeta: laporan.alamatPeta,
      latitude: laporan.latitude,
      longitude: laporan.longitude,
      metodeLokasi: laporan.metodeLokasi,
      lokasiDikonfirmasiAtUtc: laporan.lokasiDikonfirmasiAtUtc,
      dibuatAtUtc: laporan.dibuatAtUtc,
      kunciKirim: laporan.kunciKirim,
      statusPenanganan: laporan.statusPenanganan,
      idVerifikasiTerakhir: idVerifikasiTerakhir,
      diterimaAtUtc: laporan.diterimaAtUtc,
      selesaiAtUtc: laporan.selesaiAtUtc,
    );

    final jadwalAktifMap =
        _bacaMap(laporanMap, const ['jadwal_aktif', 'jadwal']) ??
        _bacaMap(data, const ['jadwal_aktif', 'jadwal']);
    final jadwalAktif = jadwalAktifMap != null &&
            (_bacaInt(jadwalAktifMap, const ['id', 'jadwal_id']) ?? 0) > 0
        ? _parseJadwalAdminApi(
            jadwalAktifMap,
            fallbackKodeLaporan: laporanLengkap.kodeLaporan ?? '',
            fallbackLaporan: laporanLengkap,
          )
        : null;

    final kodeUntukAfter = laporanLengkap.kodeLaporan?.trim() ?? '';
    final fallbackAfterUrl = modeWarga
        ? (kodeUntukAfter.isNotEmpty
              ? '/api/warga/laporan/${Uri.encodeComponent(kodeUntukAfter)}/foto-after'
              : null)
        : (jadwalAktif != null && jadwalAktif.id > 0
              ? '/api/admin/jadwal/${jadwalAktif.id}/foto-after'
              : null);
    final buktiAfter = await _parseBuktiAfterApi(
      token: token,
      unduhFoto: true,
      sudahSelesai: laporanLengkap.statusPenanganan == StatusPenanganan.selesai,
      fallbackUrlFotoAfter: fallbackAfterUrl,
      mapUtama: laporanMap,
      jadwalMap: jadwalAktifMap,
      rootMap: data,
      fallbackSelesaiPadaUtc: laporanLengkap.selesaiAtUtc,
      modeWarga: modeWarga,
    );
    final riwayatFotoAfter = modeWarga
        ? const <BuktiAfterPenugasanApi>[]
        : await _parseRiwayatFotoAfterApi(
            token: token,
            unduhFoto: true,
            fallbackBaseUrl: fallbackAfterUrl,
            tambahkanQueryFotoId: true,
            mapUtama: laporanMap,
            jadwalMap: jadwalAktifMap,
            rootMap: data,
          );
    final fotoAfterPerluVerifikasi =
        _bacaBool(laporanMap, const ['foto_after_perlu_verifikasi']) ??
        _bacaBool(jadwalAktifMap, const ['foto_after_perlu_verifikasi']) ??
        _bacaBool(data, const ['foto_after_perlu_verifikasi']) ??
        (buktiAfter?.isPerluVerifikasiLokasi == true);

    return DetailLaporanApi(
      laporan: laporanLengkap,
      versi: _bacaInt(laporanMap, const ['versi']) ??
          _bacaInt(data, const ['versi']) ??
          1,
      kategori: namaKategori,
      namaPelapor: namaPelapor,
      foto: List.unmodifiable(fotoEntries),
      jenis: List<JenisSampah>.unmodifiable(jenis),
      riwayatStatus: List<Map<String, Object?>>.unmodifiable(riwayatStatus),
      keputusan: List<Map<String, Object?>>.unmodifiable(keputusan),
      keputusanTerakhir: keputusanTerakhir,
      permintaanKlarifikasiAktif: permintaanAktif,
      adaBalasanBelumDitinjau: adaBalasanBelumDitinjau,
      menungguBalasanWarga: menungguBalasanWarga,
      klarifikasi: List<KlarifikasiLaporan>.unmodifiable(klarifikasi),
      jadwalAktif: jadwalAktif?.copyWithBuktiAfter(
        buktiAfter: buktiAfter,
        riwayatFotoAfter: riwayatFotoAfter,
        fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
      ),
      buktiAfter: buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter,
      fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
    );
  }

  List<PetugasKandidatApi> _parseDaftarPetugasKandidat(
    Map<String, Object?> body,
  ) {
    final raw = body['data'] is List
        ? body['data'] as List
        : (_bacaList(_unwrapDataMap(body), const [
              'petugas',
              'kandidat',
              'items',
              'data',
            ]) ??
            const <dynamic>[]);
    final daftar = <PetugasKandidatApi>[];
    for (final rawItem in raw) {
      if (rawItem is! Map) continue;
      final m = rawItem.cast<String, Object?>();
      final userObj = _bacaMap(m, const ['user', 'petugas']);
      final profilObj = _bacaMap(m, const ['profil_petugas', 'profil']);
      final ketersediaanObj = _bacaMap(m, const [
        'ketersediaan_slot',
        'ketersediaan',
        'slot_ketersediaan_terpilih',
      ]);
      final userId =
          _bacaInt(m, const ['user_id', 'petugas_user_id', 'id']) ??
          _bacaInt(userObj, const ['id', 'user_id']) ??
          0;
      if (userId <= 0) continue;
      final nama =
          _bacaString(m, const ['name', 'nama', 'nama_petugas']) ??
          _bacaString(userObj, const ['name', 'nama']) ??
          'Petugas #$userId';
      final statusKetersediaan =
          _bacaString(m, const ['status_ketersediaan', 'status']) ??
          _bacaString(ketersediaanObj, const ['status_ketersediaan', 'status']);
      final tersediaUntukJadwal = _bacaBool(m, const [
        'tersedia_untuk_jadwal',
      ]);
      final tersediaSlotFlag =
          _bacaBool(m, const [
            'tersedia_pada_slot',
            'tersedia',
            'available',
            'bisa_dipilih',
            'is_available',
          ]) ??
          _bacaBool(ketersediaanObj, const [
            'tersedia',
            'available',
            'bisa_dipilih',
          ]);
      final tersedia =
          tersediaSlotFlag ??
          tersediaUntukJadwal ??
          ((statusKetersediaan?.toLowerCase() == 'tersedia') ||
              (statusKetersediaan?.toLowerCase() == 'available'));

      String? alasan =
          _bacaString(m, const [
            'alasan_tidak_tersedia',
            'alasan_tidak_tersedia_label',
            'alasan',
            'reason',
            'keterangan',
          ]) ??
          _bacaString(ketersediaanObj, const [
            'alasan_tidak_tersedia',
            'alasan',
            'reason',
            'keterangan',
          ]);
      if (alasan == null) {
        final rawAlasanList = _bacaList(m, const [
          'alasan_tidak_tersedia',
          'alasan',
          'reasons',
        ]);
        if (rawAlasanList != null && rawAlasanList.isNotEmpty) {
          alasan = rawAlasanList
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .join('; ');
        }
      }

      final rawKonflik =
          _bacaList(m, const [
            'konflik_jadwal',
            'jadwal_bentrok',
            'konflik',
            'bentrok',
          ]) ??
          const <dynamic>[];
      final adaBentrokFlag =
          _bacaBool(m, const ['ada_bentrok', 'bentrok_jadwal', 'has_conflict']) ??
          _bacaBool(ketersediaanObj, const [
            'ada_bentrok',
            'bentrok_jadwal',
            'has_conflict',
          ]) ??
          false;
      final konflik = <String>[];
      for (final item in rawKonflik) {
        if (item is String && item.trim().isNotEmpty) {
          konflik.add(item.trim());
        } else if (item is Map) {
          final km = item.cast<String, Object?>();
          final kode = _bacaString(km, const ['kode_laporan', 'kode']) ?? '';
          final mulai = _bacaWaktuUtc(km, const ['mulai_utc', 'mulai_at_utc']);
          final selesai = _bacaWaktuUtc(km, const [
            'selesai_utc',
            'selesai_at_utc',
          ]);
          final rentang = (mulai != null && selesai != null)
              ? KonversiWaktuJadwal.formatRentangWib(mulai, selesai)
              : '';
          final teks = [kode, rentang].where((s) => s.isNotEmpty).join(' · ');
          if (teks.isNotEmpty) konflik.add('Bentrok $teks');
        }
      }
      if (konflik.isEmpty && adaBentrokFlag) {
        konflik.add('Bentrok dengan jadwal lain pada slot ini.');
      }

      final rawSlot =
          _bacaList(m, const ['slot_ketersediaan', 'slot', 'ketersediaan']) ??
          const <dynamic>[];
      final slot = <String>[];
      for (final item in rawSlot) {
        if (item is String && item.trim().isNotEmpty) {
          slot.add(item.trim());
        } else if (item is Map) {
          final sm = item.cast<String, Object?>();
          final jamMulai = _bacaString(sm, const ['jam_mulai', 'mulai']);
          final jamSelesai = _bacaString(sm, const ['jam_selesai', 'selesai']);
          if (jamMulai != null && jamSelesai != null) {
            slot.add('$jamMulai–$jamSelesai');
          }
        }
      }

      daftar.add(
        PetugasKandidatApi(
          userId: userId,
          nama: nama,
          email:
              _bacaString(m, const ['email']) ??
              _bacaString(userObj, const ['email']),
          kodePegawai:
              _bacaString(m, const ['kode_pegawai']) ??
              _bacaString(profilObj, const ['kode_pegawai']),
          peranOperasional:
              _bacaString(m, const ['peran_operasional', 'jabatan']) ??
              _bacaString(profilObj, const ['peran_operasional', 'jabatan']) ??
              _bacaString(userObj, const ['peran_operasional', 'jabatan']),
          peranOperasionalLabel:
              _bacaString(m, const ['peran_operasional_label']) ??
              _bacaString(profilObj, const ['peran_operasional_label']) ??
              _bacaString(userObj, const ['peran_operasional_label']),
          tersedia: tersedia,
          tersediaUntukJadwal: tersediaUntukJadwal,
          statusKetersediaan: statusKetersediaan,
          alasanTidakTersedia: alasan,
          konflikJadwal: List<String>.unmodifiable(konflik),
          slotHariIni: List<String>.unmodifiable(slot),
        ),
      );
    }
    return List<PetugasKandidatApi>.unmodifiable(daftar);
  }

  JadwalAdminApi _parseJadwalAdminApi(
    Map<String, Object?> map, {
    String fallbackKodeLaporan = '',
    LaporanSampah? fallbackLaporan,
    Map<String, Object?>? laporanMapTambahan,
  }) {
    final id = _bacaInt(map, const ['id', 'jadwal_id', 'id_jadwal']) ?? 0;
    final laporanObj = _bacaMap(map, const ['laporan']) ?? laporanMapTambahan;
    final lokasiObj =
        _bacaMap(map, const ['lokasi_penugasan', 'lokasi']) ??
        _bacaMap(laporanObj, const ['lokasi_penugasan', 'lokasi']);
    final koordinatorObj = _bacaMap(map, const ['koordinator']);
    final adminObj = _bacaMap(map, const ['admin', 'dibuat_oleh', 'pembuat']);

    final kodeLaporan =
        _bacaString(map, const ['kode_laporan']) ??
        _bacaString(laporanObj, const ['kode_laporan', 'kode']) ??
        fallbackLaporan?.kodeLaporan ??
        (fallbackKodeLaporan.isNotEmpty ? fallbackKodeLaporan : 'Jadwal #$id');
    final laporanId =
        _bacaInt(map, const ['laporan_id', 'id_laporan']) ??
        _bacaInt(laporanObj, const ['id', 'id_laporan']) ??
        fallbackLaporan?.idLaporan;
    final statusLaporan =
        _bacaString(map, const ['status_laporan']) ??
        _bacaString(laporanObj, const ['status', 'status_penanganan']) ??
        fallbackLaporan?.statusPenanganan.nilaiDatabase;
    final status =
        _bacaString(map, const ['status_jadwal', 'status']) ?? 'Terjadwal';
    final mulaiUtc =
        _bacaWaktuUtc(map, const [
          'mulai_utc',
          'mulai_at_utc',
          'mulai_pada_utc',
        ]) ??
        DateTime.now().toUtc();
    final selesaiUtc =
        _bacaWaktuUtc(map, const [
          'selesai_utc',
          'selesai_at_utc',
          'estimasi_selesai_at_utc',
          'selesai_pada_utc',
        ]) ??
        mulaiUtc.add(const Duration(hours: 1));
    final koordinatorUserId =
        _bacaInt(map, const ['koordinator_user_id', 'id_koordinator']) ??
        _bacaInt(koordinatorObj, const ['user_id', 'id']);
    var namaKoordinator =
        _bacaString(map, const ['nama_koordinator']) ??
        _bacaString(koordinatorObj, const ['name', 'nama']);

    final rawAnggota =
        _bacaList(map, const ['anggota', 'tim', 'petugas', 'anggota_tim']) ??
        const <dynamic>[];
    final anggota = <AnggotaJadwalApi>[];
    for (final rawItem in rawAnggota) {
      if (rawItem is! Map) continue;
      final am = rawItem.cast<String, Object?>();
      final userObj = _bacaMap(am, const ['user', 'petugas']);
      final userId =
          _bacaInt(am, const ['user_id', 'petugas_user_id', 'id']) ??
          _bacaInt(userObj, const ['id', 'user_id']) ??
          0;
      final nama =
          _bacaString(am, const ['name', 'nama', 'nama_petugas']) ??
          _bacaString(userObj, const ['name', 'nama']) ??
          'Petugas #$userId';
      final peranRaw =
          _bacaString(am, const ['peran_tugas', 'peran', 'role_tugas']) ??
          'Anggota';
      final isKoord =
          _bacaBool(am, const ['is_koordinator']) ??
          (peranRaw.toLowerCase() == 'koordinator') ||
          (koordinatorUserId != null && userId == koordinatorUserId);
      if (isKoord && (namaKoordinator == null || namaKoordinator.isEmpty)) {
        namaKoordinator = nama;
      }
      anggota.add(
        AnggotaJadwalApi(
          userId: userId,
          nama: nama,
          email:
              _bacaString(am, const ['email']) ??
              _bacaString(userObj, const ['email']),
          kodePegawai:
              _bacaString(am, const ['kode_pegawai']) ??
              _bacaString(userObj, const ['kode_pegawai']),
          peranOperasional:
              _bacaString(am, const ['peran_operasional', 'jabatan']) ??
              _bacaString(userObj, const ['peran_operasional', 'jabatan']),
          peranOperasionalLabel:
              _bacaString(am, const ['peran_operasional_label']) ??
              _bacaString(userObj, const ['peran_operasional_label']),
          peranTugas: isKoord ? 'Koordinator' : peranRaw,
          isKoordinator: isKoord,
        ),
      );
    }

    return JadwalAdminApi(
      id: id,
      laporanId: laporanId,
      kodeLaporan: kodeLaporan,
      statusLaporan: statusLaporan,
      status: status,
      mulaiUtc: mulaiUtc,
      selesaiUtc: selesaiUtc,
      catatan: _bacaString(map, const ['catatan']) ?? '',
      koordinatorUserId: koordinatorUserId,
      namaKoordinator: namaKoordinator,
      anggota: List<AnggotaJadwalApi>.unmodifiable(anggota),
      jumlahAnggota: _bacaInt(map, const [
        'jumlah_anggota',
        'anggota_count',
        'total_anggota',
      ]),
      kecamatan:
          _bacaString(lokasiObj, const ['kecamatan']) ??
          _bacaString(map, const ['kecamatan']) ??
          fallbackLaporan?.kecamatan,
      alamat:
          _bacaString(lokasiObj, const ['alamat', 'alamat_peta']) ??
          _bacaString(map, const ['alamat', 'alamat_peta']) ??
          fallbackLaporan?.alamatPeta,
      patokan:
          _bacaString(lokasiObj, const ['patokan', 'deskripsi_lokasi']) ??
          _bacaString(map, const ['patokan', 'deskripsi_lokasi']) ??
          fallbackLaporan?.deskripsiLokasi,
      latitude:
          _bacaDouble(lokasiObj, const ['latitude', 'lat']) ??
          _bacaDouble(map, const ['latitude', 'lat']) ??
          fallbackLaporan?.latitude,
      longitude:
          _bacaDouble(lokasiObj, const ['longitude', 'lon']) ??
          _bacaDouble(map, const ['longitude', 'lon']) ??
          fallbackLaporan?.longitude,
      dibuatAtUtc: _bacaWaktuUtc(map, const [
        'dibuat_pada_utc',
        'dibuat_at_utc',
        'created_at',
      ]),
      namaAdmin:
          _bacaString(map, const ['nama_admin']) ??
          _bacaString(adminObj, const ['name', 'nama']),
      selesaiPadaUtc: _bacaWaktuUtc(map, const [
        'selesai_pada_utc',
        'diselesaikan_pada_utc',
        'selesai_at_utc',
      ]),
    );
  }

  String? _sisipkanFotoIdPadaUrl(String? url, int? fotoId) {
    if (url == null || url.trim().isEmpty) return url;
    if (fotoId == null || fotoId <= 0) return url.trim();
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return url.trim();
    if (uri.queryParameters.containsKey('foto_id')) return url.trim();
    final q = Map<String, String>.from(uri.queryParameters)
      ..['foto_id'] = fotoId.toString();
    return uri.replace(queryParameters: q).toString();
  }

  Future<BuktiAfterPenugasanApi?> _parseBuktiAfterApi({
    required String token,
    required bool unduhFoto,
    required bool sudahSelesai,
    required String? fallbackUrlFotoAfter,
    Map<String, Object?>? mapUtama,
    Map<String, Object?>? jadwalMap,
    Map<String, Object?>? rootMap,
    DateTime? fallbackSelesaiPadaUtc,
    bool modeWarga = false,
  }) async {
    final penyelesaianObj =
        _bacaMap(mapUtama, const [
          'penyelesaian',
          'bukti_after',
          'hasil_penyelesaian',
        ]) ??
        _bacaMap(jadwalMap, const [
          'penyelesaian',
          'bukti_after',
          'hasil_penyelesaian',
        ]) ??
        _bacaMap(rootMap, const [
          'penyelesaian',
          'bukti_after',
          'hasil_penyelesaian',
        ]);
    final fotoAfterObj =
        _bacaMap(penyelesaianObj, const ['foto_after', 'foto']) ??
        _bacaMap(mapUtama, const ['foto_after']) ??
        _bacaMap(jadwalMap, const ['foto_after']) ??
        _bacaMap(rootMap, const ['foto_after']);

    final selesaiPada =
        _bacaWaktuUtc(penyelesaianObj, const [
          'selesai_pada_utc',
          'diselesaikan_pada_utc',
          'selesai_at_utc',
          'created_at',
        ]) ??
        _bacaWaktuUtc(fotoAfterObj, const [
          'selesai_pada_utc',
          'diselesaikan_pada_utc',
          'selesai_at_utc',
        ]) ??
        _bacaWaktuUtc(jadwalMap, const [
          'selesai_pada_utc',
          'diselesaikan_pada_utc',
          'selesai_at_utc',
        ]) ??
        _bacaWaktuUtc(mapUtama, const [
          'selesai_pada_utc',
          'diselesaikan_pada_utc',
          'selesai_at_utc',
        ]) ??
        _bacaWaktuUtc(rootMap, const [
          'selesai_pada_utc',
          'diselesaikan_pada_utc',
          'selesai_at_utc',
        ]) ??
        fallbackSelesaiPadaUtc;

    final statusValidasiAfter =
        _bacaString(fotoAfterObj, const [
          'status_validasi',
          'status_validasi_after',
          'status',
        ]) ??
        _bacaString(penyelesaianObj, const [
          'status_validasi',
          'status_validasi_after',
          'validasi_after',
          'status_after',
        ]) ??
        _bacaString(jadwalMap, const [
          'status_validasi_after',
          'validasi_after',
          'status_after',
        ]) ??
        _bacaString(mapUtama, const [
          'status_validasi_after',
          'validasi_after',
          'status_after',
        ]) ??
        _bacaString(rootMap, const [
          'status_validasi_after',
          'validasi_after',
        ]);

    final statusValidasiNormal =
        (statusValidasiAfter?.trim().toLowerCase() ?? '').replaceAll('_', ' ');
    if (modeWarga &&
        (statusValidasiNormal == 'perlu verifikasi lokasi' ||
            statusValidasiNormal == 'diminta foto ulang')) {
      // Pada API Warga, bukti yang masih menunggu tinjauan / diminta foto ulang
      // belum boleh ditampilkan sebagai bukti final.
      return null;
    }

    final fotoId =
        _bacaInt(fotoAfterObj, const ['id', 'foto_id', 'foto_after_id']) ??
        _bacaInt(penyelesaianObj, const ['foto_id', 'foto_after_id']);

    String? fotoAfterUrl =
        _bacaString(fotoAfterObj, const [
          'url',
          'foto_url',
          'download_url',
          'media_url',
        ]) ??
        _bacaString(penyelesaianObj, const [
          'foto_after_url',
          'url_foto_after',
          'foto_url',
          'url',
        ]) ??
        _bacaString(jadwalMap, const ['foto_after_url', 'url_foto_after']) ??
        _bacaString(mapUtama, const ['foto_after_url', 'url_foto_after']) ??
        _bacaString(rootMap, const ['foto_after_url', 'url_foto_after']);

    final wargaEksplisitNull =
        modeWarga &&
        fotoAfterObj == null &&
        fotoAfterUrl == null &&
        !sudahSelesai;
    if (wargaEksplisitNull) {
      return null;
    }

    if (fotoAfterUrl == null &&
        fallbackUrlFotoAfter != null &&
        fallbackUrlFotoAfter.isNotEmpty &&
        (sudahSelesai || penyelesaianObj != null || fotoAfterObj != null)) {
      fotoAfterUrl = fallbackUrlFotoAfter;
    }

    if (!sudahSelesai &&
        penyelesaianObj == null &&
        fotoAfterObj == null &&
        fotoAfterUrl == null) {
      return null;
    }

    Uint8List? afterBytes;
    var afterGagalUnduh = false;
    String? pesanGagalUnduh;
    if (unduhFoto && fotoAfterUrl != null && fotoAfterUrl.isNotEmpty) {
      try {
        afterBytes = await unduhFotoPrivat(token: token, url: fotoAfterUrl);
      } on ApiException catch (e) {
        if (e.statusCode == 401) rethrow;
        afterGagalUnduh = true;
        if (e.statusCode == 403) {
          pesanGagalUnduh = 'Akses foto after ditolak oleh server (403).';
        } else if (e.statusCode == 404) {
          pesanGagalUnduh = null;
          afterGagalUnduh = false;
        } else {
          pesanGagalUnduh =
              'Foto after belum berhasil diunduh dari server (${e.message}).';
        }
      } catch (_) {
        afterGagalUnduh = true;
        pesanGagalUnduh =
            'Foto after belum berhasil diunduh dari server. Coba muat ulang.';
      }
    }

    final adminPeninjauObj =
        _bacaMap(fotoAfterObj, const ['ditinjau_oleh', 'admin_peninjau', 'admin']) ??
        _bacaMap(penyelesaianObj, const ['ditinjau_oleh', 'admin_peninjau', 'admin']);
    final pengunggahObj =
        _bacaMap(fotoAfterObj, const ['diunggah_oleh', 'petugas', 'user']) ??
        _bacaMap(penyelesaianObj, const ['diunggah_oleh', 'petugas']);

    return BuktiAfterPenugasanApi(
      id: fotoId,
      url: fotoAfterUrl,
      bytes: afterBytes,
      gagalUnduh: afterGagalUnduh,
      pesanGagalUnduh: pesanGagalUnduh,
      statusValidasi: statusValidasiAfter,
      latitude:
          _bacaDouble(fotoAfterObj, const ['latitude', 'lat']) ??
          _bacaDouble(penyelesaianObj, const ['latitude', 'lat']),
      longitude:
          _bacaDouble(fotoAfterObj, const ['longitude', 'lon']) ??
          _bacaDouble(penyelesaianObj, const ['longitude', 'lon']),
      akurasiMeter:
          _bacaDouble(fotoAfterObj, const ['akurasi_meter', 'akurasi_m']) ??
          _bacaDouble(penyelesaianObj, const ['akurasi_meter', 'akurasi_m']),
      jarakMeter:
          _bacaDouble(fotoAfterObj, const [
            'jarak_meter',
            'jarak_ke_lokasi_meter',
            'jarak_m',
          ]) ??
          _bacaDouble(penyelesaianObj, const [
            'jarak_meter',
            'jarak_ke_lokasi_meter',
            'jarak_m',
          ]),
      waktuPengambilanUtc:
          _bacaWaktuUtc(fotoAfterObj, const [
            'waktu_pengambilan_utc',
            'waktu_jepret_utc',
            'diambil_pada_utc',
            'diunggah_pada_utc',
            'created_at',
          ]) ??
          _bacaWaktuUtc(penyelesaianObj, const [
            'waktu_pengambilan_utc',
            'waktu_jepret_utc',
            'diambil_pada_utc',
          ]),
      selesaiPadaUtc: selesaiPada,
      ditinjauPadaUtc:
          _bacaWaktuUtc(fotoAfterObj, const [
            'ditinjau_pada_utc',
            'diverifikasi_pada_utc',
            'diperiksa_pada_utc',
          ]) ??
          _bacaWaktuUtc(penyelesaianObj, const [
            'ditinjau_pada_utc',
            'diverifikasi_pada_utc',
          ]),
      catatanPenyelesaian:
          _bacaString(fotoAfterObj, const ['catatan_penyelesaian']) ??
          _bacaString(penyelesaianObj, const [
            'catatan_penyelesaian',
            'catatan',
          ]) ??
          _bacaString(mapUtama, const ['catatan_penyelesaian']) ??
          _bacaString(rootMap, const ['catatan_penyelesaian']),
      catatanAdmin:
          _bacaString(fotoAfterObj, const ['catatan_admin', 'catatan_verifikasi']) ??
          _bacaString(penyelesaianObj, const ['catatan_admin', 'catatan_verifikasi']) ??
          _bacaString(jadwalMap, const ['catatan_admin_foto_after']),
      namaAdminPeninjau:
          _bacaString(fotoAfterObj, const ['nama_admin_peninjau', 'nama_admin']) ??
          _bacaString(adminPeninjauObj, const ['name', 'nama']),
      namaPengunggah:
          _bacaString(fotoAfterObj, const ['nama_pengunggah', 'nama_petugas']) ??
          _bacaString(pengunggahObj, const ['name', 'nama']),
      aktif: _bacaBool(fotoAfterObj, const ['aktif', 'is_active']),
    );
  }

  Future<List<BuktiAfterPenugasanApi>> _parseRiwayatFotoAfterApi({
    required String token,
    required bool unduhFoto,
    required String? fallbackBaseUrl,
    required bool tambahkanQueryFotoId,
    Map<String, Object?>? mapUtama,
    Map<String, Object?>? jadwalMap,
    Map<String, Object?>? rootMap,
  }) async {
    final penyelesaianObj =
        _bacaMap(mapUtama, const ['penyelesaian', 'bukti_after']) ??
        _bacaMap(jadwalMap, const ['penyelesaian', 'bukti_after']) ??
        _bacaMap(rootMap, const ['penyelesaian', 'bukti_after']);

    final rawList =
        _bacaList(mapUtama, const [
          'riwayat_foto_after',
          'foto_after_riwayat',
          'riwayat_bukti_after',
        ]) ??
        _bacaList(jadwalMap, const [
          'riwayat_foto_after',
          'foto_after_riwayat',
          'riwayat_bukti_after',
        ]) ??
        _bacaList(penyelesaianObj, const [
          'riwayat_foto_after',
          'riwayat',
          'foto_after_riwayat',
        ]) ??
        _bacaList(rootMap, const [
          'riwayat_foto_after',
          'foto_after_riwayat',
          'riwayat_bukti_after',
        ]) ??
        const <dynamic>[];

    if (rawList.isEmpty) return const <BuktiAfterPenugasanApi>[];

    final hasil = <BuktiAfterPenugasanApi>[];
    for (final rawItem in rawList) {
      if (rawItem is! Map) continue;
      final item = rawItem.cast<String, Object?>();
      final id = _bacaInt(item, const ['id', 'foto_id', 'foto_after_id']);
      var url = _bacaString(item, const [
        'url',
        'foto_url',
        'download_url',
        'media_url',
      ]);
      if ((url == null || url.isEmpty) &&
          fallbackBaseUrl != null &&
          fallbackBaseUrl.isNotEmpty) {
        url = tambahkanQueryFotoId
            ? _sisipkanFotoIdPadaUrl(fallbackBaseUrl, id)
            : fallbackBaseUrl;
      } else if (tambahkanQueryFotoId && url != null && url.isNotEmpty) {
        url = _sisipkanFotoIdPadaUrl(url, id);
      }

      Uint8List? bytes;
      var gagalUnduh = false;
      String? pesanGagalUnduh;
      if (unduhFoto && url != null && url.isNotEmpty) {
        try {
          bytes = await unduhFotoPrivat(token: token, url: url);
        } on ApiException catch (e) {
          if (e.statusCode == 401) rethrow;
          gagalUnduh = e.statusCode != 404;
          pesanGagalUnduh = e.statusCode == 403
              ? 'Akses riwayat foto after ditolak (403).'
              : (e.statusCode == 404
                    ? null
                    : 'Gagal mengunduh riwayat foto after (${e.message}).');
        } catch (_) {
          gagalUnduh = true;
          pesanGagalUnduh = 'Gagal mengunduh riwayat foto after.';
        }
      }

      final adminObj = _bacaMap(item, const [
        'ditinjau_oleh',
        'admin_peninjau',
        'admin',
      ]);
      final pengunggahObj = _bacaMap(item, const [
        'diunggah_oleh',
        'petugas',
        'user',
      ]);

      hasil.add(
        BuktiAfterPenugasanApi(
          id: id,
          url: url,
          bytes: bytes,
          gagalUnduh: gagalUnduh,
          pesanGagalUnduh: pesanGagalUnduh,
          statusValidasi: _bacaString(item, const [
            'status_validasi',
            'status_validasi_after',
            'status',
          ]),
          latitude: _bacaDouble(item, const ['latitude', 'lat']),
          longitude: _bacaDouble(item, const ['longitude', 'lon']),
          akurasiMeter: _bacaDouble(item, const ['akurasi_meter', 'akurasi_m']),
          jarakMeter: _bacaDouble(item, const [
            'jarak_meter',
            'jarak_ke_lokasi_meter',
            'jarak_m',
          ]),
          waktuPengambilanUtc: _bacaWaktuUtc(item, const [
            'waktu_pengambilan_utc',
            'waktu_jepret_utc',
            'diambil_pada_utc',
            'diunggah_pada_utc',
            'created_at',
          ]),
          selesaiPadaUtc: _bacaWaktuUtc(item, const [
            'selesai_pada_utc',
            'diselesaikan_pada_utc',
          ]),
          ditinjauPadaUtc: _bacaWaktuUtc(item, const [
            'ditinjau_pada_utc',
            'diverifikasi_pada_utc',
            'diperiksa_pada_utc',
          ]),
          catatanPenyelesaian: _bacaString(item, const [
            'catatan_penyelesaian',
            'catatan',
          ]),
          catatanAdmin: _bacaString(item, const [
            'catatan_admin',
            'catatan_verifikasi',
          ]),
          namaAdminPeninjau:
              _bacaString(item, const ['nama_admin_peninjau', 'nama_admin']) ??
              _bacaString(adminObj, const ['name', 'nama']),
          namaPengunggah:
              _bacaString(item, const ['nama_pengunggah', 'nama_petugas']) ??
              _bacaString(pengunggahObj, const ['name', 'nama']),
          aktif: _bacaBool(item, const ['aktif', 'is_active']),
        ),
      );
    }
    return List<BuktiAfterPenugasanApi>.unmodifiable(hasil);
  }

  Future<PenugasanPetugasApi> _parsePenugasanPetugasApi(
    Map<String, Object?> map, {
    required String token,
    int? currentUserId,
    required bool unduhFoto,
    Map<String, Object?>? laporanMapTambahan,
    Map<String, Object?>? rootMapTambahan,
  }) async {
    final laporanObj =
        _bacaMap(map, const ['laporan']) ?? laporanMapTambahan;
    final jadwal = _parseJadwalAdminApi(
      map,
      laporanMapTambahan: laporanObj,
    );

    final peranSayaMap =
        _bacaMap(map, const ['peran_saya']) ??
        _bacaMap(rootMapTambahan, const ['peran_saya']);
    String? peranSaya =
        _bacaString(map, const ['peran_saya', 'peran_tugas_saya', 'peran_tugas']) ??
        _bacaString(rootMapTambahan, const ['peran_saya', 'peran_tugas_saya']) ??
        _bacaString(peranSayaMap, const ['peran_tugas', 'peran', 'label', 'role']);
    String? peranOpSaya =
        _bacaString(map, const [
          'peran_operasional_saya',
          'peran_operasional',
        ]) ??
        _bacaString(rootMapTambahan, const [
          'peran_operasional_saya',
          'peran_operasional',
        ]) ??
        _bacaString(peranSayaMap, const ['peran_operasional']);
    String? peranOpSayaLabel =
        _bacaString(map, const [
          'peran_operasional_saya_label',
          'peran_operasional_label',
        ]) ??
        _bacaString(rootMapTambahan, const [
          'peran_operasional_saya_label',
          'peran_operasional_label',
        ]) ??
        _bacaString(peranSayaMap, const ['peran_operasional_label']);

    // Fallback: cocokkan currentUserId dengan daftar anggota jadwal bila tersedia.
    if (currentUserId != null && currentUserId > 0) {
      for (final anggota in jadwal.anggota) {
        if (anggota.userId == currentUserId) {
          peranSaya ??= anggota.isKoordinator
              ? 'Koordinator'
              : anggota.peranTugas;
          peranOpSaya ??= anggota.peranOperasional;
          peranOpSayaLabel ??= anggota.peranOperasionalLabel;
          break;
        }
      }
    }

    final kategoriObj =
        _bacaMap(laporanObj, const ['kategori']) ??
        _bacaMap(map, const ['kategori']);
    final kategori =
        _bacaString(laporanObj, const [
          'kategori_nama_snapshot',
          'nama_kategori_saat_kirim',
          'nama_kategori',
        ]) ??
        _bacaString(map, const [
          'kategori_nama_snapshot',
          'nama_kategori',
        ]) ??
        _bacaString(kategoriObj, const ['nama', 'nama_kategori']);
    final deskripsi =
        _bacaString(laporanObj, const ['deskripsi', 'deskripsi_laporan']) ??
        _bacaString(map, const ['deskripsi_laporan']);

    final rawJenis =
        _bacaList(laporanObj, const ['jenis_sampah', 'jenis']) ??
        _bacaList(map, const ['jenis_sampah', 'jenis']) ??
        const <dynamic>[];
    final jenisSampah = <String>[];
    for (final item in rawJenis) {
      if (item is String && item.trim().isNotEmpty) {
        jenisSampah.add(item.trim());
      } else if (item is Map) {
        final nama = _bacaString(
          item.cast<String, Object?>(),
          const ['nama', 'nama_jenis'],
        );
        if (nama != null && nama.isNotEmpty) jenisSampah.add(nama);
      }
    }

    final rawFoto =
        _bacaList(map, const ['foto_awal', 'foto_bukti_awal', 'foto']) ??
        _bacaList(rootMapTambahan, const ['foto_awal', 'foto_bukti_awal']) ??
        _bacaList(laporanObj, const ['foto_awal', 'foto_bukti_awal', 'foto']) ??
        const <dynamic>[];
    final fotoAwal = <FotoPenugasanApi>[];
    for (var i = 0; i < rawFoto.length; i++) {
      final rawItem = rawFoto[i];
      if (rawItem is! Map) continue;
      final fm = rawItem.cast<String, Object?>();
      final slot = _bacaInt(fm, const ['slot', 'slot_foto']) ?? (i + 1);
      final namaBerkas =
          _bacaString(fm, const ['nama_berkas', 'original_name', 'filename']) ??
          'foto_awal_$slot.jpg';
      final url = _bacaString(fm, const [
        'url',
        'foto_url',
        'download_url',
        'media_url',
      ]);
      Uint8List? bytes;
      var gagalUnduh = false;
      if (unduhFoto && url != null && url.isNotEmpty) {
        try {
          bytes = await unduhFotoPrivat(token: token, url: url);
        } on ApiException catch (e) {
          if (e.statusCode == 401) rethrow;
          gagalUnduh = true;
        } catch (_) {
          gagalUnduh = true;
        }
      }
      fotoAwal.add(
        FotoPenugasanApi(
          slot: slot,
          namaBerkas: namaBerkas,
          url: url,
          bytes: bytes,
          gagalUnduh: gagalUnduh,
        ),
      );
    }
    fotoAwal.sort((a, b) => a.slot.compareTo(b.slot));

    final mulaiPenangananPada =
        _bacaWaktuUtc(map, const [
          'mulai_penanganan_pada_utc',
          'dimulai_pada_utc',
          'mulai_dikerjakan_pada_utc',
        ]) ??
        _bacaWaktuUtc(rootMapTambahan, const [
          'mulai_penanganan_pada_utc',
          'dimulai_pada_utc',
        ]);
    final buktiAfter = await _parseBuktiAfterApi(
      token: token,
      unduhFoto: unduhFoto,
      sudahSelesai: jadwal.statusSelesai,
      fallbackUrlFotoAfter: jadwal.id > 0
          ? '/api/petugas/penugasan/${jadwal.id}/foto-after'
          : null,
      mapUtama: map,
      rootMap: rootMapTambahan,
      fallbackSelesaiPadaUtc: jadwal.selesaiPadaUtc,
    );
    final riwayatFotoAfter = await _parseRiwayatFotoAfterApi(
      token: token,
      unduhFoto: false,
      fallbackBaseUrl: jadwal.id > 0
          ? '/api/petugas/penugasan/${jadwal.id}/foto-after'
          : null,
      tambahkanQueryFotoId: false,
      mapUtama: map,
      rootMap: rootMapTambahan,
    );

    return PenugasanPetugasApi(
      jadwal: jadwal,
      peranSaya: peranSaya,
      peranOperasionalSaya: peranOpSaya,
      peranOperasionalSayaLabel: peranOpSayaLabel,
      kategori: kategori,
      deskripsiLaporan: deskripsi,
      jenisSampah: List<String>.unmodifiable(jenisSampah),
      fotoAwal: List<FotoPenugasanApi>.unmodifiable(fotoAwal),
      buktiAfter: buktiAfter,
      riwayatFotoAfter: riwayatFotoAfter,
      mulaiPenangananPadaUtc: mulaiPenangananPada,
      selesaiPadaUtc: buktiAfter?.selesaiPadaUtc ?? jadwal.selesaiPadaUtc,
    );
  }

  Future<KlarifikasiLaporan?> _parseItemKlarifikasiApi(
    Map<String, Object?> item, {
    required String token,
    required Map<int, String> kebutuhanByPermintaanId,
    required PermintaanKlarifikasiApi? permintaanAktif,
    required DateTime fallbackWaktu,
  }) async {
    final balasanObj = _bacaMap(item, const ['balasan', 'balasan_klarifikasi']);
    final merupakanPermintaan =
        item.containsKey('balasan') ||
        item.containsKey('balasan_klarifikasi') ||
        item.containsKey('diminta_pada_utc') ||
        item.containsKey('diminta_oleh');
    if (merupakanPermintaan && balasanObj == null) {
      final punyaIsiFlat =
          (_bacaString(item, const ['penjelasan'])?.isNotEmpty ?? false) ||
          _bacaMap(item, const ['usulan_lokasi', 'lokasi_usulan']) != null ||
          (_bacaList(item, const [
                'foto_tambahan',
                'foto',
                'fotos',
                'lampiran',
                'foto_klarifikasi',
              ])?.isNotEmpty ??
              false);
      if (!punyaIsiFlat) {
        return null;
      }
    }

    final sumber = balasanObj ?? item;
    final induk = item;

    final id =
        _bacaInt(sumber, const [
          'id',
          'id_klarifikasi',
          'klarifikasi_id',
          'balasan_id',
        ]) ??
        _bacaInt(induk, const ['balasan_id', 'id']) ??
        0;
    final idPermintaan =
        _bacaInt(sumber, const [
          'permintaan_id',
          'id_verifikasi_permintaan',
          'verifikasi_permintaan_id',
        ]) ??
        (balasanObj != null
            ? _bacaInt(induk, const ['id', 'permintaan_id', 'verifikasi_id'])
            : _bacaInt(induk, const [
                'permintaan_id',
                'id_verifikasi_permintaan',
                'verifikasi_permintaan_id',
              ])) ??
        0;
    final tindakLanjutObj =
        _bacaMap(sumber, const [
          'tindak_lanjut',
          'verifikasi_tindak_lanjut',
          'keputusan_tindak_lanjut',
        ]) ??
        _bacaMap(induk, const [
          'tindak_lanjut',
          'verifikasi_tindak_lanjut',
          'keputusan_tindak_lanjut',
        ]);
    final idTindakLanjut =
        _bacaInt(sumber, const [
          'tindak_lanjut_verifikasi_id',
          'id_verifikasi_tindak_lanjut',
          'verifikasi_tindak_lanjut_id',
          'ditindaklanjuti_oleh_verifikasi_id',
        ]) ??
        _bacaInt(induk, const [
          'tindak_lanjut_verifikasi_id',
          'id_verifikasi_tindak_lanjut',
          'verifikasi_tindak_lanjut_id',
          'ditindaklanjuti_oleh_verifikasi_id',
        ]) ??
        _bacaInt(tindakLanjutObj, const ['id', 'id_verifikasi', 'verifikasi_id']);
    final hasilTindakLanjut =
        _bacaString(sumber, const ['hasil_tindak_lanjut', 'status_tindak_lanjut']) ??
        _bacaString(induk, const ['hasil_tindak_lanjut', 'status_tindak_lanjut']) ??
        _bacaString(tindakLanjutObj, const ['hasil_tampil', 'hasil', 'hasil_verifikasi']);
    final teksPermintaan =
        _bacaString(induk, const ['kebutuhan_klarifikasi', 'permintaan']) ??
        _bacaString(sumber, const ['kebutuhan_klarifikasi', 'permintaan']) ??
        kebutuhanByPermintaanId[idPermintaan] ??
        permintaanAktif?.kebutuhanKlarifikasi ??
        '';
    final penjelasan =
        _bacaString(sumber, const ['penjelasan', 'keterangan']) ?? '';
    final dikirimUtc =
        _bacaWaktuUtc(sumber, const [
          'dikirim_pada_utc',
          'dibuat_pada_utc',
          'dijawab_pada_utc',
          'dibuat_at_utc',
          'dikirim_at_utc',
          'created_at',
          'waktu_kirim_utc',
        ]) ??
        _bacaWaktuUtc(induk, const [
          'dijawab_pada_utc',
          'dikirim_pada_utc',
          'dibuat_pada_utc',
          'dibuat_at_utc',
          'dikirim_at_utc',
          'created_at',
        ]) ??
        fallbackWaktu;
    final lokasiAwal = _parseLokasiKlarifikasiApi(
      _bacaMap(sumber, const [
            'lokasi_sebelumnya',
            'lokasi_awal',
            'lokasi_sebelum',
          ]) ??
          _bacaMap(induk, const [
            'lokasi_sebelumnya',
            'lokasi_awal',
            'lokasi_sebelum',
          ]),
    );
    final lokasiUsulan =
        _parseLokasiKlarifikasiApi(
          _bacaMap(sumber, const [
                'usulan_lokasi',
                'lokasi_usulan',
                'lokasi_baru',
              ]) ??
              _bacaMap(induk, const [
                'usulan_lokasi',
                'lokasi_usulan',
                'lokasi_baru',
              ]),
        ) ??
        _parseLokasiKlarifikasiFlatApi(sumber) ??
        _parseLokasiKlarifikasiFlatApi(induk);
    final usulanDiterapkan =
        _bacaBool(sumber, const [
          'usulan_lokasi_diterapkan',
          'lokasi_diterapkan',
          'diterapkan',
          'terapkan_usulan_lokasi',
        ]) ??
        _bacaBool(induk, const [
          'usulan_lokasi_diterapkan',
          'lokasi_diterapkan',
          'diterapkan',
          'terapkan_usulan_lokasi',
        ]) ??
        _bacaBool(tindakLanjutObj, const [
          'terapkan_usulan_lokasi',
          'usulan_lokasi_diterapkan',
        ]) ??
        false;
    final bagianDiminta = _parseBagianDiminta(induk, sumber);
    final perbaikanAlamatDiterapkan =
        _bacaBool(sumber, const [
          'perbaikan_alamat_diterapkan',
          'terapkan_perbaikan_alamat',
        ]) ??
        _bacaBool(induk, const [
          'perbaikan_alamat_diterapkan',
          'terapkan_perbaikan_alamat',
        ]) ??
        _bacaBool(tindakLanjutObj, const [
          'terapkan_perbaikan_alamat',
          'perbaikan_alamat_diterapkan',
        ]) ??
        false;
    final perbaikanAlamat = _parsePerbaikanAlamatApi(
      sumber: sumber,
      induk: induk,
      diterapkanFallback: perbaikanAlamatDiterapkan,
    );
    final adaPerbaikanAlamat =
        _bacaBool(sumber, const ['ada_perbaikan_alamat']) ??
        _bacaBool(induk, const ['ada_perbaikan_alamat']) ??
        (perbaikanAlamat?.adaUsulan ?? false);

    final rawFotoTambahan =
        _bacaList(sumber, const [
          'foto_tambahan',
          'foto',
          'fotos',
          'lampiran',
          'foto_klarifikasi',
          'bukti_foto',
        ]) ??
        _bacaList(induk, const [
          'foto_tambahan',
          'foto',
          'fotos',
          'lampiran',
          'foto_klarifikasi',
          'bukti_foto',
        ]) ??
        const <dynamic>[];
    final buktiFoto = <BuktiKlarifikasi>[];
    for (var idx = 0; idx < rawFotoTambahan.length; idx++) {
      final fRaw = rawFotoTambahan[idx];
      if (fRaw is! Map) continue;
      final fm = fRaw.cast<String, Object?>();
      final url = _bacaString(fm, const [
        'url',
        'foto_url',
        'download_url',
        'media_url',
        'file_url',
      ]);
      if (url == null || url.isEmpty) continue;
      final bytes = await unduhFotoPrivat(token: token, url: url);
      final nama =
          _bacaString(fm, const [
            'original_name',
            'nama_berkas',
            'nama_file',
            'filename',
          ]) ??
          'klarifikasi_${idx + 1}.jpg';
      buktiFoto.add((nama: nama, bytes: bytes));
    }

    return KlarifikasiLaporan.dariApi(
      id: id,
      idPermintaan: idPermintaan,
      idTindakLanjut: idTindakLanjut,
      permintaan: teksPermintaan,
      penjelasan: penjelasan,
      dikirimUtc: dikirimUtc,
      hasilTindakLanjut: hasilTindakLanjut,
      lokasiAwal: lokasiAwal,
      lokasiUsulan: lokasiUsulan,
      usulanLokasiDiterapkan: usulanDiterapkan,
      bagianDiminta: bagianDiminta,
      perbaikanAlamat: perbaikanAlamat,
      adaPerbaikanAlamat: adaPerbaikanAlamat,
      perbaikanAlamatDiterapkan:
          perbaikanAlamat?.diterapkan ?? perbaikanAlamatDiterapkan,
      foto: buktiFoto,
    );
  }

  List<String> _parseBagianDiminta(
    Map<String, Object?>? primer, [
    Map<String, Object?>? sekunder,
  ]) {
    final raw =
        _bacaList(primer, const ['bagian_diminta']) ??
        _bacaList(sekunder, const ['bagian_diminta']) ??
        const <dynamic>[];
    final hasil = <String>[];
    for (final item in raw) {
      final teks = item?.toString().trim();
      if (teks != null && teks.isNotEmpty && !hasil.contains(teks)) {
        hasil.add(teks);
      }
    }
    return List<String>.unmodifiable(hasil);
  }

  PerbaikanAlamatKlarifikasi? _parsePerbaikanAlamatApi({
    required Map<String, Object?> sumber,
    required Map<String, Object?> induk,
    required bool diterapkanFallback,
  }) {
    final obj =
        _bacaMap(sumber, const ['perbaikan_alamat']) ??
        _bacaMap(induk, const ['perbaikan_alamat']);
    if (obj != null) {
      final sebelumnyaObj = _bacaMap(obj, const [
        'sebelumnya',
        'lama',
        'awal',
      ]);
      final usulanObj = _bacaMap(obj, const ['usulan', 'baru', 'koreksi']);
      final alamatLama =
          _bacaString(sebelumnyaObj, const ['alamat', 'alamat_peta']) ??
          _bacaString(obj, const ['alamat_sebelumnya', 'alamat_lama', 'alamat_awal']);
      final patokanLama =
          _bacaString(sebelumnyaObj, const ['patokan', 'deskripsi_lokasi']) ??
          _bacaString(obj, const ['patokan_sebelumnya', 'patokan_lama', 'patokan_awal']);
      final alamatBaru =
          _bacaString(usulanObj, const ['alamat', 'alamat_peta']) ??
          _bacaString(obj, const ['usulan_alamat', 'alamat_usulan', 'alamat_baru']);
      final patokanBaru =
          _bacaString(usulanObj, const ['patokan', 'deskripsi_lokasi']) ??
          _bacaString(obj, const ['usulan_patokan', 'patokan_usulan', 'patokan_baru']);
      final diterapkan =
          _bacaBool(obj, const ['diterapkan', 'perbaikan_alamat_diterapkan']) ??
          diterapkanFallback;
      if (alamatLama != null ||
          patokanLama != null ||
          alamatBaru != null ||
          patokanBaru != null) {
        return PerbaikanAlamatKlarifikasi(
          alamatSebelumnya: alamatLama,
          patokanSebelumnya: patokanLama,
          usulanAlamat: alamatBaru,
          usulanPatokan: patokanBaru,
          diterapkan: diterapkan,
        );
      }
    }

    // Fallback bentuk flat tanpa objek perbaikan_alamat dan tanpa koordinat usulan pin
    final adaKoordinatPin =
        _bacaDouble(sumber, const ['usulan_latitude']) != null ||
        _bacaMap(sumber, const ['usulan_lokasi', 'lokasi_usulan']) != null;
    if (!adaKoordinatPin) {
      final alamatBaru = _bacaString(sumber, const ['usulan_alamat']);
      final patokanBaru = _bacaString(sumber, const ['usulan_patokan']);
      if (alamatBaru != null || patokanBaru != null) {
        return PerbaikanAlamatKlarifikasi(
          alamatSebelumnya: _bacaString(sumber, const ['alamat_sebelumnya']),
          patokanSebelumnya: _bacaString(sumber, const ['patokan_sebelumnya']),
          usulanAlamat: alamatBaru,
          usulanPatokan: patokanBaru,
          diterapkan: diterapkanFallback,
        );
      }
    }
    return null;
  }

  PermintaanKlarifikasiApi? _parsePermintaanKlarifikasi(
    Map<String, Object?>? map, {
    Map<String, Object?>? izinEditFallback,
  }) {
    if (map == null) return null;
    final id = _bacaInt(map, const ['id', 'permintaan_id', 'verifikasi_id']);
    if (id == null || id <= 0) return null;
    final status = _bacaString(map, const ['status']) ?? 'menunggu_balasan';
    final kebutuhan =
        _bacaString(map, const ['kebutuhan_klarifikasi', 'permintaan']) ?? '';
    final adminObj = _bacaMap(map, const [
      'diminta_oleh',
      'admin',
      'pemeriksa',
      'user',
    ]);
    final balasanObj = _bacaMap(map, const ['balasan', 'balasan_klarifikasi']);
    final bagianDiminta = _parseBagianDiminta(map);
    final izinObj = _bacaMap(map, const ['izin_edit']) ?? izinEditFallback;
    final isMenunggu = status.trim().toLowerCase() == 'menunggu_balasan';
    final izinEdit = izinObj != null
        ? IzinEditKlarifikasi(
            isianAlamat: _bacaBool(izinObj, const ['isian_alamat']) ?? false,
            isianFoto: _bacaBool(izinObj, const ['isian_foto']) ?? false,
          )
        : IzinEditKlarifikasi(
            isianAlamat:
                isMenunggu &&
                bagianDiminta.contains(BagianKlarifikasi.isianAlamat),
            isianFoto:
                isMenunggu &&
                bagianDiminta.contains(BagianKlarifikasi.isianFoto),
          );
    return PermintaanKlarifikasiApi(
      id: id,
      status: status,
      kebutuhanKlarifikasi: kebutuhan,
      dimintaAtUtc: _bacaWaktuUtc(map, const [
        'diminta_pada_utc',
        'diminta_at_utc',
        'diperiksa_pada_utc',
        'diperiksa_at_utc',
        'created_at',
      ]),
      namaAdmin:
          _bacaString(map, const ['nama_admin']) ??
          _bacaString(adminObj, const ['name', 'nama']),
      balasanId:
          _bacaInt(map, const ['balasan_id', 'klarifikasi_id']) ??
          _bacaInt(balasanObj, const ['id', 'balasan_id', 'klarifikasi_id']),
      bagianDiminta: bagianDiminta,
      izinEdit: izinEdit,
    );
  }

  Map<String, Object?> _normalisasiVerifikasiApi(
    Map<String, Object?> row, {
    required DateTime fallbackWaktu,
  }) {
    final adminObj = _bacaMap(row, const [
      'admin',
      'pemeriksa',
      'diperiksa_oleh',
      'diputuskan_oleh',
      'user',
    ]);
    final hasil =
        _bacaString(row, const ['hasil_tampil', 'hasil', 'hasil_verifikasi']) ??
        '-';
    final catatan = _bacaString(row, const ['catatan']) ?? '';
    final alasan = _bacaString(row, const ['alasan']) ?? catatan;
    final kebutuhan = _bacaString(row, const ['kebutuhan_klarifikasi']);
    final namaAdmin =
        _bacaString(row, const ['nama_admin', 'pemeriksa']) ??
        _bacaString(adminObj, const ['name', 'nama']) ??
        'Admin';
    final diperiksa =
        _bacaWaktuUtc(row, const [
          'ditinjau_pada_utc',
          'diperiksa_pada_utc',
          'diputuskan_pada_utc',
          'dibuat_pada_utc',
          'diperiksa_at_utc',
          'created_at',
        ]) ??
        fallbackWaktu;
    return <String, Object?>{
      'id_verifikasi': _bacaInt(row, const ['id', 'id_verifikasi']) ?? 0,
      'hasil_tampil': hasil,
      'alasan': alasan,
      'catatan': catatan,
      'kebutuhan_klarifikasi': kebutuhan,
      'kode_utama': _bacaString(row, const ['kode_utama']),
      'nama_admin': namaAdmin,
      'diperiksa_at_utc': diperiksa.toUtc().toIso8601String(),
      'terapkan_usulan_lokasi':
          _bacaBool(row, const ['terapkan_usulan_lokasi']) ?? false,
      'terapkan_perbaikan_alamat':
          _bacaBool(row, const ['terapkan_perbaikan_alamat']) ?? false,
    };
  }

  LokasiKlarifikasi? _parseLokasiKlarifikasiApi(Map<String, Object?>? map) {
    if (map == null) return null;
    final lat = _bacaDouble(map, const ['latitude', 'lat']);
    final lon = _bacaDouble(map, const ['longitude', 'lon']);
    if (lat == null || lon == null) return null;
    return LokasiKlarifikasi(
      latitude: lat,
      longitude: lon,
      kecamatan: _bacaString(map, const ['kecamatan']) ?? '-',
      alamatPeta: _bacaString(map, const ['alamat', 'alamat_peta']),
      kabupatenKota: _bacaString(map, const ['kabupaten_kota']),
      patokan: _bacaString(map, const ['patokan', 'deskripsi_lokasi']) ?? '',
      metode: _bacaString(map, const ['metode_lokasi', 'metode']) ?? 'peta',
      dikonfirmasiUtc:
          _bacaString(map, const [
            'waktu_konfirmasi_lokasi_utc',
            'dikonfirmasi_pada_utc',
            'lokasi_dikonfirmasi_at_utc',
          ]) ??
          '',
    );
  }

  LokasiKlarifikasi? _parseLokasiKlarifikasiFlatApi(Map<String, Object?> row) {
    final lat = _bacaDouble(row, const ['usulan_latitude']);
    final lon = _bacaDouble(row, const ['usulan_longitude']);
    if (lat == null || lon == null) return null;
    return LokasiKlarifikasi(
      latitude: lat,
      longitude: lon,
      kecamatan: _bacaString(row, const ['usulan_kecamatan']) ?? '-',
      alamatPeta: _bacaString(row, const ['usulan_alamat', 'usulan_alamat_peta']),
      kabupatenKota: _bacaString(row, const ['usulan_kabupaten_kota']),
      patokan: _bacaString(row, const ['usulan_patokan']) ?? '',
      metode: _bacaString(row, const ['usulan_metode_lokasi']) ?? 'peta',
      dikonfirmasiUtc:
          _bacaString(row, const ['usulan_waktu_konfirmasi_lokasi_utc']) ?? '',
    );
  }

  MetadataPengambilan? _parseMetadataFotoApi(
    Map<String, Object?> row,
    int slot,
  ) {
    final nested = _bacaMap(row, const ['metadata', 'foto_metadata']);
    final sumber = nested ?? row;
    final asalMentah = _bacaString(sumber, const ['asal', 'asal_foto']) ??
        _bacaString(row, const ['asal', 'asal_foto']);
    if (asalMentah == null) return null;

    final asalLower = asalMentah.toLowerCase();
    if (asalLower == 'galeri') {
      return MetadataPengambilan.galeri(slot: slot.clamp(1, 3));
    }
    if (asalLower == 'kamera') {
      final waktuJepret =
          _bacaWaktuUtc(sumber, const [
            'waktu_jepret_utc',
            'waktu_ambil_utc',
            'diambil_at_utc',
          ]) ??
          _bacaWaktuUtc(row, const [
            'waktu_jepret_utc',
            'waktu_ambil_utc',
            'diambil_at_utc',
          ]);
      if (waktuJepret == null) return null;
      final lat =
          _bacaDouble(sumber, const ['latitude', 'lat_ambil', 'lat_jepret']) ??
          _bacaDouble(row, const ['latitude', 'lat_ambil', 'lat_jepret']);
      final lon =
          _bacaDouble(sumber, const ['longitude', 'lon_ambil', 'lon_jepret']) ??
          _bacaDouble(row, const ['longitude', 'lon_ambil', 'lon_jepret']);
      final akurasi =
          _bacaDouble(sumber, const [
            'akurasi_m',
            'akurasi_meter',
            'akurasi_ambil_m',
          ]) ??
          _bacaDouble(row, const [
            'akurasi_m',
            'akurasi_meter',
            'akurasi_ambil_m',
          ]);
      final keterangan =
          _bacaString(sumber, const [
            'keterangan',
            'keterangan_lokasi',
            'keterangan_ambil',
          ]) ??
          _bacaString(row, const [
            'keterangan',
            'keterangan_lokasi',
            'keterangan_ambil',
          ]);
      final punyaKoordinat = lat != null && lon != null;
      return MetadataPengambilan.kamera(
        slot: slot.clamp(1, 3),
        diambilAtUtc: waktuJepret,
        latitude: punyaKoordinat ? lat : null,
        longitude: punyaKoordinat ? lon : null,
        akurasiMeter: punyaKoordinat ? akurasi : null,
        keteranganLokasi: punyaKoordinat ? keterangan : null,
      );
    }
    return null;
  }

  LaporanSampah _parseLaporanSampah(
    Map<String, Object?> map, {
    int fallbackIdWarga = 0,
    int fallbackIdKategori = 0,
    String? fallbackNamaKategori,
    String fallbackDeskripsi = '',
    String fallbackPatokan = '',
    String fallbackKecamatan = '',
    String? fallbackAlamat,
    double fallbackLatitude = 0,
    double fallbackLongitude = 0,
    MetodeLokasi fallbackMetode = MetodeLokasi.peta,
    DateTime? fallbackKonfirmasiUtc,
    String fallbackKunciKirim = '',
  }) {
    final id = _bacaInt(map, const ['id', 'id_laporan']) ?? 0;
    final kode = _bacaString(map, const ['kode_laporan', 'kode']) ?? 'GUB-$id';
    final kategoriObj = _bacaMap(map, const ['kategori']);
    final namaKategori =
        _bacaString(map, const [
          'kategori_nama_snapshot',
          'nama_kategori_saat_kirim',
          'nama_kategori',
        ]) ??
        _bacaString(kategoriObj, const ['nama', 'nama_kategori']) ??
        fallbackNamaKategori;
    final lokasiObj = _bacaMap(map, const ['lokasi']);
    final kecamatan =
        _bacaString(lokasiObj, const ['kecamatan']) ??
        _bacaString(map, const ['kecamatan']) ??
        fallbackKecamatan;
    final alamat =
        _bacaString(lokasiObj, const ['alamat', 'alamat_peta']) ??
        _bacaString(map, const ['alamat', 'alamat_peta']) ??
        fallbackAlamat;
    final patokan =
        _bacaString(lokasiObj, const ['patokan', 'deskripsi_lokasi']) ??
        _bacaString(map, const ['patokan', 'deskripsi_lokasi']) ??
        (fallbackPatokan.isNotEmpty
            ? fallbackPatokan
            : (alamat ?? kecamatan));
    final dibuat =
        _bacaWaktuUtc(map, const [
          'dibuat_pada_utc',
          'dibuat_at_utc',
          'created_at',
        ]) ??
        DateTime.now().toUtc();
    final konfirmasi =
        _bacaWaktuUtc(lokasiObj, const [
          'waktu_konfirmasi_lokasi_utc',
          'dikonfirmasi_pada_utc',
          'lokasi_dikonfirmasi_at_utc',
        ]) ??
        _bacaWaktuUtc(map, const [
          'waktu_konfirmasi_lokasi_utc',
          'dikonfirmasi_pada_utc',
          'lokasi_dikonfirmasi_at_utc',
        ]) ??
        fallbackKonfirmasiUtc ??
        dibuat;

    return LaporanSampah(
      idLaporan: id,
      kodeLaporan: kode,
      idWarga:
          _bacaInt(map, const ['warga_user_id', 'id_warga', 'user_id']) ??
          fallbackIdWarga,
      idKategori:
          _bacaInt(map, const ['kategori_id', 'id_kategori']) ??
          _bacaInt(kategoriObj, const ['id', 'id_kategori']) ??
          fallbackIdKategori,
      namaKategoriSaatKirim: namaKategori,
      deskripsiLaporan:
          _bacaString(map, const ['deskripsi', 'deskripsi_laporan']) ??
          fallbackDeskripsi,
      deskripsiLokasi: patokan,
      kecamatan: kecamatan,
      alamatPeta: alamat,
      latitude:
          _bacaDouble(lokasiObj, const ['latitude']) ??
          _bacaDouble(map, const ['latitude']) ??
          fallbackLatitude,
      longitude:
          _bacaDouble(lokasiObj, const ['longitude']) ??
          _bacaDouble(map, const ['longitude']) ??
          fallbackLongitude,
      metodeLokasi: _parseMetodeLokasi(
        _bacaString(lokasiObj, const ['metode_lokasi']) ??
            _bacaString(map, const ['metode_lokasi']) ??
            fallbackMetode.name,
      ),
      lokasiDikonfirmasiAtUtc: konfirmasi,
      dibuatAtUtc: dibuat,
      kunciKirim:
          _bacaString(map, const ['kunci_kirim']) ??
          (fallbackKunciKirim.isNotEmpty ? fallbackKunciKirim : kode),
      statusPenanganan: _parseStatus(
        _bacaString(map, const ['status_penanganan', 'status']),
      ),
      diterimaAtUtc: _bacaWaktuUtc(map, const [
        'diterima_pada_utc',
        'diterima_at_utc',
      ]),
      selesaiAtUtc: _bacaWaktuUtc(map, const [
        'selesai_pada_utc',
        'selesai_at_utc',
      ]),
    );
  }

  StatusPenanganan _parseStatus(String? nilai) {
    final bersih = nilai?.trim() ?? '';
    for (final status in StatusPenanganan.values) {
      if (status.nilaiDatabase.toLowerCase() == bersih.toLowerCase()) {
        return status;
      }
    }
    return switch (bersih.toLowerCase()) {
      'baru' || 'menunggu_verifikasi' || 'menunggu verifikasi' =>
        StatusPenanganan.baru,
      'diterima' => StatusPenanganan.diterima,
      'dijadwalkan' => StatusPenanganan.dijadwalkan,
      'sedang ditangani' || 'sedang_ditangani' =>
        StatusPenanganan.sedangDitangani,
      'diproses' => StatusPenanganan.diproses,
      'menunggu_klarifikasi' || 'menunggu klarifikasi' =>
        StatusPenanganan.menungguKlarifikasi,
      'ditutup_sebagai_duplikat' || 'ditutup sebagai duplikat' =>
        StatusPenanganan.ditutupSebagaiDuplikat,
      'ditolak' => StatusPenanganan.ditolak,
      'selesai' => StatusPenanganan.selesai,
      _ => StatusPenanganan.baru,
    };
  }

  MetodeLokasi _parseMetodeLokasi(String? nilai) =>
      nilai?.trim().toLowerCase() == 'perangkat'
      ? MetodeLokasi.perangkat
      : MetodeLokasi.peta;

  String _pastikanEkstensiNama(String nama, String mimeType) {
    final bersih = nama.trim().isEmpty ? 'foto' : nama.trim();
    final lower = bersih.toLowerCase();
    if (mimeType == 'image/png') {
      return lower.endsWith('.png') ? bersih : '$bersih.png';
    }
    return (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))
        ? bersih
        : '$bersih.jpg';
  }

  Map<String, Object?>? _bacaMap(
    Map<String, Object?>? map,
    List<String> keys,
  ) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is Map) return val.cast<String, Object?>();
    }
    return null;
  }

  List<dynamic>? _bacaList(Map<String, Object?>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is List) return val;
    }
    return null;
  }

  String? _bacaString(Map<String, Object?>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is String && val.trim().isNotEmpty) return val.trim();
    }
    return null;
  }

  int? _bacaInt(Map<String, Object?>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is int) return val;
      if (val is num) return val.toInt();
      if (val is String) {
        final parsed = int.tryParse(val.trim());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  double? _bacaDouble(Map<String, Object?>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is double) return val;
      if (val is num) return val.toDouble();
      if (val is String) {
        final parsed = double.tryParse(val.trim());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  bool? _bacaBool(Map<String, Object?>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final val = map[key];
      if (val is bool) return val;
      if (val is num) return val != 0;
      if (val is String) {
        final lower = val.trim().toLowerCase();
        if (lower == 'true' || lower == '1') return true;
        if (lower == 'false' || lower == '0') return false;
      }
    }
    return null;
  }

  DateTime? _bacaWaktuUtc(Map<String, Object?>? map, List<String> keys) {
    final teks = _bacaString(map, keys);
    if (teks == null) return null;
    final punyaZona =
        teks.endsWith('Z') ||
        teks.endsWith('z') ||
        RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(teks);
    final normal = punyaZona ? teks : '${teks.replaceFirst(' ', 'T')}Z';
    return DateTime.tryParse(normal)?.toUtc();
  }
}
