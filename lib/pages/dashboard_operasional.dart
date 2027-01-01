import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/admin_laporan_cubit.dart';
import '../db/database_helper.dart';
import '../models/laporan_sampah.dart';
import '../models/verifikasi_laporan.dart';
import '../services/gub_api_service.dart';
import '../services/sesi_akun.dart';
import '../widgets/dashboard_admin_view.dart';
import '../widgets/kerangka_warga.dart';
import 'jadwal_operasional.dart'
    show JadwalAdmin, tampilkanDialogPeranPetugas;
import 'pemeriksaan_admin.dart';
import 'penjadwalan_admin_api.dart';

export 'jadwal_operasional.dart' show DashboardPetugas;

class DashboardAdmin extends StatefulWidget {
  const DashboardAdmin({
    super.key,
    required this.akun,
    this.daftarLengkap = false,
    this.khususJadwal = false,
    this.idLaporanAwal,
    this.kodeLaporanAwal,
  });

  final AkunAktif akun;
  final bool daftarLengkap;
  final bool khususJadwal;
  final int? idLaporanAwal;
  final String? kodeLaporanAwal;

  @override
  State<DashboardAdmin> createState() => _DashboardAdminState();
}

class _DashboardAdminState extends State<DashboardAdmin> {
  Future<List<Map<String, Object?>>>? _laporan;
  AdminLaporanCubit? _cubitLokal;
  int _versiFilter = 0;
  int? _laporanDipilih;
  String? _kodeDipilih;
  final _gulir = ScrollController();
  StatusPenanganan? _statusPilihan;
  HasilVerifikasi? _hasilPilihan;
  DateTimeRange? _periodePilihan;
  StatusPenanganan? _statusAktif;
  HasilVerifikasi? _hasilAktif;
  DateTimeRange? _periodeAktif;
  bool _antreanBalasanAktif = false;
  bool _antreanFotoAfterAktif = false;

  bool get _modeApi => widget.akun.modeApi;

