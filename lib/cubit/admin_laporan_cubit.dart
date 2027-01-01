import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/laporan_sampah.dart';
import '../models/pemeriksaan_lokasi_foto.dart';
import '../models/verifikasi_laporan.dart';
import '../services/gub_api_service.dart';

const _tetap = Object();

class AdminLaporanState {
  const AdminLaporanState({
    this.memuatDaftar = false,
    this.pernahMemuatDaftar = false,
    this.daftar = const <RingkasanLaporanApi>[],
    this.daftarBaruDashboard = const <RingkasanLaporanApi>[],
    this.metaDaftar,
    this.pesanErrorDaftar,
    this.statusCodeDaftar,
    this.filterStatusServer,
    this.filterBalasanBelumDitinjau = false,
    this.filterFotoAfterPerluVerifikasi = false,
    this.memuatBalasan = false,
    this.pernahMemuatBalasan = false,
    this.daftarBalasan = const <RingkasanLaporanApi>[],
    this.pesanErrorBalasan,
    this.memuatDetail = false,
    this.kodeDetailAktif,
    this.detail,
    this.pesanErrorDetail,
    this.statusCodeDetail,
    this.menyimpanKeputusan = false,
    this.pesanSimpanError,
    this.conflictCodeSimpan,
    this.fieldErrorsSimpan = const <String, List<String>>{},
    this.pesanSimpanSukses,
    this.menyimpanVerifikasiFotoAfter = false,
    this.pesanVerifikasiFotoAfterError,
    this.conflictCodeVerifikasiFotoAfter,
    this.fieldErrorsVerifikasiFotoAfter = const <String, List<String>>{},
    this.pesanVerifikasiFotoAfterSukses,
    this.fotoIdGagalStale,
    this.sesiDitolak = false,
  });

  final bool memuatDaftar;
  final bool pernahMemuatDaftar;
  final List<RingkasanLaporanApi> daftar;
  final List<RingkasanLaporanApi> daftarBaruDashboard;
  final MetaDaftarLaporanAdminApi? metaDaftar;
  final String? pesanErrorDaftar;
  final int? statusCodeDaftar;
  final String? filterStatusServer;
  final bool filterBalasanBelumDitinjau;
  final bool filterFotoAfterPerluVerifikasi;

  final bool memuatBalasan;
  final bool pernahMemuatBalasan;
  final List<RingkasanLaporanApi> daftarBalasan;
  final String? pesanErrorBalasan;

  final bool memuatDetail;
  final String? kodeDetailAktif;
  final DetailLaporanApi? detail;
  final String? pesanErrorDetail;
  final int? statusCodeDetail;

  final bool menyimpanKeputusan;
  final String? pesanSimpanError;
  final String? conflictCodeSimpan;
  final Map<String, List<String>> fieldErrorsSimpan;
  final String? pesanSimpanSukses;

  final bool menyimpanVerifikasiFotoAfter;
  final String? pesanVerifikasiFotoAfterError;
  final String? conflictCodeVerifikasiFotoAfter;
  final Map<String, List<String>> fieldErrorsVerifikasiFotoAfter;
  final String? pesanVerifikasiFotoAfterSukses;
  final int? fotoIdGagalStale;

  final bool sesiDitolak;

