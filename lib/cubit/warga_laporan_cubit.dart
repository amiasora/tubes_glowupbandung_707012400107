import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/foto_laporan.dart';
import '../models/titik_laporan.dart';
import '../services/gub_api_service.dart';

const _tetap = Object();

class WargaLaporanState {
  const WargaLaporanState({
    this.memuatDaftar = false,
    this.daftar = const <RingkasanLaporanApi>[],
    this.pesanErrorDaftar,
    this.statusCodeDaftar,
    this.memuatDetail = false,
    this.kodeDetailAktif,
    this.detail,
    this.pesanErrorDetail,
    this.statusCodeDetail,
    this.mengirimKlarifikasi = false,
    this.pesanKlarifikasiError,
    this.conflictCodeKlarifikasi,
    this.fieldErrorsKlarifikasi = const <String, List<String>>{},
    this.pesanKlarifikasiSukses,
    this.sesiDitolak = false,
  });

  final bool memuatDaftar;
  final List<RingkasanLaporanApi> daftar;
  final String? pesanErrorDaftar;
  final int? statusCodeDaftar;

  final bool memuatDetail;
  final String? kodeDetailAktif;
  final DetailLaporanApi? detail;
  final String? pesanErrorDetail;
  final int? statusCodeDetail;

  final bool mengirimKlarifikasi;
  final String? pesanKlarifikasiError;
  final String? conflictCodeKlarifikasi;
  final Map<String, List<String>> fieldErrorsKlarifikasi;
  final String? pesanKlarifikasiSukses;

  final bool sesiDitolak;

  WargaLaporanState copyWith({
    bool? memuatDaftar,
    List<RingkasanLaporanApi>? daftar,
    Object? pesanErrorDaftar = _tetap,
    Object? statusCodeDaftar = _tetap,
    bool? memuatDetail,
    Object? kodeDetailAktif = _tetap,
    Object? detail = _tetap,
    Object? pesanErrorDetail = _tetap,
    Object? statusCodeDetail = _tetap,
    bool? mengirimKlarifikasi,
    Object? pesanKlarifikasiError = _tetap,
    Object? conflictCodeKlarifikasi = _tetap,
    Map<String, List<String>>? fieldErrorsKlarifikasi,
    Object? pesanKlarifikasiSukses = _tetap,
    bool? sesiDitolak,
  }) => WargaLaporanState(
    memuatDaftar: memuatDaftar ?? this.memuatDaftar,
    daftar: daftar ?? this.daftar,
    pesanErrorDaftar: identical(pesanErrorDaftar, _tetap)
        ? this.pesanErrorDaftar
        : pesanErrorDaftar as String?,
    statusCodeDaftar: identical(statusCodeDaftar, _tetap)
        ? this.statusCodeDaftar
        : statusCodeDaftar as int?,
    memuatDetail: memuatDetail ?? this.memuatDetail,
    kodeDetailAktif: identical(kodeDetailAktif, _tetap)
        ? this.kodeDetailAktif
        : kodeDetailAktif as String?,
    detail: identical(detail, _tetap)
        ? this.detail
        : detail as DetailLaporanApi?,
    pesanErrorDetail: identical(pesanErrorDetail, _tetap)
        ? this.pesanErrorDetail
        : pesanErrorDetail as String?,
    statusCodeDetail: identical(statusCodeDetail, _tetap)
        ? this.statusCodeDetail
        : statusCodeDetail as int?,
    mengirimKlarifikasi: mengirimKlarifikasi ?? this.mengirimKlarifikasi,
    pesanKlarifikasiError: identical(pesanKlarifikasiError, _tetap)
        ? this.pesanKlarifikasiError
        : pesanKlarifikasiError as String?,
    conflictCodeKlarifikasi: identical(conflictCodeKlarifikasi, _tetap)
        ? this.conflictCodeKlarifikasi
        : conflictCodeKlarifikasi as String?,
    fieldErrorsKlarifikasi:
        fieldErrorsKlarifikasi ?? this.fieldErrorsKlarifikasi,
    pesanKlarifikasiSukses: identical(pesanKlarifikasiSukses, _tetap)
        ? this.pesanKlarifikasiSukses
        : pesanKlarifikasiSukses as String?,
    sesiDitolak: sesiDitolak ?? this.sesiDitolak,
  );
}

