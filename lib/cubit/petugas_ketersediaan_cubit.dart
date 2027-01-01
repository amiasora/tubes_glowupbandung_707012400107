import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/ketersediaan_petugas.dart';
import '../services/gub_api_service.dart';

class PetugasKetersediaanState {
  const PetugasKetersediaanState({
    this.memuat = false,
    this.menyimpan = false,
    this.data,
    this.pesanErrorMuat,
    this.profilTidakDitemukan = false,
    this.pesanErrorSimpan,
    this.fieldErrors = const <String, List<String>>{},
    this.pesanSukses,
    this.sesiDitolak = false,
    this.aksesDitolak = false,
  });

  final bool memuat;
  final bool menyimpan;
  final KetersediaanPetugasApi? data;
  final String? pesanErrorMuat;
  final bool profilTidakDitemukan;
  final String? pesanErrorSimpan;
  final Map<String, List<String>> fieldErrors;
  final String? pesanSukses;
  final bool sesiDitolak;
  final bool aksesDitolak;

  String? errorField(String key) {
    final list = fieldErrors[key];
    if (list == null || list.isEmpty) return null;
    return list.first;
  }

  PetugasKetersediaanState copyWith({
    bool? memuat,
    bool? menyimpan,
    KetersediaanPetugasApi? data,
    bool hapusData = false,
    String? pesanErrorMuat,
    bool hapusErrorMuat = false,
    bool? profilTidakDitemukan,
    String? pesanErrorSimpan,
    bool hapusErrorSimpan = false,
    Map<String, List<String>>? fieldErrors,
    String? pesanSukses,
    bool hapusSukses = false,
    bool? sesiDitolak,
    bool? aksesDitolak,
  }) {
    return PetugasKetersediaanState(
      memuat: memuat ?? this.memuat,
      menyimpan: menyimpan ?? this.menyimpan,
      data: hapusData ? null : (data ?? this.data),
      pesanErrorMuat: hapusErrorMuat
          ? null
          : (pesanErrorMuat ?? this.pesanErrorMuat),
      profilTidakDitemukan: profilTidakDitemukan ?? this.profilTidakDitemukan,
      pesanErrorSimpan: hapusErrorSimpan
          ? null
          : (pesanErrorSimpan ?? this.pesanErrorSimpan),
      fieldErrors: fieldErrors ?? this.fieldErrors,
      pesanSukses: hapusSukses ? null : (pesanSukses ?? this.pesanSukses),
      sesiDitolak: sesiDitolak ?? this.sesiDitolak,
      aksesDitolak: aksesDitolak ?? this.aksesDitolak,
    );
  }
}

/// Cubit baca & simpan Ketersediaan Saya Petugas mode API.
class PetugasKetersediaanCubit extends Cubit<PetugasKetersediaanState> {
  PetugasKetersediaanCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const PetugasKetersediaanState());

  final GubApiService _api;
  int _urutanMuat = 0;

  Future<void> muat({required String token}) async {
    final urutan = ++_urutanMuat;
    emit(
      state.copyWith(
        memuat: true,
        hapusErrorMuat: true,
        hapusErrorSimpan: true,
        hapusSukses: true,
        fieldErrors: const <String, List<String>>{},
        profilTidakDitemukan: false,
        aksesDitolak: false,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilKetersediaanPetugas(token: token);
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          data: hasil,
          hapusErrorMuat: true,
          profilTidakDitemukan: false,
        ),
      );
    } on ApiException catch (e) {
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          hapusData: e.isNotFound,
          pesanErrorMuat: e.message,
          profilTidakDitemukan: e.isNotFound,
          sesiDitolak: e.isUnauthenticated,
          aksesDitolak: e.isForbidden,
        ),
      );
    } catch (_) {
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          pesanErrorMuat: 'Ketersediaan belum dapat dimuat. Coba muat ulang.',
        ),
      );
    }
  }

  Future<KetersediaanPetugasApi?> simpan({
    required String token,
    required String statusKetersediaan,
    String? catatanKetersediaan,
    Map<HariKetersediaan, List<int>>? ketersediaanMingguan,
  }) async {
    if (state.menyimpan) return null;
    emit(
      state.copyWith(
        menyimpan: true,
        hapusErrorSimpan: true,
        hapusSukses: true,
        fieldErrors: const <String, List<String>>{},
        sesiDitolak: false,
        aksesDitolak: false,
      ),
    );
    try {
      final respons = await _api.simpanKetersediaanPetugas(
        token: token,
        statusKetersediaan: statusKetersediaan,
        catatanKetersediaan: catatanKetersediaan,
        ketersediaanMingguan: ketersediaanMingguan,
      );
      if (isClosed) return null;
      final sebelum = state.data;
      final hasilGabung = respons.copyWith(
        pilihanStatus:
            respons.pilihanStatus.isEmpty &&
                (sebelum?.pilihanStatus.isNotEmpty ?? false)
            ? sebelum!.pilihanStatus
            : null,
        daftarHari:
            respons.daftarHari.isEmpty &&
                (sebelum?.daftarHari.isNotEmpty ?? false)
            ? sebelum!.daftarHari
            : null,
      );
      emit(
        state.copyWith(
          menyimpan: false,
          data: hasilGabung,
          hapusErrorSimpan: true,
          fieldErrors: const <String, List<String>>{},
          pesanSukses:
              'Status ketersediaan diperbarui menjadi ${hasilGabung.labelStatusAktif}.',
        ),
      );
      return hasilGabung;
    } on ApiException catch (e) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpan: false,
          hapusData: e.isNotFound,
          profilTidakDitemukan: e.isNotFound,
          pesanErrorMuat: e.isNotFound ? e.message : null,
          pesanErrorSimpan: e.isNotFound ? null : e.message,
          fieldErrors: e.isValidation
              ? e.fieldErrors
              : const <String, List<String>>{},
          sesiDitolak: e.isUnauthenticated,
          aksesDitolak: e.isForbidden,
        ),
      );
      return null;
    } catch (_) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          menyimpan: false,
          pesanErrorSimpan:
              'Perubahan ketersediaan belum tersimpan. Coba lagi.',
        ),
      );
      return null;
    }
  }

  void hapusErrorField(String field) {
    if (!state.fieldErrors.containsKey(field) && state.pesanErrorSimpan == null) {
      return;
    }
    final sisa = Map<String, List<String>>.of(state.fieldErrors)..remove(field);
    emit(
      state.copyWith(
        fieldErrors: Map<String, List<String>>.unmodifiable(sisa),
        hapusErrorSimpan: true,
        hapusSukses: true,
      ),
    );
  }

  void bersihkan() {
    _urutanMuat++;
    emit(const PetugasKetersediaanState());
  }
}
