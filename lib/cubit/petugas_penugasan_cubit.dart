import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/jadwal_admin_api.dart';
import '../services/gub_api_service.dart';

class PetugasPenugasanState {
  const PetugasPenugasanState({
    this.memuatDaftar = false,
    this.daftar = const <PenugasanPetugasApi>[],
    this.pesanErrorDaftar,
    this.aksesDitolakDaftar = false,
    this.memuatDetail = false,
    this.jadwalIdDetailAktif,
    this.detail,
    this.pesanErrorDetail,
    this.aksesDitolakDetail = false,
    this.sedangMulai = false,
    this.pesanErrorMulai,
    this.conflictCodeMulai,
    this.sedangSelesai = false,
    this.pesanErrorSelesai,
    this.fieldErrorsSelesai = const <String, List<String>>{},
    this.conflictCodeSelesai,
    this.statusSelesaiBelumDiketahui = false,
    this.sesiDitolak = false,
  });

  final bool memuatDaftar;
  final List<PenugasanPetugasApi> daftar;
  final String? pesanErrorDaftar;
  final bool aksesDitolakDaftar;

  final bool memuatDetail;
  final int? jadwalIdDetailAktif;
  final PenugasanPetugasApi? detail;
  final String? pesanErrorDetail;
  final bool aksesDitolakDetail;

  final bool sedangMulai;
  final String? pesanErrorMulai;
  final String? conflictCodeMulai;

  final bool sedangSelesai;
  final String? pesanErrorSelesai;
  final Map<String, List<String>> fieldErrorsSelesai;
  final String? conflictCodeSelesai;
  final bool statusSelesaiBelumDiketahui;

  final bool sesiDitolak;

  PetugasPenugasanState copyWith({
    bool? memuatDaftar,
    List<PenugasanPetugasApi>? daftar,
    String? pesanErrorDaftar,
    bool hapusErrorDaftar = false,
    bool? aksesDitolakDaftar,
    bool? memuatDetail,
    int? jadwalIdDetailAktif,
    bool hapusDetailAktif = false,
    PenugasanPetugasApi? detail,
    bool hapusDetail = false,
    String? pesanErrorDetail,
    bool hapusErrorDetail = false,
    bool? aksesDitolakDetail,
    bool? sedangMulai,
    String? pesanErrorMulai,
    bool hapusErrorMulai = false,
    String? conflictCodeMulai,
    bool hapusConflictMulai = false,
    bool? sedangSelesai,
    String? pesanErrorSelesai,
    bool hapusErrorSelesai = false,
    Map<String, List<String>>? fieldErrorsSelesai,
    String? conflictCodeSelesai,
    bool hapusConflictSelesai = false,
    bool? statusSelesaiBelumDiketahui,
    bool? sesiDitolak,
  }) {
    return PetugasPenugasanState(
      memuatDaftar: memuatDaftar ?? this.memuatDaftar,
      daftar: daftar ?? this.daftar,
      pesanErrorDaftar: hapusErrorDaftar
          ? null
          : (pesanErrorDaftar ?? this.pesanErrorDaftar),
      aksesDitolakDaftar: aksesDitolakDaftar ?? this.aksesDitolakDaftar,
      memuatDetail: memuatDetail ?? this.memuatDetail,
      jadwalIdDetailAktif: hapusDetailAktif
          ? null
          : (jadwalIdDetailAktif ?? this.jadwalIdDetailAktif),
      detail: hapusDetail ? null : (detail ?? this.detail),
      pesanErrorDetail: hapusErrorDetail
          ? null
          : (pesanErrorDetail ?? this.pesanErrorDetail),
      aksesDitolakDetail: aksesDitolakDetail ?? this.aksesDitolakDetail,
      sedangMulai: sedangMulai ?? this.sedangMulai,
      pesanErrorMulai: hapusErrorMulai
          ? null
          : (pesanErrorMulai ?? this.pesanErrorMulai),
      conflictCodeMulai: hapusConflictMulai
          ? null
          : (conflictCodeMulai ?? this.conflictCodeMulai),
      sedangSelesai: sedangSelesai ?? this.sedangSelesai,
      pesanErrorSelesai: hapusErrorSelesai
          ? null
          : (pesanErrorSelesai ?? this.pesanErrorSelesai),
      fieldErrorsSelesai: fieldErrorsSelesai ?? this.fieldErrorsSelesai,
      conflictCodeSelesai: hapusConflictSelesai
          ? null
          : (conflictCodeSelesai ?? this.conflictCodeSelesai),
      statusSelesaiBelumDiketahui:
          statusSelesaiBelumDiketahui ?? this.statusSelesaiBelumDiketahui,
      sesiDitolak: sesiDitolak ?? this.sesiDitolak,
    );
  }
}

