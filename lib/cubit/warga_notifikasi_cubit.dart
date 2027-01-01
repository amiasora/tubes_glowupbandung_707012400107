import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/notifikasi_laporan.dart';
import '../services/gub_api_service.dart';

class WargaNotifikasiState {
  const WargaNotifikasiState({
    this.memuat = false,
    this.hanyaBelumDibaca = false,
    this.daftar = const <NotifikasiWargaApi>[],
    this.total = 0,
    this.belumDibaca = 0,
    this.sedangMenandaiId,
    this.sedangMenandaiSemua = false,
    this.pesanError,
    this.pesanErrorAksi,
    this.pesanSukses,
    this.sesiDitolak = false,
    this.aksesDitolak = false,
  });

  final bool memuat;
  final bool hanyaBelumDibaca;
  final List<NotifikasiWargaApi> daftar;
  final int total;
  final int belumDibaca;
  final int? sedangMenandaiId;
  final bool sedangMenandaiSemua;
  final String? pesanError;
  final String? pesanErrorAksi;
  final String? pesanSukses;
  final bool sesiDitolak;
  final bool aksesDitolak;

  bool get sedangSibukAksi => sedangMenandaiId != null || sedangMenandaiSemua;

  WargaNotifikasiState copyWith({
    bool? memuat,
    bool? hanyaBelumDibaca,
    List<NotifikasiWargaApi>? daftar,
    int? total,
    int? belumDibaca,
    int? sedangMenandaiId,
    bool hapusSedangMenandaiId = false,
    bool? sedangMenandaiSemua,
    String? pesanError,
    bool hapusError = false,
    String? pesanErrorAksi,
    bool hapusErrorAksi = false,
    String? pesanSukses,
    bool hapusSukses = false,
    bool? sesiDitolak,
    bool? aksesDitolak,
  }) {
    return WargaNotifikasiState(
      memuat: memuat ?? this.memuat,
      hanyaBelumDibaca: hanyaBelumDibaca ?? this.hanyaBelumDibaca,
      daftar: daftar ?? this.daftar,
      total: total ?? this.total,
      belumDibaca: belumDibaca ?? this.belumDibaca,
      sedangMenandaiId: hapusSedangMenandaiId
          ? null
          : (sedangMenandaiId ?? this.sedangMenandaiId),
      sedangMenandaiSemua: sedangMenandaiSemua ?? this.sedangMenandaiSemua,
      pesanError: hapusError ? null : (pesanError ?? this.pesanError),
      pesanErrorAksi: hapusErrorAksi
          ? null
          : (pesanErrorAksi ?? this.pesanErrorAksi),
      pesanSukses: hapusSukses ? null : (pesanSukses ?? this.pesanSukses),
      sesiDitolak: sesiDitolak ?? this.sesiDitolak,
      aksesDitolak: aksesDitolak ?? this.aksesDitolak,
    );
  }
}

