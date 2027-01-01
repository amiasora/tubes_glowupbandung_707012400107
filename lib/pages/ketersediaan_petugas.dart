import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/petugas_ketersediaan_cubit.dart';
import '../db/database_helper.dart';
import '../models/jadwal_pengangkutan.dart';
import '../models/ketersediaan_petugas.dart';
import '../navigation/app_routes.dart';
import '../services/sesi_akun.dart';
import '../widgets/kerangka_warga.dart';

class HalamanKetersediaanPetugas extends StatefulWidget {
  const HalamanKetersediaanPetugas({
    super.key,
    required this.akun,
    this.databaseHelper,
  });

  final AkunAktif akun;
  final DatabaseHelper? databaseHelper;

  @override
  State<HalamanKetersediaanPetugas> createState() =>
      _HalamanKetersediaanPetugasState();
}

class _HalamanKetersediaanPetugasState
    extends State<HalamanKetersediaanPetugas> {
  late final DatabaseHelper _db =
      widget.databaseHelper ?? DatabaseHelper.instance;

  // State khusus mode API (`GET/PUT /api/petugas/ketersediaan`).
  PetugasKetersediaanCubit? _cubitApiLokal;
  final TextEditingController _catatanApiCtrl = TextEditingController();
  String? _statusApiDipilih;
  String? _galatCatatanApiLokal;
  bool _draftApiTersinkron = false;
  bool _polaApiDisentuh = false;
  HariKetersediaan _hariApiAktif = HariKetersediaan.senin;
  final Map<HariKetersediaan, Set<int>> _polaApiTersimpan = {
    for (final hari in HariKetersediaan.values) hari: <int>{},
  };
  final Map<HariKetersediaan, Set<int>> _polaApiPilihan = {
    for (final hari in HariKetersediaan.values) hari: <int>{},
  };

  HariKetersediaan _hariAktif = HariKetersediaan.senin;
  String _kodePegawai = '';
  final Map<HariKetersediaan, Set<int>> _tersimpan = {
    for (final hari in HariKetersediaan.values) hari: <int>{},
  };
  final Map<HariKetersediaan, Set<int>> _pilihan = {
    for (final hari in HariKetersediaan.values) hari: <int>{},
  };

  bool _memuat = true;
  bool _menyimpan = false;
  String? _galat;
  String? _statusSimpan;
  DateTime? _terakhirDisimpanUtc;

  bool get _modeApi => widget.akun.modeApi;

  PetugasKetersediaanCubit _dapatkanCubitApi() {
    try {
      return context.read<PetugasKetersediaanCubit>();
    } catch (_) {
      return _cubitApiLokal ??= PetugasKetersediaanCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    if (!_modeApi) {
      _muat();
    } else {
      _memuat = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _muatApi();
      });
    }
  }

  @override
  void dispose() {
    _catatanApiCtrl.dispose();
    _cubitApiLokal?.close();
    super.dispose();
  }

  void _sinkronDraftApi(KetersediaanPetugasApi data) {
    _statusApiDipilih = data.statusKetersediaan;
    _catatanApiCtrl.text = data.catatanKetersediaan;
    _galatCatatanApiLokal = null;
    for (final hari in HariKetersediaan.values) {
      final jam = data.polaMingguan[hari] ?? const <int>[];
      _polaApiTersimpan[hari] = Set<int>.of(jam);
      _polaApiPilihan[hari] = Set<int>.of(jam);
    }
    _polaApiDisentuh = false;
    _draftApiTersinkron = true;
  }

  bool _hariApiBerubah(HariKetersediaan hari) {
    final a = _polaApiPilihan[hari]!;
    final b = _polaApiTersimpan[hari]!;
    return a.length != b.length || !a.containsAll(b);
  }

  bool _polaApiBerubah(KetersediaanPetugasApi data) {
    if (!data.mendukungKetersediaanMingguan) return false;
    for (final hari in HariKetersediaan.values) {
      if (_hariApiBerubah(hari)) return true;
    }
    return _polaApiDisentuh && !data.polaMingguanTersimpan;
  }

  Future<void> _muatApi() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    _draftApiTersinkron = false;
    await _dapatkanCubitApi().muat(token: token);
  }

  Future<void> _simpanApi(
    KetersediaanPetugasApi dataSaatIni, {
    bool paksaKirimPola = false,
  }) async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    final statusDipilih =
        (_statusApiDipilih ?? dataSaatIni.statusKetersediaan).trim();
    final catatan = _catatanApiCtrl.text.trim();
    if (catatan.length > 255) {
      setState(() {
        _galatCatatanApiLokal =
            'Catatan ketersediaan maksimal 255 karakter.';
      });
      return;
    }
    setState(() => _galatCatatanApiLokal = null);
    final kirimPola =
        dataSaatIni.mendukungKetersediaanMingguan &&
        (paksaKirimPola || _polaApiBerubah(dataSaatIni));
    final tersimpan = await _dapatkanCubitApi().simpan(
      token: token,
      statusKetersediaan: statusDipilih,
      catatanKetersediaan: catatan,
      ketersediaanMingguan: kirimPola
          ? {
              for (final hari in HariKetersediaan.values)
                hari: _polaApiPilihan[hari]!.toList()..sort(),
            }
          : null,
    );
    if (!mounted || tersimpan == null) return;
    setState(() => _sinkronDraftApi(tersimpan));
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final hasil = await _db.ambilKetersediaanPetugas(widget.akun.id);
      if (!mounted) return;
      for (final hari in HariKetersediaan.values) {
        _tersimpan[hari] = <int>{};
        _pilihan[hari] = <int>{};
      }
      for (final item in hasil.slot) {
        _tersimpan[item.hari]!.add(item.jamMulaiAngka);
        _pilihan[item.hari]!.add(item.jamMulaiAngka);
      }
      setState(() {
        _kodePegawai = hasil.kodePegawai;
        _memuat = false;
      });
    } on GalatJadwal catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = e.pesan;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = 'Ketersediaan belum dapat dimuat. Coba muat ulang.';
      });
    }
  }

  bool _hariBerubah(HariKetersediaan hari) {
    final a = _tersimpan[hari]!;
    final b = _pilihan[hari]!;
    return a.length != b.length || !a.every(b.contains);
  }

  bool get _adaPerubahan => HariKetersediaan.values.any(_hariBerubah);

  int get _totalSlotMingguan =>
      _pilihan.values.fold(0, (jumlah, set) => jumlah + set.length);

  void _ubahSlot(int jamMulai) {
    if (_menyimpan) return;
    setState(() {
      final set = _pilihan[_hariAktif]!;
      if (!set.remove(jamMulai)) {
        set.add(jamMulai);
      }
      _galat = null;
      _statusSimpan = null;
    });
  }

  void _isiJamKerja() {
    if (_menyimpan) return;
    setState(() {
      _pilihan[_hariAktif] = {8, 9, 10, 11, 12, 13, 14, 15, 16};
      _galat = null;
      _statusSimpan = null;
    });
  }

  void _kosongkanHari() {
    if (_menyimpan) return;
    setState(() {
      _pilihan[_hariAktif] = <int>{};
      _galat = null;
      _statusSimpan = null;
    });
  }

  void _batalkanPerubahan() {
    if (_menyimpan) return;
    setState(() {
      for (final hari in HariKetersediaan.values) {
        _pilihan[hari] = Set<int>.of(_tersimpan[hari]!);
      }
      _galat = null;
      _statusSimpan = null;
    });
  }

  Future<void> _simpan() async {
    if (_menyimpan || !identical(SesiAkun.aktif, widget.akun)) return;
    final hariDiubah = [
      for (final hari in HariKetersediaan.values)
        if (_hariBerubah(hari)) hari,
    ];
    final targetSimpan = hariDiubah.isEmpty ? [_hariAktif] : hariDiubah;

    setState(() {
      _menyimpan = true;
      _galat = null;
      _statusSimpan = null;
    });
    try {
      for (final hari in targetSimpan) {
        final daftarJam = _pilihan[hari]!.toList()..sort();
        await _db.simpanKetersediaanHari(
          idPetugas: widget.akun.id,
          hari: hari,
          jamMulaiDaftar: daftarJam,
          kodePegawaiTarget: _kodePegawai.isEmpty ? null : _kodePegawai,
        );
      }
      final hasil = await _db.ambilKetersediaanPetugas(widget.akun.id);
      if (!mounted) return;
      for (final hari in HariKetersediaan.values) {
        _tersimpan[hari] = <int>{};
        _pilihan[hari] = <int>{};
      }
      for (final item in hasil.slot) {
        _tersimpan[item.hari]!.add(item.jamMulaiAngka);
        _pilihan[item.hari]!.add(item.jamMulaiAngka);
      }
      final sekarang = DateTime.now().toUtc();
      final ringkasHari = targetSimpan.map((h) => h.nama).join(', ');
      setState(() {
        _kodePegawai = hasil.kodePegawai;
        _menyimpan = false;
        _terakhirDisimpanUtc = sekarang;
        _statusSimpan =
            'Perubahan ketersediaan ($ringkasHari) berhasil disimpan.';
      });
    } on GalatJadwal catch (e) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galat = e.pesan;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galat = 'Ketersediaan belum tersimpan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      return _buildModeApi(context);
    }

    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final slotHariIni = _pilihan[_hariAktif]!;
    final slotUrut = slotHariIni.toList()..sort();

    return KerangkaPeran(
      peran: PeranAkun.petugas,
      ruteAktif: AppRoutes.ketersediaanPetugas,
      menu: const {'/': 'Dashboard'},
      navigasiAktif: !_menyimpan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: KontenWarga(
              maxLebar: 1040,
              children: [
                JudulHalamanWarga(
                  judul: 'Ketersediaan Saya',
                  deskripsi: _kodePegawai.isEmpty
                      ? 'Atur pola slot per satu jam berdasarkan hari.'
                      : '${widget.akun.nama} · Kode Pegawai $_kodePegawai · '
                            'Pola mingguan per satu jam.',
                ),
                if (_memuat)
                  const PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        LinearProgressIndicator(
                          semanticsLabel: 'Memuat ketersediaan',
                        ),
                        Text('Memuat slot ketersediaan Anda…'),
                      ],
                    ),
                  )
                else if (_galat != null && _kodePegawai.isEmpty)
                  KeadaanGlow(
                    judul: 'Ketersediaan belum tersedia',
                    pesan: _galat!,
                    icon: Icons.error_outline,
                    aksi: OutlinedButton.icon(
                      onPressed: _muat,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Muat ulang'),
                    ),
                  )
                else ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: skema.primaryContainer.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 20,
                            color: skema.primary,
                          ),
                          Expanded(
                            child: Text(
                              'Ketersediaan ini menggunakan pola mingguan '
                              'berdasarkan hari. Perubahan slot tidak '
                              'membatalkan penugasan yang sudah tersimpan.',
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: skema.onPrimaryContainer,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Pola Mingguan (Senin–Minggu)',
                              style: tema.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            LabelGlow(
                              '$_totalSlotMingguan slot / minggu',
                              icon: Icons.event_available_outlined,
                            ),
                          ],
                        ),
                        Text(
                          'Ketuk hari untuk mengubah jam tersedia. Semua rentang tampil utuh per hari.',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onSurfaceVariant,
                          ),
                        ),
                        for (final hari in HariKetersediaan.values)
                          _BarisHariRingkasKetersediaan(
                            hari: hari,
                            ringkasanJam: KetersediaanPetugasApi.ringkasRentangJam(
                              _pilihan[hari]!,
                            ),
                            jumlahSlot: _pilihan[hari]!.length,
                            aktif: hari == _hariAktif,
                            berubah: _hariBerubah(hari),
                            onTap: () => setState(() => _hariAktif = hari),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    'Slot ${_hariAktif.nama}',
                                    style: tema.textTheme.titleLarge,
                                  ),
                                ),
                                Text(
                                  slotHariIni.isEmpty
                                      ? 'Belum ada slot dipilih untuk hari ${_hariAktif.nama}.'
                                      : '${slotHariIni.length} slot dipilih (${slotUrut.map(SlotKetersediaan.labelRentang).take(3).join(', ')}${slotUrut.length > 3 ? ', …' : ''}).',
                                  style: tema.textTheme.bodySmall?.copyWith(
                                    color: skema.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton(
                                  onPressed: _menyimpan ? null : _isiJamKerja,
                                  child: const Text('08.00–17.00'),
                                ),
                                TextButton(
                                  onPressed:
                                      _menyimpan || slotHariIni.isEmpty
                                      ? null
                                      : _kosongkanHari,
                                  child: const Text('Kosongkan'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        KisiGlow(
                          lebarMinimum: 144,
                          kolomMaksimal: 4,
                          jarak: 10,
                          children: [
                            for (final jam
                                in SlotKetersediaan.daftarJamOperasional)
                              _KartuSlotJam(
                                jamMulai: jam,
                                dipilih: slotHariIni.contains(jam),
                                aktif: !_menyimpan,
                                onTap: () => _ubahSlot(jam),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
          if (!_memuat && _kodePegawai.isNotEmpty) _barSimpan(context),
        ],
      ),
    );
  }

  Widget _barSimpan(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final (ikon, teks, warna) = _menyimpan
        ? (
            Icons.cloud_upload_outlined,
            'Menyimpan ketersediaan…',
            skema.onSurface,
          )
        : _galat != null
        ? (Icons.error_outline, _galat!, skema.error)
        : _adaPerubahan
        ? (
            Icons.edit_calendar_outlined,
            'Ada perubahan ketersediaan yang belum disimpan.',
            tema.brightness == Brightness.dark
                ? const Color(0xFFFFB48A)
                : const Color(0xFFC2440A),
          )
        : _statusSimpan != null
        ? (
            Icons.check_circle,
            '$_statusSimpan'
                '${_terakhirDisimpanUtc == null ? '' : ' (${waktuWibWarga(_terakhirDisimpanUtc!)})'}',
            skema.primary,
          )
        : (
            Icons.check_circle_outline,
            'Semua slot ketersediaan sudah tersimpan.',
            skema.onSurfaceVariant,
          );

    return Material(
      color: skema.surface,
      elevation: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: skema.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: LayoutBuilder(
                  builder: (context, batas) {
                    final status = Semantics(
                      liveRegion: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Icon(ikon, size: 20, color: warna),
                          Expanded(
                            child: Text(
                              teks,
                              style: tema.textTheme.bodyMedium?.copyWith(
                                color: warna,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                    final aksi = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_adaPerubahan)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(110, 48),
                            ),
                            onPressed: _menyimpan ? null : _batalkanPerubahan,
                            child: const Text('Batal'),
                          ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(185, 48),
                            backgroundColor: skema.primary,
                            foregroundColor: skema.onPrimary,
                            iconColor: skema.onPrimary,
                          ),
                          onPressed: _menyimpan ? null : _simpan,
                          icon: _menyimpan
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            _menyimpan ? 'Menyimpan…' : 'Simpan Ketersediaan',
                          ),
                        ),
                      ],
                    );
                    if (batas.maxWidth >= 660) {
                      return Row(
                        spacing: 16,
                        children: [Expanded(child: status), aksi],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [status, aksi],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeApi(BuildContext context) {
    final cubit = _dapatkanCubitApi();
    return BlocConsumer<PetugasKetersediaanCubit, PetugasKetersediaanState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          (!sebelum.sesiDitolak && sesudah.sesiDitolak) ||
          (sesudah.data != null &&
              (!_draftApiTersinkron ||
                  (sebelum.memuat && !sesudah.memuat))) ||
          (sesudah.pesanSukses != null &&
              sebelum.pesanSukses != sesudah.pesanSukses),
      listener: (context, state) {
        if (state.sesiDitolak) {
          tanganiSesiBerakhir(
            context,
            pesan: state.pesanErrorMuat ?? state.pesanErrorSimpan,
          );
          return;
        }
        if (state.data != null && !_draftApiTersinkron) {
          setState(() => _sinkronDraftApi(state.data!));
        }
        if (state.pesanSukses case final sukses?) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(sukses)));
        }
      },
      builder: (context, state) {
        final tema = Theme.of(context);
        final skema = tema.colorScheme;
        final data = state.data;
        final statusDipilih =
            _statusApiDipilih ?? data?.statusKetersediaan ?? '';
        final pilihan = data == null
            ? const <PilihanStatusKetersediaanApi>[]
            : (data.pilihanStatus.isNotEmpty
                  ? data.pilihanStatus
                  : <PilihanStatusKetersediaanApi>[
                      PilihanStatusKetersediaanApi(
                        kode: data.statusKetersediaan,
                        label: data.labelStatusAktif,
                      ),
                    ]);
        final galatStatus = state.errorField('status_ketersediaan');
        final galatCatatan =
            _galatCatatanApiLokal ?? state.errorField('catatan_ketersediaan');

        return KerangkaPeran(
          peran: PeranAkun.petugas,
          ruteAktif: AppRoutes.ketersediaanPetugas,
          menu: const {'/': 'Dashboard'},
          navigasiAktif: !state.menyimpan,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: KontenWarga(
                  maxLebar: 1040,
                  children: [
              JudulHalamanWarga(
                judul: 'Ketersediaan Saya',
                deskripsi: data == null
                    ? '${widget.akun.nama} · Status kesiapan operasional pada server.'
                    : '${data.nama}${data.kodePegawai == null ? '' : ' · ${data.kodePegawai}'} · ${data.labelPeranTampil}',
                aksi: OutlinedButton.icon(
                  key: const ValueKey('muat-ulang-ketersediaan-api'),
                  onPressed: state.memuat || state.menyimpan ? null : _muatApi,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Muat ulang'),
                ),
              ),
              if (state.memuat && data == null)
                const PanelGlow(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      LinearProgressIndicator(
                        semanticsLabel: 'Memuat ketersediaan Petugas',
                      ),
                      Text('Memuat profil dan status ketersediaan Anda…'),
                    ],
                  ),
                )
              else if (state.profilTidakDitemukan)
                KeadaanGlow(
                  judul: 'Profil Petugas belum tersedia',
                  pesan:
                      state.pesanErrorMuat ??
                      'Profil Petugas Anda belum terdaftar di server. Hubungi Admin untuk melengkapi profil operasional Anda.',
                  icon: Icons.person_off_outlined,
                  aksi: OutlinedButton.icon(
                    onPressed: state.memuat ? null : _muatApi,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Muat ulang'),
                  ),
                )
              else if (state.pesanErrorMuat != null && data == null)
                KeadaanGlow(
                  judul: state.aksesDitolak
                      ? 'Akses ketersediaan ditolak'
                      : 'Ketersediaan belum dapat dimuat',
                  pesan: state.pesanErrorMuat!,
                  icon: state.aksesDitolak
                      ? Icons.lock_outline
                      : Icons.error_outline,
                  aksi: OutlinedButton.icon(
                    onPressed: state.memuat ? null : _muatApi,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Coba lagi'),
                  ),
                )
              else if (data != null) ...[
                if (state.memuat)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  ),
                PanelGlow(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            data.nama,
                            style: tema.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          LabelGlow(
                            data.labelStatusAktif,
                            icon: data.statusKetersediaan.toLowerCase() ==
                                    'tersedia'
                                ? Icons.check_circle_outline
                                : Icons.pause_circle_outline,
                          ),
                          LabelGlow(
                            data.labelPeranTampil,
                            icon: Icons.badge_outlined,
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          if (data.email != null && data.email!.isNotEmpty)
                            Text(
                              data.email!,
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: skema.onSurfaceVariant,
                              ),
                            ),
                          if (data.kodePegawai != null &&
                              data.kodePegawai!.isNotEmpty)
                            Text(
                              'Kode Pegawai: ${data.kodePegawai}',
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: skema.onSurfaceVariant,
                              ),
                            ),
                          Text(
                            'Penugasan aktif: ${data.jumlahPenugasanAktif}',
                            key: const ValueKey('jumlah-penugasan-aktif-api'),
                            style: tema.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: skema.primary,
                            ),
                          ),
                        ],
                      ),
                      if (data.diperbaruiAtUtc case final t?)
                        Text(
                          'Terakhir diperbarui: ${waktuWibWarga(t)}',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onSurfaceVariant,
                          ),
                        ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: skema.primaryContainer.withValues(alpha: .5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 10,
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 18,
                                color: skema.primary,
                              ),
                              Expanded(
                                child: Text(
                                  data.jumlahPenugasanAktif > 0
                                      ? 'Anda memiliki ${data.jumlahPenugasanAktif} penugasan aktif. Mengubah status ketersediaan akan memperbarui status kandidat pada penjadwalan Admin berikutnya tanpa membatalkan jadwal yang sudah ada.'
                                      : 'Status ketersediaan Anda langsung terlihat oleh Admin saat memilih kandidat tim penjadwalan.',
                                  style: tema.textTheme.bodySmall?.copyWith(
                                    color: skema.onPrimaryContainer,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (data.mendukungKetersediaanMingguan) ...[
                  PanelGlow(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Pola Mingguan (Senin–Minggu)',
                              style: tema.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (data.belumPernahIsiPolaMingguan)
                              const LabelGlow(
                                'Belum pernah diisi',
                                key: ValueKey('status-pola-belum-diisi-api'),
                                icon: Icons.schedule_outlined,
                              )
                            else if (data.sengajaTanpaJamAktif)
                              const LabelGlow(
                                'Tersimpan tanpa jam aktif (0 jam)',
                                key: ValueKey(
                                  'status-pola-kosong-tersimpan-api',
                                ),
                                icon: Icons.event_busy_outlined,
                              )
                            else
                              LabelGlow(
                                '${_polaApiPilihan.values.fold<int>(0, (t, s) => t + s.length)} jam/minggu · ${data.zonaWaktu}',
                                key: const ValueKey('status-pola-tersimpan-api'),
                                icon: Icons.event_available_outlined,
                              ),
                          ],
                        ),
                        if (data.belumPernahIsiPolaMingguan)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: skema.secondaryContainer.withValues(
                                alpha: 0.45,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 6,
                                children: [
                                  Text(
                                    'Anda belum pernah menyimpan pola ketersediaan mingguan. '
                                    'Pilih hari dan jam kerja rutin Anda di bawah untuk menyimpan pola pertama, '
                                    'atau simpan tanpa jam aktif jika belum tersedia rutin.',
                                    style: tema.textTheme.bodySmall?.copyWith(
                                      color: skema.onSecondaryContainer,
                                      height: 1.35,
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      key: const ValueKey(
                                        'simpan-tanpa-jam-aktif-api',
                                      ),
                                      onPressed: state.menyimpan
                                          ? null
                                          : () {
                                              setState(() {
                                                for (final h
                                                    in HariKetersediaan
                                                        .values) {
                                                  _polaApiPilihan[h] = <int>{};
                                                }
                                                _polaApiDisentuh = true;
                                              });
                                              _simpanApi(
                                                data,
                                                paksaKirimPola: true,
                                              );
                                            },
                                      icon: const Icon(
                                        Icons.event_busy_outlined,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Simpan tanpa jam aktif',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (data.sengajaTanpaJamAktif)
                          Text(
                            'Pola mingguan tersimpan tanpa jam aktif (0 jam/minggu). '
                            'Ketuk hari di bawah untuk mulai menambahkan jam tersedia.',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          )
                        else
                          Text(
                            statusDipilih != 'tersedia'
                                ? 'Pola jam Anda tetap tersimpan selama berstatus ${pilihan.firstWhere((o) => o.kode == statusDipilih, orElse: () => PilihanStatusKetersediaanApi(kode: statusDipilih, label: data.labelStatusAktif)).label} dan akan langsung berlaku lagi saat kembali Tersedia.'
                                : 'Ketuk hari untuk mengatur jam kerja yang berbeda per hari (${data.zonaWaktu}).',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          ),
                        for (final hari in HariKetersediaan.values)
                          _BarisHariRingkasKetersediaan(
                            hari: hari,
                            ringkasanJam:
                                KetersediaanPetugasApi.ringkasRentangJam(
                                  _polaApiPilihan[hari]!,
                                ),
                            jumlahSlot: _polaApiPilihan[hari]!.length,
                            aktif: hari == _hariApiAktif,
                            berubah: _hariApiBerubah(hari),
                            onTap: () => setState(() => _hariApiAktif = hari),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  PanelGlow(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Atur Jam · ${_hariApiAktif.nama}',
                              style: tema.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              _polaApiPilihan[_hariApiAktif]!.isEmpty
                                  ? 'Libur'
                                  : '${KetersediaanPetugasApi.ringkasRentangJam(_polaApiPilihan[_hariApiAktif]!)} WIB',
                              style: tema.textTheme.labelLarge?.copyWith(
                                color: skema.primary,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              key: const ValueKey('preset-pagi-api'),
                              label: const Text('Pagi 08–12'),
                              onPressed: state.menyimpan
                                  ? null
                                  : () => setState(() {
                                        _polaApiPilihan[_hariApiAktif] = {
                                          8,
                                          9,
                                          10,
                                          11,
                                        };
                                        _polaApiDisentuh = true;
                                      }),
                            ),
                            ActionChip(
                              key: const ValueKey('preset-siang-api'),
                              label: const Text('Siang 12–17'),
                              onPressed: state.menyimpan
                                  ? null
                                  : () => setState(() {
                                        _polaApiPilihan[_hariApiAktif] = {
                                          12,
                                          13,
                                          14,
                                          15,
                                          16,
                                        };
                                        _polaApiDisentuh = true;
                                      }),
                            ),
                            ActionChip(
                              key: const ValueKey('preset-penuh-api'),
                              label: const Text('Penuh 08–16'),
                              onPressed: state.menyimpan
                                  ? null
                                  : () => setState(() {
                                        _polaApiPilihan[_hariApiAktif] = {
                                          8,
                                          9,
                                          10,
                                          11,
                                          12,
                                          13,
                                          14,
                                          15,
                                        };
                                        _polaApiDisentuh = true;
                                      }),
                            ),
                            ActionChip(
                              key: const ValueKey('preset-liburkan-api'),
                              label: const Text('Liburkan'),
                              onPressed: state.menyimpan
                                  ? null
                                  : () => setState(() {
                                        _polaApiPilihan[_hariApiAktif] = <int>{};
                                        _polaApiDisentuh = true;
                                      }),
                            ),
                          ],
                        ),
                        KisiGlow(
                          lebarMinimum: 132,
                          kolomMaksimal: 4,
                          jarak: 8,
                          children: [
                            for (final jam
                                in SlotKetersediaan.daftarJamOperasional)
                              _KartuSlotJam(
                                jamMulai: jam,
                                dipilih: _polaApiPilihan[_hariApiAktif]!
                                    .contains(jam),
                                aktif: !state.menyimpan,
                                onTap: () => setState(() {
                                  final s = _polaApiPilihan[_hariApiAktif]!;
                                  if (!s.remove(jam)) s.add(jam);
                                  _polaApiDisentuh = true;
                                }),
                              ),
                          ],
                        ),
                        if (state.errorField('ketersediaan_mingguan')
                            case final galatPola?)
                          Text(
                            galatPola,
                            key: const ValueKey(
                              'galat-ketersediaan-mingguan-api',
                            ),
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                PanelGlow(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text(
                        data.mendukungPolaMingguan
                            ? 'Pengaturan Pendukung (Status & Pengecualian)'
                            : 'Perbarui Status Ketersediaan',
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final opsi in pilihan)
                            _KartuPilihanStatusApi(
                              opsi: opsi,
                              dipilih: opsi.kode == statusDipilih,
                              aktif: !state.menyimpan,
                              onTap: () {
                                setState(() {
                                  _statusApiDipilih = opsi.kode;
                                });
                                cubit.hapusErrorField('status_ketersediaan');
                              },
                            ),
                        ],
                      ),
                      if (galatStatus != null)
                        Text(
                          galatStatus,
                          key: const ValueKey('galat-status-ketersediaan-api'),
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      TextField(
                        key: const ValueKey('input-catatan-ketersediaan-api'),
                        controller: _catatanApiCtrl,
                        enabled: !state.menyimpan,
                        maxLines: 3,
                        maxLength: 255,
                        onChanged: (_) {
                          if (_galatCatatanApiLokal != null) {
                            setState(() => _galatCatatanApiLokal = null);
                          }
                          cubit.hapusErrorField('catatan_ketersediaan');
                        },
                        decoration: InputDecoration(
                          labelText: 'Catatan ketersediaan (opsional)',
                          hintText:
                              'Contoh: Sedang cuti tahunan, izin keluarga, atau siap piket pagi.',
                          errorText: galatCatatan,
                          alignLabelWithHint: true,
                        ),
                      ),
                      if (state.pesanErrorSimpan != null &&
                          galatStatus == null &&
                          galatCatatan == null)
                        DecoratedBox(
                          key: const ValueKey('galat-simpan-ketersediaan-api'),
                          decoration: BoxDecoration(
                            color: skema.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  size: 18,
                                  color: skema.error,
                                ),
                                Expanded(
                                  child: Text(
                                    state.pesanErrorSimpan!,
                                    style: tema.textTheme.bodySmall?.copyWith(
                                      color: skema.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (state.pesanSukses case final sukses?)
                        DecoratedBox(
                          key: const ValueKey('sukses-simpan-ketersediaan-api'),
                          decoration: BoxDecoration(
                            color: tema.brightness == Brightness.dark
                                ? const Color(0xFF17362A)
                                : const Color(0xFFE4F6EC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: tema.brightness == Brightness.dark
                                  ? const Color(0xFF8CE0B5)
                                  : const Color(0xFF0E684B),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: tema.brightness == Brightness.dark
                                      ? const Color(0xFF8CE0B5)
                                      : const Color(0xFF0E684B),
                                ),
                                Expanded(
                                  child: Text(
                                    sukses,
                                    style: tema.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
              ),
              if (data != null)
                Material(
                  color: skema.surface,
                  elevation: 8,
                  shadowColor: Colors.black.withValues(alpha: 0.14),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: skema.outlineVariant),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1040),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Text(
                              data.mendukungKetersediaanMingguan
                                  ? 'Status: ${pilihan.firstWhere((o) => o.kode == statusDipilih, orElse: () => PilihanStatusKetersediaanApi(kode: statusDipilih, label: data.labelStatusAktif)).label} · '
                                        '${data.belumPernahIsiPolaMingguan && !_polaApiBerubah(data) ? 'Pola belum diisi' : '${_polaApiPilihan.values.fold<int>(0, (t, s) => t + s.length)} slot/minggu'}'
                                  : 'Status terpilih: ${pilihan.firstWhere((o) => o.kode == statusDipilih, orElse: () => PilihanStatusKetersediaanApi(kode: statusDipilih, label: data.labelStatusAktif)).label}',
                              style: tema.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: skema.onSurfaceVariant,
                              ),
                            ),
                            FilledButton.icon(
                              key: const ValueKey('simpan-ketersediaan-api'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(190, 48),
                              ),
                              onPressed: state.menyimpan
                                  ? null
                                  : () => _simpanApi(data),
                              icon: state.menyimpan
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.save_outlined),
                              label: Text(
                                state.menyimpan
                                    ? 'Menyimpan…'
                                    : 'Simpan Ketersediaan',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _KartuPilihanStatusApi extends StatelessWidget {
  const _KartuPilihanStatusApi({
    required this.opsi,
    required this.dipilih,
    required this.aktif,
    required this.onTap,
  });

  final PilihanStatusKetersediaanApi opsi;
  final bool dipilih;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Semantics(
      button: true,
      selected: dipilih,
      child: Material(
        key: ValueKey('pilihan-status-${opsi.kode}'),
        color: dipilih ? skema.primaryContainer : skema.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: dipilih ? skema.primary : skema.outlineVariant,
            width: dipilih ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: aktif ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 150, minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(
                    dipilih
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: dipilih ? skema.primary : skema.onSurfaceVariant,
                  ),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          opsi.label,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            fontWeight: dipilih
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: dipilih
                                ? skema.onPrimaryContainer
                                : skema.onSurface,
                          ),
                        ),
                        if (opsi.deskripsi != null &&
                            opsi.deskripsi!.trim().isNotEmpty)
                          Text(
                            opsi.deskripsi!.trim(),
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarisHariRingkasKetersediaan extends StatelessWidget {
  const _BarisHariRingkasKetersediaan({
    required this.hari,
    required this.ringkasanJam,
    required this.jumlahSlot,
    required this.aktif,
    required this.berubah,
    required this.onTap,
  });

  final HariKetersediaan hari;
  final String ringkasanJam;
  final int jumlahSlot;
  final bool aktif;
  final bool berubah;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Semantics(
      button: true,
      selected: aktif,
      label:
          '${hari.nama}, $ringkasanJam, $jumlahSlot jam${berubah ? ', belum disimpan' : ''}',
      child: Material(
        color: aktif ? skema.primaryContainer : skema.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(
            color: aktif ? skema.primary : skema.outlineVariant,
            width: aktif ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 10,
              children: [
                SizedBox(
                  width: 82,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          hari.nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: aktif
                                ? skema.onPrimaryContainer
                                : skema.onSurface,
                          ),
                        ),
                      ),
                      if (berubah)
                        const Icon(
                          Icons.circle,
                          size: 7,
                          color: Color(0xFFFD691F),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Text(
                    jumlahSlot == 0 ? 'Libur' : '$ringkasanJam WIB',
                    softWrap: true,
                    style: tema.textTheme.bodySmall?.copyWith(
                      height: 1.3,
                      fontWeight: jumlahSlot == 0
                          ? FontWeight.w500
                          : FontWeight.w700,
                      color: aktif
                          ? skema.onPrimaryContainer
                          : (jumlahSlot == 0
                                ? skema.onSurfaceVariant
                                : skema.onSurface),
                    ),
                  ),
                ),
                Text(
                  jumlahSlot == 0 ? '0 jam' : '$jumlahSlot jam',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: aktif ? skema.primary : skema.onSurfaceVariant,
                  ),
                ),
                Icon(
                  aktif ? Icons.edit_rounded : Icons.chevron_right,
                  size: 17,
                  color: aktif ? skema.primary : skema.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KartuSlotJam extends StatelessWidget {
  const _KartuSlotJam({
    required this.jamMulai,
    required this.dipilih,
    required this.aktif,
    required this.onTap,
  });

  final int jamMulai;
  final bool dipilih;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final rentang = SlotKetersediaan.labelRentang(jamMulai);
    return Semantics(
      button: true,
      selected: dipilih,
      label: 'Slot $rentang, ${dipilih ? 'dipilih' : 'tidak dipilih'}',
      child: Material(
        color: dipilih ? skema.primaryContainer : skema.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: dipilih ? skema.primary : skema.outlineVariant,
            width: dipilih ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: aktif ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    dipilih
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: dipilih ? skema.primary : skema.onSurfaceVariant,
                  ),
                  Expanded(
                    child: Text(
                      rentang,
                      style: TextStyle(
                        fontWeight: dipilih ? FontWeight.w800 : FontWeight.w600,
                        color: dipilih
                            ? skema.onPrimaryContainer
                            : skema.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
