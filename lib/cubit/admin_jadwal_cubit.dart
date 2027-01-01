import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/jadwal_admin_api.dart';
import '../services/gub_api_service.dart';

const _tetap = Object();

class AdminJadwalState {
  const AdminJadwalState({
    this.memuatKandidat = false,
    this.kandidat = const <PetugasKandidatApi>[],
    this.slotKandidatMulaiUtc,
    this.slotKandidatSelesaiUtc,
    this.pesanErrorKandidat,
    this.menyimpanJadwal = false,
    this.jadwalTerakhir,
    this.pesanSimpanError,
    this.conflictCodeSimpan,
    this.unavailableReasonsSimpan = const <String>[],
    this.fieldErrorsSimpan = const <String, List<String>>{},
    this.memuatDaftar = false,
    this.daftarJadwal = const <JadwalAdminApi>[],
    this.pesanErrorDaftar,
    this.memuatDetail = false,
    this.jadwalDetailIdAktif,
    this.detailJadwal,
    this.pesanErrorDetail,
    this.sesiDitolak = false,
  });

  final bool memuatKandidat;
  final List<PetugasKandidatApi> kandidat;
  final DateTime? slotKandidatMulaiUtc;
  final DateTime? slotKandidatSelesaiUtc;
  final String? pesanErrorKandidat;

  final bool menyimpanJadwal;
  final JadwalAdminApi? jadwalTerakhir;
  final String? pesanSimpanError;
  final String? conflictCodeSimpan;
  final List<String> unavailableReasonsSimpan;
  final Map<String, List<String>> fieldErrorsSimpan;

  final bool memuatDaftar;
  final List<JadwalAdminApi> daftarJadwal;
  final String? pesanErrorDaftar;

  final bool memuatDetail;
  final int? jadwalDetailIdAktif;
  final JadwalAdminApi? detailJadwal;
  final String? pesanErrorDetail;

  final bool sesiDitolak;

  AdminJadwalState copyWith({
    bool? memuatKandidat,
    List<PetugasKandidatApi>? kandidat,
    Object? slotKandidatMulaiUtc = _tetap,
    Object? slotKandidatSelesaiUtc = _tetap,
    Object? pesanErrorKandidat = _tetap,
    bool? menyimpanJadwal,
    Object? jadwalTerakhir = _tetap,
    Object? pesanSimpanError = _tetap,
    Object? conflictCodeSimpan = _tetap,
    List<String>? unavailableReasonsSimpan,
    Map<String, List<String>>? fieldErrorsSimpan,
    bool? memuatDaftar,
    List<JadwalAdminApi>? daftarJadwal,
    Object? pesanErrorDaftar = _tetap,
    bool? memuatDetail,
    Object? jadwalDetailIdAktif = _tetap,
    Object? detailJadwal = _tetap,
    Object? pesanErrorDetail = _tetap,
    bool? sesiDitolak,
  }) => AdminJadwalState(
    memuatKandidat: memuatKandidat ?? this.memuatKandidat,
    kandidat: kandidat ?? this.kandidat,
    slotKandidatMulaiUtc: identical(slotKandidatMulaiUtc, _tetap)
        ? this.slotKandidatMulaiUtc
        : slotKandidatMulaiUtc as DateTime?,
    slotKandidatSelesaiUtc: identical(slotKandidatSelesaiUtc, _tetap)
        ? this.slotKandidatSelesaiUtc
        : slotKandidatSelesaiUtc as DateTime?,
    pesanErrorKandidat: identical(pesanErrorKandidat, _tetap)
        ? this.pesanErrorKandidat
        : pesanErrorKandidat as String?,
    menyimpanJadwal: menyimpanJadwal ?? this.menyimpanJadwal,
    jadwalTerakhir: identical(jadwalTerakhir, _tetap)
        ? this.jadwalTerakhir
        : jadwalTerakhir as JadwalAdminApi?,
    pesanSimpanError: identical(pesanSimpanError, _tetap)
        ? this.pesanSimpanError
        : pesanSimpanError as String?,
    conflictCodeSimpan: identical(conflictCodeSimpan, _tetap)
        ? this.conflictCodeSimpan
        : conflictCodeSimpan as String?,
    unavailableReasonsSimpan:
        unavailableReasonsSimpan ?? this.unavailableReasonsSimpan,
    fieldErrorsSimpan: fieldErrorsSimpan ?? this.fieldErrorsSimpan,
    memuatDaftar: memuatDaftar ?? this.memuatDaftar,
    daftarJadwal: daftarJadwal ?? this.daftarJadwal,
    pesanErrorDaftar: identical(pesanErrorDaftar, _tetap)
        ? this.pesanErrorDaftar
        : pesanErrorDaftar as String?,
    memuatDetail: memuatDetail ?? this.memuatDetail,
    jadwalDetailIdAktif: identical(jadwalDetailIdAktif, _tetap)
        ? this.jadwalDetailIdAktif
        : jadwalDetailIdAktif as int?,
    detailJadwal: identical(detailJadwal, _tetap)
        ? this.detailJadwal
        : detailJadwal as JadwalAdminApi?,
    pesanErrorDetail: identical(pesanErrorDetail, _tetap)
        ? this.pesanErrorDetail
        : pesanErrorDetail as String?,
    sesiDitolak: sesiDitolak ?? this.sesiDitolak,
  );
}