/// Cubit untuk mengelola daftar & status baca Notifikasi Warga mode API.
class WargaNotifikasiCubit extends Cubit<WargaNotifikasiState> {
  WargaNotifikasiCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const WargaNotifikasiState());

  final GubApiService _api;
  int _urutanMuat = 0;

  Future<void> muat({
    required String token,
    bool? hanyaBelumDibaca,
    bool pertahankanPesanSukses = false,
  }) async {
    final filterAktif = hanyaBelumDibaca ?? state.hanyaBelumDibaca;
    final urutan = ++_urutanMuat;
    emit(
      state.copyWith(
        memuat: true,
        hanyaBelumDibaca: filterAktif,
        hapusError: true,
        hapusErrorAksi: true,
        hapusSukses: !pertahankanPesanSukses,
        aksesDitolak: false,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilNotifikasiWarga(
        token: token,
        hanyaBelumDibaca: filterAktif,
      );
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          hanyaBelumDibaca: filterAktif,
          daftar: hasil.items,
          total: hasil.total,
          belumDibaca: hasil.belumDibaca,
          hapusError: true,
        ),
      );
    } on ApiException catch (e) {
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          hanyaBelumDibaca: filterAktif,
          pesanError: e.message,
          sesiDitolak: e.isUnauthenticated,
          aksesDitolak: e.isForbidden,
        ),
      );
    } catch (_) {
      if (isClosed || urutan != _urutanMuat) return;
      emit(
        state.copyWith(
          memuat: false,
          hanyaBelumDibaca: filterAktif,
          pesanError: 'Notifikasi belum dapat dimuat. Coba muat ulang.',
        ),
      );
    }
  }

  Future<bool> tandaiDibaca({
    required String token,
    required int notifikasiId,
  }) async {
    if (state.sedangSibukAksi) return false;
    emit(
      state.copyWith(
        sedangMenandaiId: notifikasiId,
        hapusErrorAksi: true,
        hapusSukses: true,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.tandaiNotifikasiWargaDibaca(
        token: token,
        notifikasiId: notifikasiId,
      );
      if (isClosed) return false;

      final waktuBaca = hasil.notifikasi?.dibacaAtUtc ?? DateTime.now().toUtc();
      var sebelumnyaBelumDibaca = false;
      final daftarDiperbarui = <NotifikasiWargaApi>[];
      for (final item in state.daftar) {
        if (item.id == notifikasiId) {
          if (!item.sudahDibaca) sebelumnyaBelumDibaca = true;
          final baru =
              hasil.notifikasi ??
              item.copyWith(sudahDibaca: true, dibacaAtUtc: waktuBaca);
          if (!state.hanyaBelumDibaca) {
            daftarDiperbarui.add(baru);
          }
        } else {
          daftarDiperbarui.add(item);
        }
      }

      final belumDibacaBaru =
          hasil.belumDibaca ??
          (sebelumnyaBelumDibaca && state.belumDibaca > 0
              ? state.belumDibaca - 1
              : state.belumDibaca);
      final totalBaru = hasil.total ?? state.total;

      emit(
        state.copyWith(
          hapusSedangMenandaiId: true,
          daftar: List<NotifikasiWargaApi>.unmodifiable(daftarDiperbarui),
          total: totalBaru,
          belumDibaca: belumDibacaBaru < 0 ? 0 : belumDibacaBaru,
          pesanSukses: 'Notifikasi ditandai sudah dibaca.',
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          hapusSedangMenandaiId: true,
          pesanErrorAksi: e.message,
          sesiDitolak: e.isUnauthenticated,
          aksesDitolak: e.isForbidden,
        ),
      );
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          hapusSedangMenandaiId: true,
          pesanErrorAksi: 'Notifikasi belum dapat ditandai dibaca. Coba lagi.',
        ),
      );
      return false;
    }
  }

  Future<bool> tandaiSemuaDibaca({required String token}) async {
    if (state.sedangSibukAksi || state.belumDibaca <= 0) return false;
    emit(
      state.copyWith(
        sedangMenandaiSemua: true,
        hapusErrorAksi: true,
        hapusSukses: true,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.tandaiSemuaNotifikasiWargaDibaca(token: token);
      if (isClosed) return false;

      final sekarang = DateTime.now().toUtc();
      final daftarDiperbarui = state.hanyaBelumDibaca
          ? const <NotifikasiWargaApi>[]
          : state.daftar
                .map(
                  (item) => item.sudahDibaca
                      ? item
                      : item.copyWith(sudahDibaca: true, dibacaAtUtc: sekarang),
                )
                .toList(growable: false);

      emit(
        state.copyWith(
          sedangMenandaiSemua: false,
          daftar: daftarDiperbarui,
          total: hasil.total ?? state.total,
          belumDibaca: hasil.belumDibaca ?? 0,
          pesanSukses: 'Semua notifikasi ditandai sudah dibaca.',
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangMenandaiSemua: false,
          pesanErrorAksi: e.message,
          sesiDitolak: e.isUnauthenticated,
          aksesDitolak: e.isForbidden,
        ),
      );
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangMenandaiSemua: false,
          pesanErrorAksi:
              'Semua notifikasi belum dapat ditandai dibaca. Coba lagi.',
        ),
      );
      return false;
    }
  }

  void bersihkan() {
    _urutanMuat++;
    emit(const WargaNotifikasiState());
  }
}