  AdminLaporanCubit _dapatkanCubit() {
    try {
      return context.read<AdminLaporanCubit>();
    } catch (_) {
      return _cubitLokal ??= AdminLaporanCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    _laporanDipilih = widget.idLaporanAwal;
    _kodeDipilih = widget.kodeLaporanAwal;
    if (_modeApi) {
      _statusPilihan = StatusPenanganan.baru;
      _statusAktif = StatusPenanganan.baru;
      if (!widget.khususJadwal) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _muatUlang();
        });
      }
    } else {
      _laporan = DatabaseHelper.instance.ambilRingkasanLaporanAdmin(
        widget.akun.id,
      );
    }
  }

  @override
  void didUpdateWidget(covariant DashboardAdmin oldWidget) {
    super.didUpdateWidget(oldWidget);
    final akunBerubah =
        widget.akun.id != oldWidget.akun.id ||
        widget.akun.token != oldWidget.akun.token ||
        widget.akun.modeApi != oldWidget.akun.modeApi;
    if (akunBerubah && !widget.khususJadwal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _muatUlang();
      });
    }
  }

  @override
  void dispose() {
    _gulir.dispose();
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muatUlang() async {
    if (!mounted) return;
    if (_modeApi) {
      if (widget.khususJadwal) return;
      final token = widget.akun.token;
      if (token == null || token.isEmpty) {
        tanganiSesiBerakhir(context);
        return;
      }
      final cubit = _dapatkanCubit();
      if (!widget.daftarLengkap) {
        await Future.wait([
          cubit.muatDaftar(token: token, status: 'Baru'),
          cubit.muatBalasanBelumDitinjau(token: token),
        ]);
      } else if (_antreanBalasanAktif) {
        await cubit.muatDaftar(token: token, balasanBelumDitinjau: true);
      } else if (_antreanFotoAfterAktif) {
        await cubit.muatDaftar(token: token, fotoAfterPerluVerifikasi: true);
      } else {
        await cubit.muatDaftar(
          token: token,
          status: _statusAktif?.nilaiDatabase,
        );
      }
      return;
    }
    setState(() {
      _laporan = DatabaseHelper.instance.ambilRingkasanLaporanAdmin(
        widget.akun.id,
      );
    });
  }

  void _pilihTabAntreanApi({
    bool balasan = false,
    bool fotoAfter = false,
    StatusPenanganan? status,
  }) {
    setState(() {
      _antreanBalasanAktif = balasan;
      _antreanFotoAfterAktif = fotoAfter;
      _statusPilihan = (balasan || fotoAfter) ? null : status;
      _statusAktif = (balasan || fotoAfter) ? null : status;
      _hasilPilihan = null;
      _hasilAktif = null;
      _periodePilihan = null;
      _periodeAktif = null;
      _versiFilter++;
    });
    _muatUlang();
  }

  Future<void> _bukaLaporan(int id, {String? kodeLaporan}) async {
    if (widget.daftarLengkap) {
      setState(() {
        _laporanDipilih = id;
        _kodeDipilih = kodeLaporan;
      });
      if (_gulir.hasClients) _gulir.jumpTo(0);
      return;
    }
    final argumen = _modeApi && kodeLaporan != null && kodeLaporan.isNotEmpty
        ? <String, Object?>{'idLaporan': id, 'kodeLaporan': kodeLaporan}
        : id;
    await Navigator.pushNamed<void>(
      context,
      '/admin/laporan',
      arguments: argumen,
    );
    if (mounted) await _muatUlang();
  }

  Future<void> _jadwalkan(Map<String, Object?> item) async {
    final disimpan = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => JadwalAdmin(
          akun: widget.akun,
          idLaporan: item['id_laporan'] as int,
          kodeLaporan: item['kode_laporan'] as String,
          versiLaporan: item['versi'] as int,
        ),
      ),
    );
    if (!mounted) return;
    await _muatUlang();
    if (mounted && disimpan == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jadwal dan penugasan tersimpan.')),
      );
    }
  }

  bool _siapJadwal(Map<String, Object?> item) =>
      item['status_penanganan'] == HasilVerifikasi.sesuai.statusBaru &&
      HasilVerifikasi.sesuai.cocok(item['hasil_verifikasi']);

  Future<void> _pilihPeriode() async {
    final sekarangWib = DateTime.now().toUtc().add(const Duration(hours: 7));
    final pilihan = await showDateRangePicker(
      context: context,
      initialDateRange: _periodePilihan,
      currentDate: DateTime(
        sekarangWib.year,
        sekarangWib.month,
        sekarangWib.day,
      ),
      firstDate: DateTime(2000),
      lastDate: DateTime(sekarangWib.year + 10, 12, 31),
      helpText: 'Periode pengiriman (WIB)',
      saveText: 'Pilih periode',
    );
    if (!mounted || pilihan == null) return;
    setState(() => _periodePilihan = pilihan);
  }

  void _terapkanFilter() {
    final statusBerubah =
        _statusAktif != _statusPilihan ||
        _antreanBalasanAktif ||
        _antreanFotoAfterAktif;
    setState(() {
      _antreanBalasanAktif = false;
      _antreanFotoAfterAktif = false;
      _statusAktif = _statusPilihan;
      _hasilAktif = _hasilPilihan;
      _periodeAktif = _periodePilihan;
    });
    if (_modeApi && statusBerubah) {
      _muatUlang();
    }
  }

  void _resetFilter() {
    final statusBerubah =
        _statusAktif != null ||
        _antreanBalasanAktif ||
        _antreanFotoAfterAktif;
    setState(() {
      _versiFilter++;
      _antreanBalasanAktif = false;
      _antreanFotoAfterAktif = false;
      _statusPilihan = null;
      _hasilPilihan = null;
      _periodePilihan = null;
      _statusAktif = null;
      _hasilAktif = null;
      _periodeAktif = null;
    });
    if (_modeApi && statusBerubah) {
      _muatUlang();
    }
  }

  List<Map<String, Object?>> _saring(List<Map<String, Object?>> semua) {
    final periode = _periodeAktif;
    DateTime? mulai;
    DateTime? sebelum;
    if (periode != null) {
      final awal = periode.start;
      final akhir = periode.end;
      const selisihWib = Duration(hours: 7);
      mulai = DateTime.utc(
        awal.year,
        awal.month,
        awal.day,
      ).subtract(selisihWib);
      sebelum = DateTime.utc(
        akhir.year,
        akhir.month,
        akhir.day + 1,
      ).subtract(selisihWib);
    }
    return semua
        .where((item) {
          if (_antreanBalasanAktif) {
            final siap =
                item['ada_balasan_belum_ditinjau'] == true &&
                item['menunggu_balasan_warga'] != true;
            if (!siap) return false;
          }
          if (!_antreanBalasanAktif &&
              !_antreanFotoAfterAktif &&
              _statusAktif != null &&
              item['status_penanganan'] != _statusAktif!.nilaiDatabase) {
            return false;
          }
          if (_hasilAktif != null &&
              !_hasilAktif!.cocok(item['hasil_verifikasi'])) {
            return false;
          }
          final waktu = DateTime.parse(item['dibuat_at_utc'] as String);
          return (mulai == null || !waktu.isBefore(mulai)) &&
              (sebelum == null || waktu.isBefore(sebelum));
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      if (widget.khususJadwal) {
        return HalamanDaftarJadwalAdminApi(akun: widget.akun);
      }

      final cubit = _dapatkanCubit();
      return BlocConsumer<AdminLaporanCubit, AdminLaporanState>(
        bloc: cubit,
        listenWhen: (sebelum, sesudah) =>
            !sebelum.sesiDitolak && sesudah.sesiDitolak,
        listener: (context, state) {
          tanganiSesiBerakhir(
            context,
            pesan: state.pesanErrorDaftar ?? state.pesanErrorDetail,
          );
        },
        builder: (context, apiState) {
          final daftar = apiState.daftar
              .map((item) => item.toAdminMap())
              .toList(growable: false);
          final daftarBaruDashboard = apiState.daftarBaruDashboard
              .map((item) => item.toAdminMap())
              .toList(growable: false);
          final daftarBalasan = apiState.daftarBalasan
              .where(
                (item) =>
                    item.adaBalasanBelumDitinjau && !item.menungguBalasanWarga,
              )
              .map((item) => item.toAdminMap())
              .toList(growable: false);
          final adalahDashboardUtama =
              !widget.daftarLengkap && !widget.khususJadwal;
          final dataUtama = adalahDashboardUtama ? daftarBaruDashboard : daftar;
          final memuatAwal = adalahDashboardUtama
              ? ((!apiState.pernahMemuatDaftar &&
                        apiState.pesanErrorDaftar == null) ||
                    ((apiState.memuatDaftar || apiState.memuatBalasan) &&
                        dataUtama.isEmpty &&
                        daftarBalasan.isEmpty &&
                        apiState.pesanErrorDaftar == null &&
                        apiState.pesanErrorBalasan == null))
              : (apiState.memuatDaftar && daftar.isEmpty);
          return _bangunScaffold(
            context,
            memuat: memuatAwal,
            sedangRefresh: apiState.memuatDaftar || apiState.memuatBalasan,
            galat: apiState.pesanErrorDaftar,
            galatBalasanApi: apiState.pesanErrorBalasan,
            data: dataUtama,
            dataBalasanApi: daftarBalasan,
            metaRingkasanApi: apiState.metaDaftar,
          );
        },
      );
    }

    return FutureBuilder<List<Map<String, Object?>>>(
      future: _laporan,
      builder: (context, snapshot) => _bangunScaffold(
        context,
        memuat:
            !snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting,
        sedangRefresh: snapshot.connectionState == ConnectionState.waiting,
        galat: snapshot.hasError
            ? 'Muat ulang untuk mencoba kembali.'
            : null,
        data: snapshot.data ?? const [],
      ),
    );
  }

  Widget _bangunScaffold(
    BuildContext context, {
    required bool memuat,
    required bool sedangRefresh,
    required String? galat,
    String? galatBalasanApi,
    required List<Map<String, Object?>> data,
    List<Map<String, Object?>> dataBalasanApi = const [],
    MetaDaftarLaporanAdminApi? metaRingkasanApi,
  }) {
    final adaDetailDipilih = _modeApi
        ? (_kodeDipilih != null && _kodeDipilih!.isNotEmpty)
        : _laporanDipilih != null;
    final adalahDashboardUtama = !widget.daftarLengkap && !widget.khususJadwal;

    if (adalahDashboardUtama) {
      final baruNilai = StatusPenanganan.baru.nilaiDatabase;
      final kodeBalasan = <Object?>{};
      final daftarBalasan = <Map<String, Object?>>[];
      if (_modeApi) {
        for (final item in dataBalasanApi) {
          final siap =
              item['ada_balasan_belum_ditinjau'] == true &&
              item['menunggu_balasan_warga'] != true;
          if (siap && kodeBalasan.add(item['kode_laporan'])) {
            daftarBalasan.add(item);
          }
        }
      } else {
        for (final item in data) {
          if (item['klarifikasi_masuk_at_utc'] != null &&
              kodeBalasan.add(item['kode_laporan'])) {
            daftarBalasan.add(item);
          }
        }
      }
      final daftarBaru = data
          .where(
            (item) =>
                item['status_penanganan'] == baruNilai &&
                (_modeApi || !kodeBalasan.contains(item['kode_laporan'])),
          )
          .toList(growable: false);
      final siapLokal = _modeApi
          ? const <Map<String, Object?>>[]
          : data.where(_siapJadwal).toList(growable: false);

      return KerangkaPeran(
        peran: PeranAkun.admin,
        ruteAktif: '/',
        menu: const {
          '/': 'Dashboard',
          '/admin/laporan': 'Laporan Masuk',
          '/admin/jadwal': 'Penjadwalan',
        },
        onKembali: _muatUlang,
        child: KontenWarga(
          controller: _gulir,
          children: [
            DashboardAdminView(
              namaAdmin: widget.akun.nama,
              modeApi: _modeApi,
              memuatAwal: memuat,
              sedangRefresh: sedangRefresh,
              laporanBaru: daftarBaru,
              balasanKlarifikasi: daftarBalasan,
              metaRingkasan: metaRingkasanApi,
              siapDijadwalkanLokal: siapLokal,
              galatUtama: galat,
              galatBalasan: galatBalasanApi,
              onMuatUlang: _muatUlang,
              onBukaSemuaLaporan: () async {
                await Navigator.pushNamed<void>(context, '/admin/laporan');
                if (mounted) await _muatUlang();
              },
              onTinjauLaporan: _bukaLaporan,
              onJadwalkanLokal: _modeApi ? null : _jadwalkan,
            ),
          ],
        ),
      );
    }

    return KerangkaPeran(
      peran: PeranAkun.admin,
      ruteAktif: widget.khususJadwal
          ? '/admin/jadwal'
          : widget.daftarLengkap
          ? '/admin/laporan'
          : '/',
      menu: const {
        '/': 'Dashboard',
        '/admin/laporan': 'Laporan Masuk',
        '/admin/jadwal': 'Penjadwalan',
      },
      onKembali: _muatUlang,
      child: KontenWarga(
        controller: _gulir,
        children: [
          JudulHalamanWarga(
            judul: widget.khususJadwal
                ? 'Penjadwalan Pengangkutan'
                : widget.daftarLengkap
                ? 'Laporan Masuk'
                : 'Dashboard Admin',
            deskripsi: widget.khususJadwal
                ? 'Atur tim dan waktu untuk laporan yang diterima.'
                : widget.daftarLengkap
                ? 'Telusuri laporan dan riwayat keputusan.'
                : 'Halo, ${widget.akun.nama}. Tinjau laporan dan kelola penugasan.',
            aksi: widget.khususJadwal
                ? OutlinedButton.icon(
                    key: const ValueKey('atur-peran-penjadwalan'),
                    onPressed: () async {
                      final berubah = await tampilkanDialogPeranPetugas(
                        context,
                        akun: widget.akun,
                      );
                      if (context.mounted && berubah) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Peran operasional petugas diperbarui.',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.badge_outlined, size: 18),
                    label: const Text('Atur Peran Petugas'),
                  )
                : !widget.daftarLengkap
                ? FilledButton.icon(
                    onPressed: () async {
                      await Navigator.pushNamed<void>(
                        context,
                        '/admin/laporan',
                      );
                      if (mounted) await _muatUlang();
                    },
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Lihat Laporan Masuk'),
                  )
                : null,
          ),
          if (memuat)
            const LinearProgressIndicator(semanticsLabel: 'Memuat laporan')
          else if (galat != null)
            KeadaanGlow(
              judul: 'Daftar laporan belum dapat dimuat',
              pesan: galat,
              icon: Icons.error_outline,
              aksi: OutlinedButton(
                onPressed: _muatUlang,
                child: const Text('Muat ulang'),
              ),
            )
          else ...[
            if (widget.daftarLengkap && adaDetailDipilih) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _laporanDipilih = null;
                      _kodeDipilih = null;
                    });
                    if (_modeApi) {
                      _dapatkanCubit().bersihkanDetail();
                    }
                  },
                  icon: const Icon(Icons.close),
                  label: const Text('Tutup detail'),
                ),
              ),
              PemeriksaanAdmin(
                key: ValueKey(_modeApi ? _kodeDipilih : _laporanDipilih),
                akun: widget.akun,
                idLaporan: _laporanDipilih ?? 0,
                kodeLaporan: _kodeDipilih,
                onBerubah: _muatUlang,
              ),
              const SizedBox(height: 20),
            ],
            if (widget.daftarLengkap && _modeApi) _barAntreanApi(),
            if (widget.daftarLengkap) _panelFilter(),
            if (widget.khususJadwal)
              ..._isiJadwal(data)
            else
              ..._isiLaporan(data, dataBalasanApi: dataBalasanApi),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: sedangRefresh ? null : _muatUlang,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Muat ulang laporan'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barAntreanApi() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('tab-admin-baru'),
          label: const Text('Laporan Baru'),
          selected:
              !_antreanBalasanAktif &&
              !_antreanFotoAfterAktif &&
              _statusAktif == StatusPenanganan.baru,
          onSelected: (_) =>
              _pilihTabAntreanApi(status: StatusPenanganan.baru),
        ),
        ChoiceChip(
          key: const ValueKey('tab-admin-balasan-klarifikasi'),
          label: const Text('Balasan Klarifikasi'),
          selected: _antreanBalasanAktif,
          onSelected: (_) => _pilihTabAntreanApi(balasan: true),
        ),
        ChoiceChip(
          key: const ValueKey('tab-admin-foto-after-verifikasi'),
          label: const Text('Tinjauan Foto After'),
          selected: _antreanFotoAfterAktif,
          onSelected: (_) => _pilihTabAntreanApi(fotoAfter: true),
        ),
        ChoiceChip(
          key: const ValueKey('tab-admin-semua'),
          label: const Text('Semua Status'),
          selected:
              !_antreanBalasanAktif &&
              !_antreanFotoAfterAktif &&
              _statusAktif == null,
          onSelected: (_) => _pilihTabAntreanApi(status: null),
        ),
      ],
    ),
  );

  Widget _panelFilter() {
    final periode = _periodePilihan;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: KeyedSubtree(
          key: ValueKey(_versiFilter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                'Filter laporan',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              KisiGlow(
                lebarMinimum: 235,
                children: [
                  DropdownButtonFormField<StatusPenanganan>(
                    initialValue: _statusPilihan,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Status penanganan',
                    ),
                    hint: const Text('Semua status'),
                    items: [
                      const DropdownMenuItem<StatusPenanganan>(
                        child: Text('Semua status'),
                      ),
                      for (final status in StatusPenanganan.values)
                        DropdownMenuItem(
                          value: status,
                          child: Text(status.nilaiDatabase),
                        ),
                    ],
                    onChanged: (status) =>
                        setState(() => _statusPilihan = status),
                  ),
                  DropdownButtonFormField<HasilVerifikasi>(
                    initialValue: _hasilPilihan,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hasil verifikasi',
                    ),
                    hint: const Text('Semua hasil'),
                    items: [
                      const DropdownMenuItem<HasilVerifikasi>(
                        child: Text('Semua hasil'),
                      ),
                      for (final hasil in HasilVerifikasi.values)
                        DropdownMenuItem(
                          value: hasil,
                          child: Text(hasil.label),
                        ),
                    ],
                    onChanged: (hasil) => setState(() => _hasilPilihan = hasil),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pilihPeriode,
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(
                      periode == null
                          ? 'Pilih periode pengiriman (WIB)'
                          : '${tanggalWarga(periode.start)} – ${tanggalWarga(periode.end)} WIB',
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _terapkanFilter,
                    child: const Text('Terapkan Filter'),
                  ),
                  OutlinedButton(
                    onPressed: _resetFilter,
                    child: const Text('Reset Filter'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _isiLaporan(
    List<Map<String, Object?>> semua, {
    List<Map<String, Object?>> dataBalasanApi = const [],
  }) {
    final laporan = _saring(semua);
    final baru = StatusPenanganan.baru.nilaiDatabase;
    final antrean = <Map<String, Object?>>[];
    final kodeSudahMasuk = <Object?>{};
    for (final item in dataBalasanApi) {
      final siap =
          item['ada_balasan_belum_ditinjau'] == true &&
          item['menunggu_balasan_warga'] != true;
      if (siap && kodeSudahMasuk.add(item['kode_laporan'])) {
        antrean.add(item);
      }
    }
    for (final item in laporan) {
      final balasanSiap = _modeApi
          ? (item['ada_balasan_belum_ditinjau'] == true &&
                item['menunggu_balasan_warga'] != true)
          : item['klarifikasi_masuk_at_utc'] != null;
      if ((item['status_penanganan'] == baru || balasanSiap) &&
          kodeSudahMasuk.add(item['kode_laporan'])) {
        antrean.add(item);
      }
    }
    final ditampilkan = widget.daftarLengkap ? laporan : antrean.take(5);
    final siap = laporan.where(_siapJadwal).take(5);

    return [
      if (!widget.daftarLengkap) ...[
        KisiGlow(
          lebarMinimum: 132,
          kolomMaksimal: 5,
          children: [
            KartuRingkasanGlow(
              label: 'Perlu ditinjau',
              angka: antrean.length,
              icon: Icons.fact_check_outlined,
              aksenJingga: true,
            ),
            if (_modeApi)
              KartuRingkasanGlow(
                label: 'Balasan siap ditinjau',
                angka: dataBalasanApi.length,
                icon: Icons.mark_chat_unread_outlined,
                aksenJingga: true,
              )
            else ...[
              KartuRingkasanGlow(
                label: 'Diterima',
                angka: _jumlah(laporan, 'Diterima'),
                icon: Icons.check_circle_outline,
              ),
              KartuRingkasanGlow(
                label: 'Diproses',
                angka: _jumlah(laporan, 'Diproses'),
                icon: Icons.local_shipping_outlined,
              ),
              KartuRingkasanGlow(
                label: 'Selesai',
                angka: _jumlah(laporan, 'Selesai'),
                icon: Icons.task_alt,
              ),
              KartuRingkasanGlow(
                label: 'Ditolak',
                angka: _jumlah(laporan, 'Ditolak'),
                icon: Icons.block,
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        Text(
          'Antrean peninjauan',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
      ],
      if (ditampilkan.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              widget.daftarLengkap
                  ? (_antreanBalasanAktif
                        ? 'Belum ada balasan klarifikasi yang siap ditinjau.'
                        : _antreanFotoAfterAktif
                        ? 'Belum ada bukti foto after yang menunggu tinjauan Admin.'
                        : semua.isEmpty
                        ? 'Belum ada laporan.'
                        : 'Tidak ada laporan yang sesuai filter.')
                  : 'Belum ada laporan baru atau klarifikasi yang perlu ditinjau.',
            ),
          ),
        ),
      if (ditampilkan.isNotEmpty)
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 405,
          children: [for (final item in ditampilkan) _kartuLaporan(item)],
        ),
      if (!widget.daftarLengkap && siap.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Siap dijadwalkan', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 405,
          children: [for (final item in siap) _kartuLaporan(item)],
        ),
      ],
      const SizedBox(height: 12),
      if (widget.daftarLengkap)
        Text('${laporan.length} dari ${semua.length} laporan ditampilkan.')
      else
        OutlinedButton(
          onPressed: () async {
            await Navigator.pushNamed<void>(context, '/admin/laporan');
            if (mounted) await _muatUlang();
          },
          child: const Text('Lihat Laporan Masuk'),
        ),
    ];
  }

  List<Widget> _isiJadwal(List<Map<String, Object?>> laporan) {
    final siap = laporan.where(_siapJadwal).toList();
    final berjalan = laporan
        .where((item) => item['status_penanganan'] == 'Diproses')
        .toList();
    return [
      Text('Siap dijadwalkan', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      if (siap.isEmpty)
        const KeadaanGlow(
          judul: 'Belum ada laporan siap dijadwalkan',
          pesan:
              'Laporan yang dinyatakan Sesuai dan diterima akan muncul di sini.',
          icon: Icons.calendar_today_outlined,
        )
      else
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 405,
          children: [for (final item in siap) _kartuLaporan(item)],
        ),
      const SizedBox(height: 22),
      Text('Penugasan berjalan', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      if (berjalan.isEmpty)
        const KeadaanGlow(
          judul: 'Belum ada penugasan berjalan',
          pesan: 'Simpan jadwal untuk menetapkan tim pengangkutan.',
          icon: Icons.local_shipping_outlined,
        )
      else
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 405,
          children: [
            for (final item in berjalan)
              _kartuLaporan(item, jadwalBerjalan: true),
          ],
        ),
    ];
  }

  int _jumlah(List<Map<String, Object?>> laporan, String status) =>
      laporan.where((item) => item['status_penanganan'] == status).length;

  Widget _kartuLaporan(
    Map<String, Object?> item, {
    bool jadwalBerjalan = false,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final status = item['status_penanganan'] as String;
    final waktu = waktuWibWarga(
      DateTime.parse(item['dibuat_at_utc'] as String),
    );
    final baru = status == StatusPenanganan.baru.nilaiDatabase;
    final klarifikasiMasuk = item['klarifikasi_masuk_at_utc'] as String?;
    final balasanSiapDitinjau = _modeApi
        ? (item['ada_balasan_belum_ditinjau'] == true &&
              item['menunggu_balasan_warga'] != true)
        : klarifikasiMasuk != null;
    final menungguWarga = _modeApi && item['menunggu_balasan_warga'] == true;
    final fotoAfterPerluTinjau =
        _modeApi && item['foto_after_perlu_verifikasi'] == true;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${item['kode_laporan']}',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                LabelGlow(status),
                if (fotoAfterPerluTinjau)
                  const LabelGlow('Foto After perlu ditinjau'),
                if (balasanSiapDitinjau)
                  const LabelGlow('Klarifikasi masuk'),
                if (menungguWarga && !balasanSiapDitinjau)
                  const LabelGlow('Menunggu balasan Warga'),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  '${item['kecamatan']} · ${item['deskripsi_lokasi']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.bodyMedium,
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${item['nama_kategori']}',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(waktu, style: tema.textTheme.bodySmall),
                  ],
                ),
                if (klarifikasiMasuk != null)
                  Text(
                    'Masuk antrean · ${waktuWibWarga(DateTime.parse(klarifikasiMasuk))}',
                    style: tema.textTheme.bodySmall,
                  ),
                Text(
                  'Verifikasi · ${item['hasil_verifikasi'] ?? 'Belum ada keputusan'}',
                  style: tema.textTheme.bodySmall,
                ),
              ],
            ),
            const Divider(height: 1),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!_modeApi && (_siapJadwal(item) || jadwalBerjalan))
                  FilledButton.icon(
                    onPressed: () => _jadwalkan(item),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      jadwalBerjalan ? 'Lihat jadwal' : 'Jadwalkan Pengangkutan',
                    ),
                  ),
                FilledButton.tonalIcon(
                  onPressed: () => _bukaLaporan(
                    item['id_laporan'] as int,
                    kodeLaporan: item['kode_laporan'] as String?,
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(
                    fotoAfterPerluTinjau
                        ? 'Tinjau Bukti Foto After'
                        : balasanSiapDitinjau
                        ? 'Tinjau Klarifikasi'
                        : baru
                        ? 'Tinjau laporan'
                        : 'Buka Riwayat Keputusan',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}