/// Cubit baca & aksi penugasan Petugas mode API (Tahap 7A & 7C).
class PetugasPenugasanCubit extends Cubit<PetugasPenugasanState> {
  PetugasPenugasanCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const PetugasPenugasanState());

  final GubApiService _api;
  int _urutanDaftar = 0;
  int _urutanDetail = 0;

  Future<void> muatDaftar({
    required String token,
    int? currentUserId,
  }) async {
    final urutan = ++_urutanDaftar;
    emit(
      state.copyWith(
        memuatDaftar: true,
        hapusErrorDaftar: true,
        aksesDitolakDaftar: false,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDaftarPenugasanPetugas(
        token: token,
        currentUserId: currentUserId,
      );
      if (isClosed || urutan != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          daftar: hasil,
          hapusErrorDaftar: true,
          aksesDitolakDaftar: false,
        ),
      );
    } on ApiException catch (e) {
      if (isClosed || urutan != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: e.message,
          aksesDitolakDaftar: e.isForbidden,
          sesiDitolak: e.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || urutan != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: 'Daftar penugasan belum dapat dimuat dari server.',
        ),
      );
    }
  }

  Future<void> muatDetail({
    required String token,
    required int jadwalId,
    int? currentUserId,
  }) async {
    final urutan = ++_urutanDetail;
    final bedaJadwal = state.jadwalIdDetailAktif != jadwalId;
    emit(
      state.copyWith(
        memuatDetail: true,
        jadwalIdDetailAktif: jadwalId,
        hapusDetail: bedaJadwal,
        hapusErrorDetail: true,
        aksesDitolakDetail: false,
        hapusErrorMulai: bedaJadwal,
        hapusConflictMulai: bedaJadwal,
        hapusErrorSelesai: bedaJadwal,
        hapusConflictSelesai: bedaJadwal,
        fieldErrorsSelesai: bedaJadwal
            ? const <String, List<String>>{}
            : state.fieldErrorsSelesai,
        statusSelesaiBelumDiketahui: bedaJadwal
            ? false
            : state.statusSelesaiBelumDiketahui,
        sesiDitolak: false,
      ),
    );
    try {
      final detail = await _api.ambilDetailPenugasanPetugas(
        token: token,
        jadwalId: jadwalId,
        currentUserId: currentUserId,
      );
      if (isClosed || urutan != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          jadwalIdDetailAktif: jadwalId,
          detail: detail,
          hapusErrorDetail: true,
          aksesDitolakDetail: false,
          statusSelesaiBelumDiketahui: detail.statusSelesai
              ? false
              : state.statusSelesaiBelumDiketahui,
        ),
      );
    } on ApiException catch (e) {
      if (isClosed || urutan != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          pesanErrorDetail: e.message,
          aksesDitolakDetail: e.isForbidden,
          sesiDitolak: e.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || urutan != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          pesanErrorDetail: 'Detail penugasan belum dapat dimuat dari server.',
        ),
      );
    }
  }

  /// Koordinator memulai penanganan (`Dijadwalkan` -> `Sedang ditangani`).
  Future<bool> mulaiPenanganan({
    required String token,
    required int jadwalId,
    int? currentUserId,
  }) async {
    if (state.sedangMulai || state.sedangSelesai) return false;
    emit(
      state.copyWith(
        sedangMulai: true,
        hapusErrorMulai: true,
        hapusConflictMulai: true,
        sesiDitolak: false,
      ),
    );
    try {
      final detailBaru = await _api.mulaiPenugasanPetugas(
        token: token,
        jadwalId: jadwalId,
        currentUserId: currentUserId,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangMulai: false,
          jadwalIdDetailAktif: jadwalId,
          detail: detailBaru,
          hapusErrorMulai: true,
          hapusConflictMulai: true,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangMulai: false,
          jadwalIdDetailAktif: jadwalId,
          pesanErrorMulai: e.message,
          conflictCodeMulai: e.conflictCode,
          sesiDitolak: e.isUnauthenticated,
        ),
      );
      if (e.isConflict) {
        await muatDetail(
          token: token,
          jadwalId: jadwalId,
          currentUserId: currentUserId,
        );
      }
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangMulai: false,
          pesanErrorMulai: 'Gagal memulai penanganan. Periksa koneksi lalu coba lagi.',
        ),
      );
      return false;
    }
  }

  /// Koordinator mengirim foto after dan menyelesaikan penanganan.
  /// Mencegah klik ganda, menangani 422 tanpa menghapus pratinjau, memuat ulang
  /// detail pada 409 tanpa kirim ulang otomatis, dan memeriksa status di server
  /// jika request sebelumnya timeout / status belum diketahui.
  Future<bool> selesaikanPenanganan({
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
    if (state.sedangSelesai || state.sedangMulai) return false;
    emit(
      state.copyWith(
        sedangSelesai: true,
        hapusErrorSelesai: true,
        hapusConflictSelesai: true,
        fieldErrorsSelesai: const <String, List<String>>{},
        statusSelesaiBelumDiketahui: false,
        sesiDitolak: false,
      ),
    );
    try {
      final detailBaru = await _api.selesaikanPenugasanPetugas(
        token: token,
        jadwalId: jadwalId,
        fotoBytes: fotoBytes,
        namaBerkas: namaBerkas,
        mimeType: mimeType,
        latitude: latitude,
        longitude: longitude,
        waktuPengambilanUtc: waktuPengambilanUtc,
        akurasiMeter: akurasiMeter,
        catatanPenyelesaian: catatanPenyelesaian,
        idempotencyKey: idempotencyKey,
        currentUserId: currentUserId,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangSelesai: false,
          jadwalIdDetailAktif: jadwalId,
          detail: detailBaru,
          hapusErrorSelesai: true,
          hapusConflictSelesai: true,
          fieldErrorsSelesai: const <String, List<String>>{},
          statusSelesaiBelumDiketahui: false,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (isClosed) return false;
      if (e.isUnauthenticated) {
        emit(
          state.copyWith(
            sedangSelesai: false,
            pesanErrorSelesai: e.message,
            sesiDitolak: true,
          ),
        );
        return false;
      }
      if (e.isNetworkError) {
        // Status request sebelumnya belum diketahui (timeout / putus koneksi):
        // cek dulu hasil penyelesaian di server sebelum meminta retry.
        try {
          final cekServer = await _api.ambilDetailPenugasanPetugas(
            token: token,
            jadwalId: jadwalId,
            currentUserId: currentUserId,
          );
          if (isClosed) return false;
          if (cekServer.statusSelesai || cekServer.menungguTinjauanAdmin) {
            emit(
              state.copyWith(
                sedangSelesai: false,
                jadwalIdDetailAktif: jadwalId,
                detail: cekServer,
                hapusErrorSelesai: true,
                hapusConflictSelesai: true,
                fieldErrorsSelesai: const <String, List<String>>{},
                statusSelesaiBelumDiketahui: false,
              ),
            );
            return true;
          }
          emit(
            state.copyWith(
              sedangSelesai: false,
              jadwalIdDetailAktif: jadwalId,
              detail: cekServer,
              statusSelesaiBelumDiketahui: true,
              pesanErrorSelesai:
                  'Status pengiriman sebelumnya belum diketahui (${e.message}). '
                  'Di server status masih "${cekServer.jadwal.status}". '
                  'Anda dapat mengirim ulang foto yang sama dengan kunci pengiriman yang sama.',
            ),
          );
          return false;
        } catch (_) {
          if (isClosed) return false;
          emit(
            state.copyWith(
              sedangSelesai: false,
              statusSelesaiBelumDiketahui: true,
              pesanErrorSelesai:
                  'Status pengiriman sebelumnya belum diketahui (${e.message}). '
                  'Periksa status di server atau kirim ulang dengan kunci pengiriman yang sama.',
            ),
          );
          return false;
        }
      }

      emit(
        state.copyWith(
          sedangSelesai: false,
          jadwalIdDetailAktif: jadwalId,
          pesanErrorSelesai: e.message,
          fieldErrorsSelesai: e.fieldErrors,
          conflictCodeSelesai: e.conflictCode,
          statusSelesaiBelumDiketahui: false,
        ),
      );
      if (e.isConflict) {
        await muatDetail(
          token: token,
          jadwalId: jadwalId,
          currentUserId: currentUserId,
        );
      }
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          sedangSelesai: false,
          statusSelesaiBelumDiketahui: true,
          pesanErrorSelesai:
              'Status penyelesaian belum diketahui. Cek status di server atau coba kirim ulang.',
        ),
      );
      return false;
    }
  }

  void bersihkanStatusAksi() {
    emit(
      state.copyWith(
        hapusErrorMulai: true,
        hapusConflictMulai: true,
        hapusErrorSelesai: true,
        hapusConflictSelesai: true,
        fieldErrorsSelesai: const <String, List<String>>{},
        statusSelesaiBelumDiketahui: false,
      ),
    );
  }

  void bersihkan() {
    _urutanDaftar++;
    _urutanDetail++;
    emit(const PetugasPenugasanState());
  }
}