  AdminLaporanState copyWith({
    bool? memuatDaftar,
    bool? pernahMemuatDaftar,
    List<RingkasanLaporanApi>? daftar,
    List<RingkasanLaporanApi>? daftarBaruDashboard,
    Object? metaDaftar = _tetap,
    Object? pesanErrorDaftar = _tetap,
    Object? statusCodeDaftar = _tetap,
    Object? filterStatusServer = _tetap,
    bool? filterBalasanBelumDitinjau,
    bool? filterFotoAfterPerluVerifikasi,
    bool? memuatBalasan,
    bool? pernahMemuatBalasan,
    List<RingkasanLaporanApi>? daftarBalasan,
    Object? pesanErrorBalasan = _tetap,
    bool? memuatDetail,
    Object? kodeDetailAktif = _tetap,
    Object? detail = _tetap,
    Object? pesanErrorDetail = _tetap,
    Object? statusCodeDetail = _tetap,
    bool? menyimpanKeputusan,
    Object? pesanSimpanError = _tetap,
    Object? conflictCodeSimpan = _tetap,
    Map<String, List<String>>? fieldErrorsSimpan,
    Object? pesanSimpanSukses = _tetap,
    bool? menyimpanVerifikasiFotoAfter,
    Object? pesanVerifikasiFotoAfterError = _tetap,
    Object? conflictCodeVerifikasiFotoAfter = _tetap,
    Map<String, List<String>>? fieldErrorsVerifikasiFotoAfter,
    Object? pesanVerifikasiFotoAfterSukses = _tetap,
    Object? fotoIdGagalStale = _tetap,
    bool? sesiDitolak,
  }) => AdminLaporanState(
    memuatDaftar: memuatDaftar ?? this.memuatDaftar,
    pernahMemuatDaftar: pernahMemuatDaftar ?? this.pernahMemuatDaftar,
    daftar: daftar ?? this.daftar,
    daftarBaruDashboard: daftarBaruDashboard ?? this.daftarBaruDashboard,
    metaDaftar: identical(metaDaftar, _tetap)
        ? this.metaDaftar
        : metaDaftar as MetaDaftarLaporanAdminApi?,
    pesanErrorDaftar: identical(pesanErrorDaftar, _tetap)
        ? this.pesanErrorDaftar
        : pesanErrorDaftar as String?,
    statusCodeDaftar: identical(statusCodeDaftar, _tetap)
        ? this.statusCodeDaftar
        : statusCodeDaftar as int?,
    filterStatusServer: identical(filterStatusServer, _tetap)
        ? this.filterStatusServer
        : filterStatusServer as String?,
    filterBalasanBelumDitinjau:
        filterBalasanBelumDitinjau ?? this.filterBalasanBelumDitinjau,
    filterFotoAfterPerluVerifikasi:
        filterFotoAfterPerluVerifikasi ?? this.filterFotoAfterPerluVerifikasi,
    memuatBalasan: memuatBalasan ?? this.memuatBalasan,
    pernahMemuatBalasan: pernahMemuatBalasan ?? this.pernahMemuatBalasan,
    daftarBalasan: daftarBalasan ?? this.daftarBalasan,
    pesanErrorBalasan: identical(pesanErrorBalasan, _tetap)
        ? this.pesanErrorBalasan
        : pesanErrorBalasan as String?,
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
    menyimpanKeputusan: menyimpanKeputusan ?? this.menyimpanKeputusan,
    pesanSimpanError: identical(pesanSimpanError, _tetap)
        ? this.pesanSimpanError
        : pesanSimpanError as String?,
    conflictCodeSimpan: identical(conflictCodeSimpan, _tetap)
        ? this.conflictCodeSimpan
        : conflictCodeSimpan as String?,
    fieldErrorsSimpan: fieldErrorsSimpan ?? this.fieldErrorsSimpan,
    pesanSimpanSukses: identical(pesanSimpanSukses, _tetap)
        ? this.pesanSimpanSukses
        : pesanSimpanSukses as String?,
    menyimpanVerifikasiFotoAfter:
        menyimpanVerifikasiFotoAfter ?? this.menyimpanVerifikasiFotoAfter,
    pesanVerifikasiFotoAfterError:
        identical(pesanVerifikasiFotoAfterError, _tetap)
        ? this.pesanVerifikasiFotoAfterError
        : pesanVerifikasiFotoAfterError as String?,
    conflictCodeVerifikasiFotoAfter:
        identical(conflictCodeVerifikasiFotoAfter, _tetap)
        ? this.conflictCodeVerifikasiFotoAfter
        : conflictCodeVerifikasiFotoAfter as String?,
    fieldErrorsVerifikasiFotoAfter:
        fieldErrorsVerifikasiFotoAfter ?? this.fieldErrorsVerifikasiFotoAfter,
    pesanVerifikasiFotoAfterSukses:
        identical(pesanVerifikasiFotoAfterSukses, _tetap)
        ? this.pesanVerifikasiFotoAfterSukses
        : pesanVerifikasiFotoAfterSukses as String?,
    fotoIdGagalStale: identical(fotoIdGagalStale, _tetap)
        ? this.fotoIdGagalStale
        : fotoIdGagalStale as int?,
    sesiDitolak: sesiDitolak ?? this.sesiDitolak,
  );
}