class WargaLaporanCubit extends Cubit<WargaLaporanState> {
  WargaLaporanCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const WargaLaporanState());

  final GubApiService _api;
  int _urutanDaftar = 0;
  int _urutanDetail = 0;

  Future<void> muatDaftar({
    required String token,
    String? status,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDaftar;
    emit(
      state.copyWith(
        memuatDaftar: true,
        pesanErrorDaftar: null,
        statusCodeDaftar: null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDaftarLaporanWarga(
        token: token,
        status: status,
      );
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          daftar: hasil,
          pesanErrorDaftar: null,
          statusCodeDaftar: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: galat.message,
          statusCodeDaftar: galat.statusCode,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pesanErrorDaftar: 'Daftar laporan warga belum dapat dimuat.',
        ),
      );
    }
  }

  Future<void> muatDetail({
    required String token,
    required String kodeLaporan,
    String fallbackNamaWarga = '',
    bool pertahankanPesanKlarifikasi = false,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDetail;
    emit(
      state.copyWith(
        memuatDetail: true,
        kodeDetailAktif: kodeLaporan,
        detail: pertahankanPesanKlarifikasi ? state.detail : null,
        pesanErrorDetail: null,
        statusCodeDetail: null,
        pesanKlarifikasiError: pertahankanPesanKlarifikasi
            ? state.pesanKlarifikasiError
            : null,
        conflictCodeKlarifikasi: pertahankanPesanKlarifikasi
            ? state.conflictCodeKlarifikasi
            : null,
        fieldErrorsKlarifikasi: pertahankanPesanKlarifikasi
            ? state.fieldErrorsKlarifikasi
            : const <String, List<String>>{},
        pesanKlarifikasiSukses: pertahankanPesanKlarifikasi
            ? state.pesanKlarifikasiSukses
            : null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDetailLaporanWarga(
        token: token,
        kodeLaporan: kodeLaporan,
        fallbackNamaWarga: fallbackNamaWarga,
      );
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detail: hasil,
          pesanErrorDetail: null,
          statusCodeDetail: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detail: pertahankanPesanKlarifikasi ? state.detail : null,
          pesanErrorDetail: galat.message,
          statusCodeDetail: galat.statusCode,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanDetail) return;
      emit(
        state.copyWith(
          memuatDetail: false,
          detail: pertahankanPesanKlarifikasi ? state.detail : null,
          pesanErrorDetail: 'Detail laporan belum dapat dimuat.',
        ),
      );
    }
  }

  /// Mengirim balasan klarifikasi Warga ke Laravel.
  /// Pada 409 (stale_permintaan / already_replied), detail terbaru dimuat ulang.
  Future<bool> kirimKlarifikasi({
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
    if (isClosed || state.mengirimKlarifikasi) return false;

    emit(
      state.copyWith(
        mengirimKlarifikasi: true,
        pesanKlarifikasiError: null,
        conflictCodeKlarifikasi: null,
        fieldErrorsKlarifikasi: const <String, List<String>>{},
        pesanKlarifikasiSukses: null,
        sesiDitolak: false,
      ),
    );

    try {
      final terbaru = await _api.kirimKlarifikasiWarga(
        token: token,
        kodeLaporan: kodeLaporan,
        permintaanId: permintaanId,
        penjelasan: penjelasan,
        fotoTambahan: fotoTambahan,
        usulanLokasi: usulanLokasi,
        usulanAlamat: usulanAlamat,
        usulanPatokan: usulanPatokan,
        fallbackNamaWarga: fallbackNamaWarga,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          mengirimKlarifikasi: false,
          detail: terbaru,
          kodeDetailAktif: terbaru.laporan.kodeLaporan ?? kodeLaporan,
          pesanKlarifikasiError: null,
          conflictCodeKlarifikasi: null,
          fieldErrorsKlarifikasi: const <String, List<String>>{},
          pesanKlarifikasiSukses:
              'Klarifikasi dikirim untuk diperiksa Admin.',
        ),
      );
      return true;
    } on ApiException catch (galat) {
      if (isClosed) return false;
      if (galat.isConflict) {
        emit(
          state.copyWith(
            mengirimKlarifikasi: false,
            pesanKlarifikasiError: galat.message,
            conflictCodeKlarifikasi: galat.conflictCode ?? 'conflict',
            fieldErrorsKlarifikasi: const <String, List<String>>{},
            pesanKlarifikasiSukses: null,
          ),
        );
        await muatDetail(
          token: token,
          kodeLaporan: kodeLaporan,
          fallbackNamaWarga: fallbackNamaWarga,
          pertahankanPesanKlarifikasi: true,
        );
        return false;
      }

      emit(
        state.copyWith(
          mengirimKlarifikasi: false,
          pesanKlarifikasiError: galat.message,
          conflictCodeKlarifikasi: null,
          fieldErrorsKlarifikasi: galat.fieldErrors,
          pesanKlarifikasiSukses: null,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          mengirimKlarifikasi: false,
          pesanKlarifikasiError: 'Klarifikasi belum tersimpan. Coba kirim ulang.',
          conflictCodeKlarifikasi: null,
          pesanKlarifikasiSukses: null,
        ),
      );
      return false;
    }
  }

  void bersihkanStatusKlarifikasi() {
    if (isClosed) return;
    emit(
      state.copyWith(
        pesanKlarifikasiError: null,
        conflictCodeKlarifikasi: null,
        fieldErrorsKlarifikasi: const <String, List<String>>{},
        pesanKlarifikasiSukses: null,
      ),
    );
  }

  void bersihkan() {
    _urutanDaftar++;
    _urutanDetail++;
    if (isClosed) return;
    emit(const WargaLaporanState());
  }
}
