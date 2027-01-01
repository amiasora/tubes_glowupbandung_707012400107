import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/auth_cubit.dart';
import '../pages/beranda.dart';
import '../pages/dashboard_operasional.dart';
import '../pages/login.dart';
import '../services/sesi_akun.dart';

class KerangkaNavigasi extends StatelessWidget {
  const KerangkaNavigasi({super.key});

  @override
  Widget build(BuildContext context) {
    AuthCubit? authCubit;
    try {
      authCubit = context.read<AuthCubit>();
    } catch (_) {
      authCubit = null;
    }

    if (authCubit == null) {
      return _halamanUntukAkun(SesiAkun.aktif);
    }

    return BlocBuilder<AuthCubit, AuthState>(
      bloc: authCubit,
      builder: (context, state) => _halamanUntukAkun(state.akun ?? SesiAkun.aktif),
    );
  }

  Widget _halamanUntukAkun(AkunAktif? akun) {
    if (akun == null) return const HalamanLogin();

    return switch (akun.peran) {
      PeranAkun.warga => Beranda(idWarga: akun.id),
      PeranAkun.admin => DashboardAdmin(akun: akun),
      PeranAkun.petugas => DashboardPetugas(akun: akun),
    };
  }
}