class AdminLaporanCubit extends Cubit<AdminLaporanState> {
  AdminLaporanCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(const AdminLaporanState());

  final GubApiService _api;
  int _urutanDaftar = 0;
  int _urutanBalasan = 0;
  int _urutanDetail = 0;

  Future<void> muatDaftar({
    required String token,
    String? status,
    bool balasanBelumDitinjau = false,
    bool fotoAfterPerluVerifikasi = false,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDaftar;
    final modeKhusus = balasanBelumDitinjau || fotoAfterPerluVerifikasi;
    final statusEfektif = modeKhusus ? null : status;
    final filterBerubah =
        statusEfektif != state.filterStatusServer ||
        balasanBelumDitinjau != state.filterBalasanBelumDitinjau ||
        fotoAfterPerluVerifikasi != state.filterFotoAfterPerluVerifikasi;
    emit(
      state.copyWith(
        memuatDaftar: true,
        daftar: filterBerubah ? const <RingkasanLaporanApi>[] : state.daftar,
        filterStatusServer: statusEfektif,
        filterBalasanBelumDitinjau: balasanBelumDitinjau,
        filterFotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
        pesanErrorDaftar: null,
        statusCodeDaftar: null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDaftarLaporanAdminDenganMeta(
        token: token,
        status: statusEfektif,
        balasanBelumDitinjau: balasanBelumDitinjau,
        fotoAfterPerluVerifikasi: fotoAfterPerluVerifikasi,
      );
      if (isClosed || nomor != _urutanDaftar) return;
      final tersaring = balasanBelumDitinjau
          ? hasil.daftar
                .where(
                  (item) =>
                      item.adaBalasanBelumDitinjau &&
                      !item.menungguBalasanWarga,
                )
                .toList(growable: false)
          : hasil.daftar;
      final daftarBaruTerbaru = !modeKhusus &&
              statusEfektif?.trim().toLowerCase() == 'baru'
          ? tersaring
          : (!modeKhusus && statusEfektif == null)
          ? tersaring
                .where((item) => item.statusPenanganan == StatusPenanganan.baru)
                .toList(growable: false)
          : state.daftarBaruDashboard;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pernahMemuatDaftar: true,
          daftar: tersaring,
          daftarBaruDashboard: daftarBaruTerbaru,
          metaDaftar: hasil.meta ?? state.metaDaftar,
          daftarBalasan: balasanBelumDitinjau ? tersaring : state.daftarBalasan,
          pesanErrorDaftar: null,
          statusCodeDaftar: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanDaftar) return;
      emit(
        state.copyWith(
          memuatDaftar: false,
          pernahMemuatDaftar: true,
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
          pernahMemuatDaftar: true,
          pesanErrorDaftar: 'Daftar laporan admin belum dapat dimuat.',
        ),
      );
    }
  }

  Future<void> muatBalasanBelumDitinjau({required String token}) async {
    if (isClosed) return;
    final nomor = ++_urutanBalasan;
    emit(
      state.copyWith(
        memuatBalasan: true,
        pesanErrorBalasan: null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDaftarLaporanAdminDenganMeta(
        token: token,
        balasanBelumDitinjau: true,
      );
      if (isClosed || nomor != _urutanBalasan) return;
      final siapDitinjau = hasil.daftar
          .where(
            (item) =>
                item.adaBalasanBelumDitinjau && !item.menungguBalasanWarga,
          )
          .toList(growable: false);
      emit(
        state.copyWith(
          memuatBalasan: false,
          pernahMemuatBalasan: true,
          daftarBalasan: siapDitinjau,
          metaDaftar: hasil.meta ?? state.metaDaftar,
          pesanErrorBalasan: null,
        ),
      );
    } on ApiException catch (galat) {
      if (isClosed || nomor != _urutanBalasan) return;
      emit(
        state.copyWith(
          memuatBalasan: false,
          pernahMemuatBalasan: true,
          pesanErrorBalasan: galat.message,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
    } catch (_) {
      if (isClosed || nomor != _urutanBalasan) return;
      emit(
        state.copyWith(
          memuatBalasan: false,
          pernahMemuatBalasan: true,
          pesanErrorBalasan: 'Antrean balasan klarifikasi belum dapat dimuat.',
        ),
      );
    }
  }

  Future<void> muatDetail({
    required String token,
    required String kodeLaporan,
    bool pertahankanPesanSimpan = false,
  }) async {
    if (isClosed) return;
    final nomor = ++_urutanDetail;
    emit(
      state.copyWith(
        memuatDetail: true,
        kodeDetailAktif: kodeLaporan,
        detail: pertahankanPesanSimpan ? state.detail : null,
        pesanErrorDetail: null,
        statusCodeDetail: null,
        pesanSimpanError: pertahankanPesanSimpan ? state.pesanSimpanError : null,
        conflictCodeSimpan:
            pertahankanPesanSimpan ? state.conflictCodeSimpan : null,
        fieldErrorsSimpan: pertahankanPesanSimpan
            ? state.fieldErrorsSimpan
            : const <String, List<String>>{},
        pesanSimpanSukses:
            pertahankanPesanSimpan ? state.pesanSimpanSukses : null,
        pesanVerifikasiFotoAfterError: pertahankanPesanSimpan
            ? state.pesanVerifikasiFotoAfterError
            : null,
        conflictCodeVerifikasiFotoAfter: pertahankanPesanSimpan
            ? state.conflictCodeVerifikasiFotoAfter
            : null,
        fieldErrorsVerifikasiFotoAfter: pertahankanPesanSimpan
            ? state.fieldErrorsVerifikasiFotoAfter
            : const <String, List<String>>{},
        pesanVerifikasiFotoAfterSukses: pertahankanPesanSimpan
            ? state.pesanVerifikasiFotoAfterSukses
            : null,
        fotoIdGagalStale: pertahankanPesanSimpan
            ? state.fotoIdGagalStale
            : null,
        sesiDitolak: false,
      ),
    );
    try {
      final hasil = await _api.ambilDetailLaporanAdmin(
        token: token,
        kodeLaporan: kodeLaporan,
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
          detail: pertahankanPesanSimpan ? state.detail : null,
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
          detail: pertahankanPesanSimpan ? state.detail : null,
          pesanErrorDetail: 'Detail laporan belum dapat dimuat.',
        ),
      );
    }
  }

  /// Menyimpan keputusan verifikasi Admin ke Laravel.
  /// Pada 409, detail terbaru dimuat ulang otomatis tanpa mengirim keputusan ulang.
  Future<bool> simpanVerifikasi({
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
    if (isClosed || state.menyimpanKeputusan) return false;

    emit(
      state.copyWith(
        menyimpanKeputusan: true,
        pesanSimpanError: null,
        conflictCodeSimpan: null,
        fieldErrorsSimpan: const <String, List<String>>{},
        pesanSimpanSukses: null,
        sesiDitolak: false,
      ),
    );

    try {
      final terbaru = await _api.simpanVerifikasiAdmin(
        token: token,
        kodeLaporan: kodeLaporan,
        versi: versi,
        hasil: hasil,
        catatan: catatan,
        kebutuhanKlarifikasi: kebutuhanKlarifikasi,
        bagianDiminta: bagianDiminta,
        terapkanUsulanLokasi: terapkanUsulanLokasi,
        terapkanPerbaikanAlamat: terapkanPerbaikanAlamat,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          menyimpanKeputusan: false,
          detail: terbaru,
          kodeDetailAktif: terbaru.laporan.kodeLaporan ?? kodeLaporan,
          pesanSimpanError: null,
          conflictCodeSimpan: null,
          fieldErrorsSimpan: const <String, List<String>>{},
          pesanSimpanSukses:
              'Keputusan tersimpan · ${terbaru.laporan.statusPenanganan.nilaiDatabase}',
        ),
      );
      return true;
    } on ApiException catch (galat) {
      if (isClosed) return false;
      if (galat.isConflict) {
        emit(
          state.copyWith(
            menyimpanKeputusan: false,
            pesanSimpanError: galat.message,
            conflictCodeSimpan: galat.conflictCode ?? 'conflict',
            fieldErrorsSimpan: const <String, List<String>>{},
            pesanSimpanSukses: null,
          ),
        );
        // Muat ulang detail terbaru dari server tanpa mengirim ulang keputusan.
        await muatDetail(
          token: token,
          kodeLaporan: kodeLaporan,
          pertahankanPesanSimpan: true,
        );
        return false;
      }

      emit(
        state.copyWith(
          menyimpanKeputusan: false,
          pesanSimpanError: galat.message,
          conflictCodeSimpan: null,
          fieldErrorsSimpan: galat.fieldErrors,
          pesanSimpanSukses: null,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          menyimpanKeputusan: false,
          pesanSimpanError: 'Keputusan belum tersimpan. Coba simpan kembali.',
          conflictCodeSimpan: null,
          pesanSimpanSukses: null,
        ),
      );
      return false;
    }
  }

  /// Menyimpan keputusan verifikasi bukti Foto After Admin (`setujui_bukti` atau
  /// `minta_foto_ulang`) ke `POST /api/admin/jadwal/{jadwalId}/foto-after/verifikasi`.
  /// Pada 200, memakai data jadwal & laporan terbaru dari respons.
  /// Pada 409 (`stale_foto_after` / `no_pending_foto_after`), menampilkan pesan
  /// server dan memuat ulang detail tanpa mengirim ulang otomatis.
  Future<bool> verifikasiFotoAfter({
    required String token,
    required String kodeLaporan,
    required int jadwalId,
    required int fotoId,
    required String keputusan,
    String catatan = '',
  }) async {
    if (isClosed || state.menyimpanVerifikasiFotoAfter) return false;

    emit(
      state.copyWith(
        menyimpanVerifikasiFotoAfter: true,
        pesanVerifikasiFotoAfterError: null,
        conflictCodeVerifikasiFotoAfter: null,
        fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
        pesanVerifikasiFotoAfterSukses: null,
        fotoIdGagalStale: null,
        sesiDitolak: false,
      ),
    );

    try {
      final hasil = await _api.verifikasiFotoAfterAdmin(
        token: token,
        jadwalId: jadwalId,
        fotoId: fotoId,
        keputusan: keputusan,
        catatan: catatan,
        detailSaatIni: state.detail,
      );
      if (isClosed) return false;

      if (hasil.detailLaporan != null) {
        emit(
          state.copyWith(
            menyimpanVerifikasiFotoAfter: false,
            detail: hasil.detailLaporan,
            kodeDetailAktif:
                hasil.detailLaporan!.laporan.kodeLaporan ?? kodeLaporan,
            pesanVerifikasiFotoAfterError: null,
            conflictCodeVerifikasiFotoAfter: null,
            fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
            pesanVerifikasiFotoAfterSukses:
                hasil.pesan ??
                (keputusan == 'setujui_bukti'
                    ? 'Bukti foto after disetujui · Selesai.'
                    : 'Permintaan foto ulang dikirim ke Koordinator.'),
            fotoIdGagalStale: null,
          ),
        );
      } else {
        emit(
          state.copyWith(
            menyimpanVerifikasiFotoAfter: false,
            pesanVerifikasiFotoAfterError: null,
            conflictCodeVerifikasiFotoAfter: null,
            fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
            pesanVerifikasiFotoAfterSukses:
                hasil.pesan ?? 'Keputusan bukti foto after tersimpan.',
            fotoIdGagalStale: null,
          ),
        );
        await muatDetail(
          token: token,
          kodeLaporan: kodeLaporan,
          pertahankanPesanSimpan: true,
        );
      }
      return true;
    } on ApiException catch (galat) {
      if (isClosed) return false;
      if (galat.isConflict) {
        emit(
          state.copyWith(
            menyimpanVerifikasiFotoAfter: false,
            pesanVerifikasiFotoAfterError: galat.message,
            conflictCodeVerifikasiFotoAfter: galat.conflictCode ?? 'conflict',
            fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
            pesanVerifikasiFotoAfterSukses: null,
            fotoIdGagalStale: fotoId,
          ),
        );
        await muatDetail(
          token: token,
          kodeLaporan: kodeLaporan,
          pertahankanPesanSimpan: true,
        );
        return false;
      }

      emit(
        state.copyWith(
          menyimpanVerifikasiFotoAfter: false,
          pesanVerifikasiFotoAfterError: galat.message,
          conflictCodeVerifikasiFotoAfter: null,
          fieldErrorsVerifikasiFotoAfter: galat.fieldErrors,
          pesanVerifikasiFotoAfterSukses: null,
          fotoIdGagalStale: null,
          sesiDitolak: galat.isUnauthenticated,
        ),
      );
      return false;
    } catch (_) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          menyimpanVerifikasiFotoAfter: false,
          pesanVerifikasiFotoAfterError:
              'Keputusan bukti foto after belum tersimpan. Coba lagi.',
          conflictCodeVerifikasiFotoAfter: null,
          pesanVerifikasiFotoAfterSukses: null,
          fotoIdGagalStale: null,
        ),
      );
      return false;
    }
  }

