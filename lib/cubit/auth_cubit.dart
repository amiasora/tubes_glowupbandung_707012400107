import 'dart:async' show unawaited;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../helpers/pengaturan_helper.dart';
import '../services/gub_api_service.dart';
import '../services/sesi_akun.dart';

enum AuthStatus { unauthenticated, loading, authenticated }

const _tetap = Object();

class AuthState {
  const AuthState({
    required this.status,
    this.akun,
    this.pesanError,
    this.fieldErrors = const <String, List<String>>{},
    this.pesanSesiBerakhir,
  });

  factory AuthState.awal() {
    final aktif = SesiAkun.aktif;
    if (aktif != null) {
      return AuthState(status: AuthStatus.authenticated, akun: aktif);
    }
    return const AuthState(status: AuthStatus.unauthenticated);
  }

  final AuthStatus status;
  final AkunAktif? akun;
  final String? pesanError;
  final Map<String, List<String>> fieldErrors;
  final String? pesanSesiBerakhir;

  bool get sedangMemuat => status == AuthStatus.loading;
  bool get terautentikasi => status == AuthStatus.authenticated && akun != null;

  AuthState copyWith({
    AuthStatus? status,
    Object? akun = _tetap,
    Object? pesanError = _tetap,
    Map<String, List<String>>? fieldErrors,
    Object? pesanSesiBerakhir = _tetap,
  }) => AuthState(
    status: status ?? this.status,
    akun: identical(akun, _tetap) ? this.akun : akun as AkunAktif?,
    pesanError: identical(pesanError, _tetap)
        ? this.pesanError
        : pesanError as String?,
    fieldErrors: fieldErrors ?? this.fieldErrors,
    pesanSesiBerakhir: identical(pesanSesiBerakhir, _tetap)
        ? this.pesanSesiBerakhir
        : pesanSesiBerakhir as String?,
  );
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({GubApiService? apiService})
    : _api = apiService ?? GubApiService.instance,
      super(AuthState.awal());

  final GubApiService _api;

  GubApiService get apiService => _api;

  Future<bool> masuk({
    required String email,
    required String password,
  }) async {
    if (isClosed || state.sedangMemuat) return false;

    emit(
      const AuthState(
        status: AuthStatus.loading,
      ),
    );

    try {
      final akun = await _api.login(email: email, password: password);
      if (isClosed) return false;

      SesiAkun.aktifkan(akun);
      unawaited(PengaturanHelper.instance.simpanSesiApi(akun));
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          akun: akun,
        ),
      );
      return true;
    } on ApiException catch (galat) {
      SesiAkun.keluar();
      unawaited(PengaturanHelper.instance.hapusSesiApi());
      if (isClosed) return false;
      emit(
        AuthState(
          status: AuthStatus.unauthenticated,
          pesanError: galat.message,
          fieldErrors: galat.fieldErrors,
        ),
      );
      return false;
    } catch (_) {
      SesiAkun.keluar();
      unawaited(PengaturanHelper.instance.hapusSesiApi());
      if (isClosed) return false;
      emit(
        const AuthState(
          status: AuthStatus.unauthenticated,
          pesanError: 'Akun belum dapat dimuat. Coba masuk kembali.',
        ),
      );
      return false;
    }
  }

  Future<void> keluar() async {
    final token = state.akun?.token ?? SesiAkun.aktif?.token;
    SesiAkun.keluar();
    unawaited(PengaturanHelper.instance.hapusSesiApi());
    if (!isClosed) {
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
    if (token != null && token.isNotEmpty) {
      await _api.logout(token: token);
    }
  }

  void tanganiTokenDitolak([String? pesan]) {
    SesiAkun.keluar();
    unawaited(PengaturanHelper.instance.hapusSesiApi());
    if (isClosed) return;
    emit(
      AuthState(
        status: AuthStatus.unauthenticated,
        pesanSesiBerakhir:
            pesan ??
            'Sesi Anda berakhir atau token ditolak. Silakan masuk kembali.',
      ),
    );
  }

  void bersihkanPesan() {
    if (isClosed) return;
    if (state.pesanError == null &&
        state.pesanSesiBerakhir == null &&
        state.fieldErrors.isEmpty) {
      return;
    }
    emit(
      state.copyWith(
        pesanError: null,
        pesanSesiBerakhir: null,
        fieldErrors: const <String, List<String>>{},
      ),
    );
  }

  void sinkronkanSesi() {
    if (isClosed) return;
    final aktif = SesiAkun.aktif;
    if (aktif == null && state.akun != null) {
      emit(const AuthState(status: AuthStatus.unauthenticated));
    } else if (aktif != null && !identical(aktif, state.akun)) {
      emit(AuthState(status: AuthStatus.authenticated, akun: aktif));
    }
  }
}
