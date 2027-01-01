import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/warga_laporan_cubit.dart';
import '../cubit/warga_notifikasi_cubit.dart';
import '../db/database_helper.dart';
import '../models/laporan_sampah.dart';
import '../models/referensi_laporan.dart';
import '../services/sesi_akun.dart';
import '../widgets/dashboard_warga_view.dart';
import '../widgets/kerangka_warga.dart';
import 'riwayat_laporan.dart';

class Beranda extends StatefulWidget {
  const Beranda({super.key, this.idWarga = 1});
  final int idWarga;

  @override
  State<Beranda> createState() => _BerandaState();
}

class _BerandaState extends State<Beranda> {
  List<LaporanSampah> _laporan = [];
  List<KategoriLaporan> _kategori = [];
  bool _memuat = true;
  String? _galat;
  String _nama = '';
  int _belumDibaca = 0;
  int _nomorMuat = 0;
  WargaLaporanCubit? _cubitLokal;

  bool get _modeApi => SesiAkun.aktif?.modeApi == true;

  WargaLaporanCubit _dapatkanCubit() {
    try {
      return context.read<WargaLaporanCubit>();
    } catch (_) {
      return _cubitLokal ??= WargaLaporanCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muat() async {
    if (_modeApi) {
      final akun = SesiAkun.aktif;
      if (akun == null || akun.token == null || akun.token!.isEmpty) {
        if (mounted) tanganiSesiBerakhir(context);
        return;
      }
      setState(() => _nama = akun.nama);
      await _dapatkanCubit().muatDaftar(token: akun.token!);
      return;
    }

    final nomor = ++_nomorMuat;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final db = DatabaseHelper.instance;
      final laporan = await db.ambilLaporanWarga(widget.idWarga);
      final kategori = await db.ambilKategoriAktif();
      final notifikasi = await db.ambilNotifikasiWarga(widget.idWarga);
      final warga = await db.ambilWargaAktif();
      String? nama;
      for (final item in warga) {
        if (item['id_warga'] == widget.idWarga) nama = item['nama'] as String;
      }
      final pemilik = nama;
      if (pemilik == null) throw StateError('Akun warga tidak tersedia.');
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _laporan = laporan;
        _kategori = kategori;
        _nama = pemilik;
        _belumDibaca = notifikasi.where((item) => !item.sudahDibaca).length;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _memuat = false;
        _galat = 'Laporan belum dapat dimuat. Coba muat ulang.';
      });
    }
  }

  Future<void> _buka(String route) async {
    await Navigator.pushNamed<Object?>(context, route);
    if (mounted) await _muat();
  }

  Future<void> _bukaDetail(LaporanSampah laporan, String nama) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => DetailLaporanTersimpan(
          idLaporan: laporan.idLaporan ?? 0,
          kodeLaporan: laporan.kodeLaporan,
          idWarga: widget.idWarga,
          namaWarga: nama,
        ),
      ),
    );
    if (mounted) await _muat();
  }

  String _namaKategori(int id) {
    for (final item in _kategori) {
      if (item.idKategori == id) return item.namaKategori;
    }
    return 'Kategori tidak aktif';
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      final cubit = _dapatkanCubit();
      return BlocConsumer<WargaLaporanCubit, WargaLaporanState>(
        bloc: cubit,
        listenWhen: (sebelum, sesudah) =>
            !sebelum.sesiDitolak && sesudah.sesiDitolak,
        listener: (context, state) {
          tanganiSesiBerakhir(context, pesan: state.pesanErrorDaftar);
        },
        builder: (context, apiState) {
          final daftar = apiState.daftar
              .map(
                (item) => ItemLaporanDashboardWarga(
                  laporan: item.toLaporanSampah(),
                  namaKategori: item.namaKategori,
                ),
              )
              .toList(growable: false);
          final nama = SesiAkun.aktif?.nama ?? _nama;
          var belumDibacaApi = 0;
          try {
            belumDibacaApi = context
                .watch<WargaNotifikasiCubit>()
                .state
                .belumDibaca;
          } catch (_) {}
          return _bangunKerangka(
            daftar: daftar,
            memuatAwal: apiState.memuatDaftar && daftar.isEmpty,
            sedangRefresh: apiState.memuatDaftar,
            galat: apiState.pesanErrorDaftar,
            nama: nama,
            belumDibaca: belumDibacaApi,
            modeApi: true,
          );
        },
      );
    }

    final daftarLokal = _laporan
        .map(
          (item) => ItemLaporanDashboardWarga(
            laporan: item,
            namaKategori:
                item.namaKategoriSaatKirim ?? _namaKategori(item.idKategori),
          ),
        )
        .toList(growable: false);

    return _bangunKerangka(
      daftar: daftarLokal,
      memuatAwal: _memuat && daftarLokal.isEmpty,
      sedangRefresh: _memuat,
      galat: _galat,
      nama: _nama,
      belumDibaca: _belumDibaca,
      modeApi: false,
    );
  }

  Widget _bangunKerangka({
    required List<ItemLaporanDashboardWarga> daftar,
    required bool memuatAwal,
    required bool sedangRefresh,
    required String? galat,
    required String nama,
    required int belumDibaca,
    required bool modeApi,
  }) {
    return KerangkaWarga(
      menuAktif: MenuWarga.dashboard,
      onKembali: _muat,
      child: KontenWarga(
        children: [
          DashboardWargaView(
            namaWarga: nama,
            modeApi: modeApi,
            memuatAwal: memuatAwal,
            sedangRefresh: sedangRefresh,
            daftar: daftar,
            belumDibacaLokal: belumDibaca,
            galat: galat,
            onMuatUlang: _muat,
            onBuatLaporan: () => _buka(MenuWarga.buatLaporan.route),
            onBukaRiwayat: () => _buka(MenuWarga.riwayat.route),
            onBukaNotifikasi: () => _buka(MenuWarga.notifikasi.route),
            onBukaDetail: (laporan) => _bukaDetail(laporan, nama),
          ),
        ],
      ),
    );
  }
}