  void bersihkanStatusVerifikasiFotoAfter() {
    if (isClosed) return;
    emit(
      state.copyWith(
        pesanVerifikasiFotoAfterError: null,
        conflictCodeVerifikasiFotoAfter: null,
        fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
        pesanVerifikasiFotoAfterSukses: null,
        fotoIdGagalStale: null,
      ),
    );
  }

  Future<HasilPemeriksaanLokasiFoto?> analisisLokasiFoto({
    required String token,
    required String kodeLaporan,
    required SidikPemeriksaanLokasiFoto sidik,
  }) async {
    try {
      return await _api.analisisLokasiFotoAdmin(
        token: token,
        kodeLaporan: kodeLaporan,
        sidik: sidik,
      );
    } on ApiException catch (galat) {
      if (galat.isUnauthenticated) {
        if (!isClosed) {
          emit(
            state.copyWith(
              pesanErrorDetail: galat.message,
              statusCodeDetail: galat.statusCode,
              sesiDitolak: true,
            ),
          );
        }
        return null;
      }
      rethrow;
    }
  }

  void bersihkanStatusSimpan() {
    if (isClosed) return;
    emit(
      state.copyWith(
        pesanSimpanError: null,
        conflictCodeSimpan: null,
        fieldErrorsSimpan: const <String, List<String>>{},
        pesanSimpanSukses: null,
        menyimpanVerifikasiFotoAfter: false,
        pesanVerifikasiFotoAfterError: null,
        conflictCodeVerifikasiFotoAfter: null,
        fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
        pesanVerifikasiFotoAfterSukses: null,
        fotoIdGagalStale: null,
      ),
    );
  }

  void bersihkanDetail() {
    _urutanDetail++;
    if (isClosed) return;
    emit(
      state.copyWith(
        memuatDetail: false,
        kodeDetailAktif: null,
        detail: null,
        pesanErrorDetail: null,
        statusCodeDetail: null,
        menyimpanKeputusan: false,
        pesanSimpanError: null,
        conflictCodeSimpan: null,
        fieldErrorsSimpan: const <String, List<String>>{},
        pesanSimpanSukses: null,
        menyimpanVerifikasiFotoAfter: false,
        pesanVerifikasiFotoAfterError: null,
        conflictCodeVerifikasiFotoAfter: null,
        fieldErrorsVerifikasiFotoAfter: const <String, List<String>>{},
        pesanVerifikasiFotoAfterSukses: null,
        fotoIdGagalStale: null,
      ),
    );
  }

  void bersihkan() {
    _urutanDaftar++;
    _urutanBalasan++;
    _urutanDetail++;
    if (isClosed) return;
    emit(const AdminLaporanState());
  }
}