class AdminJadwalCubit extends Cubit<AdminJadwalState> {
  AdminJadwalCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const AdminJadwalState());

  final GubApiService _api;
  int _urutanKandidat = 0;
  int _urutanDaftar = 0;
  int _urutanDetail = 0;

  /// Memuat ketersediaan petugas untuk slot waktu tertentu.
  /// Mengosongkan hasil slot sebelumnya dan mengabaikan respons usang.
  Future<void> muatKandidatPetugas({
    required String token,
    required DateTime mulaiUtc,
    required DateTime selesaiUtc,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanKandidat;
    emit(
      state.copyWith(
        memuatKandidat: true,
        kandidat: const <PetugasKandidatApi>[],
        slotKandidatMulaiUtc: mulaiUtc.toUtc(),
        slotKandidatSelesaiUtc: selesaiUtc.toUtc(),
        pesanErrorKandidat: null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilKandidatPetugasAdmin(
        token: token,
        mulaiUtc: mulaiUtc,
        selesaiUtc: selesaiUtc,
      );
      if (isClosed || nomor != _urutanKandidat) return;
      emit(
        state.copyWith(
          memuatKandidat: false,
          kandidat: hasil,
          pesanErrorKandidat: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanKandidat) return;
      emit(
        state.copyWith(
          memuatKandidat: false,
          kandidat: const <PetugasKandidatApi>[],
          pesanErrorKandidat: galat.message,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanKandidat) return;
      emit(
        state.copyWith(
          memuatKandidat: false,
          kandidat: const <PetugasKandidatApi>[],
          pesanErrorKandidat: 'Ketersediaan petugas belum dapat dimuat.',
        ),
      );
    }
  }

  void kosongkanKandidat() {
    _urutanKandidat++;
    if (isClosed) return;
    emit(
      state.copyWith(
        memuatKandidat: false,
        kandidat: const <PetugasKandidatApi>[],
        slotKandidatMulaiUtc: null,
        slotKandidatSelesaiUtc: null,
        pesanErrorKandidat: null,
      ),
    );
  }

  /// Menyimpan jadwal baru untuk laporan berstatus Diterima.
  /// Mencegah klik ganda dan tidak mengirim ulang otomatis saat 409.
  Future<JadwalAdminApi?> simpanJadwal({
    required String token,
    required String kodeLaporan,
    required int versi,
    required DateTime mulaiUtc,
    required DateTime selesaiUtc,
    required int koordinatorUserId,
    required List<int> anggotaUserIds,
    String? catatan,
  }) async {
    if (isClosed || state.menyimpanJadwal) return null;
    emit(
      state.copyWith(
        menyimpanJadwal: true,
        pesanSimpanError: null,
        conflictCodeSimpan: null,
        unavailableReasonsSimpan: const <String>[],
        fieldErrorsSimpan: const <String, List<String>>{},
        sesiDitolak: false,
      ),
    );
    try {
      final jadwal = await _api.buatJadwalAdmin(
        token: token,
        kodeLaporan: kodeLaporan,
        versi: versi,
        mulaiUtc: mulaiUtc,
        selesaiUtc: selesaiUtc,
        koordinatorUserId: koordinatorUserId,
        anggotaUserIds: anggotaUserIds,
        catatan: catatan,
      );
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpanJadwal: false,
          jadwalTerakhir: jadwal,
          detailJadwal: jadwal,
          jadwalDetailIdAktif: jadwal.id,
          pesanSimpanError: null,
          conflictCodeSimpan: null,
          unavailableReasonsSimpan: const <String>[],
          fieldErrorsSimpan: const <String, List<String>>{},
        ),
      );
      return jadwal;
    } on ApiException catch (galat) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpanJadwal: false,
          pesanSimpanError: galat.message,
          conflictCodeSimpan: galat.isConflict
              ? (galat.conflictCode ?? 'conflict')
              : null,
          unavailableReasonsSimpan: galat.unavailableReasons,
          fieldErrorsSimpan: galat.fieldErrors,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
      return null;
    } catch (_) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpanJadwal: false,
          pesanSimpanError: 'Jadwal belum tersimpan. Coba simpan kembali.',
          conflictCodeSimpan: null,
          unavailableReasonsSimpan: const <String>[],
        ),
      );
      return null;
    }
  }

  Future<void> muatDaftarJadwal({
    required String token,
    String? status,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDaftar;
    emit(
      state.copyWith(
        memuatDaftar: true,
        pesanErrorDaftar: null,
        sesiDitolak: false,
      ),
    );
    try {
      final daftar = await _api.ambilDaftarJadwalAdmin(
        token: token,
        status: status,
      );
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          daftarJadwal: daftar,
          pesanErrorDaftar: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: galat.message,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: 'Daftar jadwal belum dapat dimuat.',
        ),
      );
    }
  }

  Future<void> muatDetailJadwal({
    required String token,
    required int jadwalId,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDetail;
    emit(
      state.copyWith(
        memuatDetail: true,
        jadwalDetailIdAktif: jadwalId,
        detailJadwal: null,
        pesanErrorDetail: null,
        sesiDitolak: false,
      ),
    );
    try {
      final detail = await _api.ambilDetailJadwalAdmin(
        token: token,
        jadwalId: jadwalId,
      );
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detailJadwal: detail,
          pesanErrorDetail: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detailJadwal: null,
          pesanErrorDetail: galat.message,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detailJadwal: null,
          pesanErrorDetail: 'Detail jadwal belum dapat dimuat.',
        ),
      );
    }
  }

  void bersihkanStatusSimpan() {
    if (isClosed) return;
    emit(
      state.copyWith(
        pesanSimpanError: null,
        conflictCodeSimpan: null,
        unavailableReasonsSimpan: const <String>[],
        fieldErrorsSimpan: const <String, List<String>>{},
      ),
    );
  }

  void bersihkan() {
    _urutanKandidat++;
    _urutanDaftar++;
    _urutanDetail++;
    if (isClosed) return;
    emit(const AdminJadwalState());
  }
}
