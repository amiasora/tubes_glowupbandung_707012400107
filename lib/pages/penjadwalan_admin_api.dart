import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../cubit/admin_jadwal_cubit.dart';
import '../cubit/admin_laporan_cubit.dart';
import '../models/jadwal_admin_api.dart';
import '../models/ketersediaan_petugas.dart';
import '../services/gub_api_service.dart';
import '../services/sesi_akun.dart';
import '../theme/app_theme.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/panel_bukti_after_api.dart';
import 'pilih_lokasi_laporan.dart';

const _menuAdmin = <String, String>{
  '/': 'Dashboard',
  '/admin/laporan': 'Laporan Masuk',
  '/admin/jadwal': 'Penjadwalan',
};

/// Halaman pembuatan jadwal penanganan Admin melalui API Tahap 6A.
class HalamanBuatJadwalAdminApi extends StatefulWidget {
  const HalamanBuatJadwalAdminApi({
    super.key,
    required this.akun,
    required this.detailLaporan,
    this.tanggalAwalWib,
    this.mulaiAwalWib,
    this.selesaiAwalWib,
    this.sekarangUtc,
  });

  final AkunAktif akun;
  final DetailLaporanApi detailLaporan;
  final DateTime? tanggalAwalWib;
  final TimeOfDay? mulaiAwalWib;
  final TimeOfDay? selesaiAwalWib;
  final DateTime Function()? sekarangUtc;

  @override
  State<HalamanBuatJadwalAdminApi> createState() =>
      _HalamanBuatJadwalAdminApiState();
}

class _HalamanBuatJadwalAdminApiState extends State<HalamanBuatJadwalAdminApi> {
  final _catatanCtrl = TextEditingController();
  final Set<int> _anggotaTerpilih = <int>{};
  int? _koordinatorId;
  List<PetugasKandidatApi> _anggotaPerluDiganti = const <PetugasKandidatApi>[];
  String _filterKandidat = 'semua'; // semua | tersedia | tidakTersedia
  DateTime? _tanggalWib;
  TimeOfDay? _mulaiWib;
  TimeOfDay? _selesaiWib;
  String? _galatWaktuLokal;
  String? _galatTimLokal;
  String? _galatKoordinatorLokal;
  String? _galatCatatanLokal;
  String? _galatLokal;
  late DetailLaporanApi _detailAktif = widget.detailLaporan;
  JadwalAdminApi? _jadwalTersimpan;
  AdminJadwalCubit? _jadwalCubitLokal;
  AdminLaporanCubit? _laporanCubitLokal;

  AdminJadwalCubit _dapatkanJadwalCubit() {
    try {
      return context.read<AdminJadwalCubit>();
    } catch (_) {
      return _jadwalCubitLokal ??= AdminJadwalCubit();
    }
  }

  AdminLaporanCubit _dapatkanLaporanCubit() {
    try {
      return context.read<AdminLaporanCubit>();
    } catch (_) {
      return _laporanCubitLokal ??= AdminLaporanCubit();
    }
  }

  DateTime _sekarangUtc() =>
      (widget.sekarangUtc ?? () => DateTime.now().toUtc())();

  @override
  void initState() {
    super.initState();
    _tanggalWib = widget.tanggalAwalWib;
    _mulaiWib = widget.mulaiAwalWib;
    _selesaiWib = widget.selesaiAwalWib;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dapatkanJadwalCubit().bersihkanStatusSimpan();
      if (_rentangValid) {
        _muatKandidatUntukSlot();
      } else {
        _dapatkanJadwalCubit().kosongkanKandidat();
      }
    });
  }

  @override
  void dispose() {
    _catatanCtrl.dispose();
    _jadwalCubitLokal?.close();
    _laporanCubitLokal?.close();
    super.dispose();
  }

  DateTime? get _mulaiUtc => (_tanggalWib != null && _mulaiWib != null)
      ? KonversiWaktuJadwal.wibKeUtc(_tanggalWib!, _mulaiWib!)
      : null;

  DateTime? get _selesaiUtc => (_tanggalWib != null && _selesaiWib != null)
      ? KonversiWaktuJadwal.wibKeUtc(_tanggalWib!, _selesaiWib!)
      : null;

  bool get _rentangValid {
    final m = _mulaiUtc;
    final s = _selesaiUtc;
    return m != null && s != null && s.isAfter(m);
  }

  bool get _rentangTerbalik {
    final m = _mulaiWib;
    final s = _selesaiWib;
    if (m == null || s == null) return false;
    return (s.hour * 60 + s.minute) <= (m.hour * 60 + m.minute);
  }

  bool get _mulaiSudahLewat {
    final m = _mulaiUtc;
    if (m == null) return false;
    return !m.isAfter(_sekarangUtc());
  }

  void _bersihkanGalatLokal() {
    _galatWaktuLokal = null;
    _galatTimLokal = null;
    _galatKoordinatorLokal = null;
    _galatCatatanLokal = null;
    _galatLokal = null;
  }

  List<TimeOfDay> _daftarJam(bool untukMulai) {
    final daftar = <TimeOfDay>[
      for (final jam in SlotKetersediaan.daftarJamOperasional)
        TimeOfDay(hour: untukMulai ? jam : jam + 1, minute: 0),
    ];
    final aktif = untukMulai ? _mulaiWib : _selesaiWib;
    if (aktif != null && !daftar.contains(aktif)) {
      daftar.add(aktif);
      daftar.sort(
        (a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
      );
    }
    return daftar;
  }

  Future<void> _muatKandidatUntukSlot() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    final cubit = _dapatkanJadwalCubit();
    if (!_rentangValid) {
      cubit.kosongkanKandidat();
      return;
    }
    final mulaiTargetUtc = _mulaiUtc!.toUtc();
    final selesaiTargetUtc = _selesaiUtc!.toUtc();
    final terpilihSebelum = Set<int>.of(_anggotaTerpilih);
    await cubit.muatKandidatPetugas(
      token: token,
      mulaiUtc: mulaiTargetUtc,
      selesaiUtc: selesaiTargetUtc,
    );
    if (!mounted ||
        cubit.state.memuatKandidat ||
        cubit.state.slotKandidatMulaiUtc != mulaiTargetUtc ||
        cubit.state.slotKandidatSelesaiUtc != selesaiTargetUtc) {
      return;
    }
    final dapatDipilihIds = {
      for (final p in cubit.state.kandidat)
        if (p.dapatDipilih) p.userId,
    };
    final perluDiganti = <PetugasKandidatApi>[
      for (final p in cubit.state.kandidat)
        if (terpilihSebelum.contains(p.userId) && !p.dapatDipilih) p,
    ];
    setState(() {
      _anggotaPerluDiganti = List<PetugasKandidatApi>.unmodifiable(
        perluDiganti,
      );
      _anggotaTerpilih.removeWhere((id) => !dapatDipilihIds.contains(id));
      if (_koordinatorId != null &&
          !_anggotaTerpilih.contains(_koordinatorId)) {
        _koordinatorId = null;
      }
    });
  }

  Future<void> _pilihTanggal() async {
    final hariIni = KonversiWaktuJadwal.hariIniWib(_sekarangUtc());
    final terpilih = _tanggalWib;
    final hasil = await showDatePicker(
      context: context,
      initialDate: terpilih == null || terpilih.isBefore(hariIni)
          ? hariIni
          : terpilih,
      currentDate: hariIni,
      firstDate: hariIni,
      lastDate: DateTime(hariIni.year + 2, 12, 31),
      helpText: 'Tanggal pengangkutan (WIB)',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || hasil == null) return;
    setState(() {
      _tanggalWib = DateTime(hasil.year, hasil.month, hasil.day);
      _bersihkanGalatLokal();
    });
    _dapatkanJadwalCubit().bersihkanStatusSimpan();
    await _muatKandidatUntukSlot();
  }

  Future<void> _ubahJam(bool mulai, TimeOfDay? nilai) async {
    if (nilai == null) return;
    setState(() {
      if (mulai) {
        _mulaiWib = nilai;
      } else {
        _selesaiWib = nilai;
      }
      _bersihkanGalatLokal();
    });
    _dapatkanJadwalCubit().bersihkanStatusSimpan();
    await _muatKandidatUntukSlot();
  }

  Future<void> _simpan() async {
    final jadwalCubit = _dapatkanJadwalCubit();
    if (jadwalCubit.state.menyimpanJadwal || jadwalCubit.state.memuatKandidat) {
      return;
    }
    final token = widget.akun.token;
    final kode = _detailAktif.laporan.kodeLaporan;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    if (kode == null || kode.isEmpty) return;

    String? galatWaktu;
    String? galatTim;
    String? galatKoordinator;
    String? galatCatatan;

    if (!_rentangValid) {
      galatWaktu =
          'Pilih tanggal, jam mulai, dan jam selesai (WIB) yang valid.';
    } else if (!_mulaiUtc!.isAfter(_sekarangUtc())) {
      // Validasi ulang saat Admin menekan Simpan (termasuk jika form sudah lama terbuka).
      galatWaktu =
          'Waktu mulai sudah lewat. Pilih tanggal atau jam mulai mendatang (WIB).';
    }

    // Pastikan hasil kandidat cocok dengan slot waktu yang sedang dipilih.
    final slotCocok =
        jadwalCubit.state.slotKandidatMulaiUtc == _mulaiUtc?.toUtc() &&
        jadwalCubit.state.slotKandidatSelesaiUtc == _selesaiUtc?.toUtc();
    if (galatWaktu == null && !slotCocok) {
      setState(() {
        _bersihkanGalatLokal();
        _galatTimLokal =
            'Ketersediaan petugas sedang diperiksa ulang untuk slot ini.';
      });
      await _muatKandidatUntukSlot();
      return;
    }

    final kandidatSaatIni = slotCocok
        ? jadwalCubit.state.kandidat
        : const <PetugasKandidatApi>[];
    final anggotaObj = kandidatSaatIni
        .where((p) => _anggotaTerpilih.contains(p.userId))
        .toList(growable: false);
    final jumlahDriver = anggotaObj.where((p) => p.adalahDriver).length;
    final jumlahAngkut = anggotaObj.where((p) => p.adalahPetugasAngkut).length;
    final adaTidakLayak = anggotaObj.any((p) => !p.dapatDipilih);

    if (_anggotaTerpilih.isEmpty) {
      galatTim =
          'Pilih tim sesuai syarat: tepat 1 Driver dan minimal 1 Petugas Angkut.';
    } else if (adaTidakLayak) {
      galatTim =
          'Ada anggota terpilih yang perannya belum tercatat atau tidak tersedia pada slot ini.';
    } else if (jumlahDriver == 0) {
      galatTim =
          'Tim wajib memiliki tepat 1 Driver (saat ini belum ada Driver terpilih).';
    } else if (jumlahDriver > 1) {
      galatTim =
          'Tim hanya boleh memiliki tepat 1 Driver (saat ini terpilih $jumlahDriver Driver).';
    } else if (jumlahAngkut < 1) {
      galatTim = 'Tim wajib memiliki minimal 1 Petugas Angkut.';
    }

    final koordinator = _koordinatorId;
    if (koordinator == null || !_anggotaTerpilih.contains(koordinator)) {
      galatKoordinator =
          'Tetapkan tepat satu Koordinator dari anggota tim yang terpilih.';
    }
    if (_catatanCtrl.text.trim().runes.length > 2000) {
      galatCatatan = 'Catatan maksimal 2.000 karakter.';
    }

    if (galatWaktu != null ||
        galatTim != null ||
        galatKoordinator != null ||
        galatCatatan != null) {
      setState(() {
        _galatWaktuLokal = galatWaktu;
        _galatTimLokal = galatTim;
        _galatKoordinatorLokal = galatKoordinator;
        _galatCatatanLokal = galatCatatan;
        _galatLokal = null;
      });
      return;
    }

    setState(_bersihkanGalatLokal);
    final urutanAnggota = <int>[
      for (final p in jadwalCubit.state.kandidat)
        if (_anggotaTerpilih.contains(p.userId)) p.userId,
    ];
    for (final id in _anggotaTerpilih) {
      if (!urutanAnggota.contains(id)) urutanAnggota.add(id);
    }

    final tersimpan = await jadwalCubit.simpanJadwal(
      token: token,
      kodeLaporan: kode,
      versi: _detailAktif.versi,
      mulaiUtc: _mulaiUtc!,
      selesaiUtc: _selesaiUtc!,
      koordinatorUserId: koordinator!,
      anggotaUserIds: urutanAnggota,
      catatan: _catatanCtrl.text,
    );
    if (!mounted) return;

    if (tersimpan != null) {
      final laporanCubit = _dapatkanLaporanCubit();
      await laporanCubit.muatDetail(token: token, kodeLaporan: kode);
      await jadwalCubit.muatDaftarJadwal(token: token);
      if (!mounted) return;
      setState(() {
        _jadwalTersimpan = tersimpan;
        if (laporanCubit.state.detail != null &&
            laporanCubit.state.detail!.laporan.kodeLaporan == kode) {
          _detailAktif = laporanCubit.state.detail!;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Jadwal #${tersimpan.id} tersimpan · ${_detailAktif.laporan.statusPenanganan.nilaiDatabase}',
          ),
        ),
      );
      return;
    }

    // Penanganan 409 Conflict: muat ulang data terkait tanpa kirim ulang otomatis.
    final conflict = jadwalCubit.state.conflictCodeSimpan?.toLowerCase();
    if (conflict == 'stale_version' ||
        conflict == 'invalid_laporan_status' ||
        conflict == 'active_schedule_exists') {
      final laporanCubit = _dapatkanLaporanCubit();
      await laporanCubit.muatDetail(token: token, kodeLaporan: kode);
      if (mounted &&
          laporanCubit.state.detail != null &&
          laporanCubit.state.detail!.laporan.kodeLaporan == kode) {
        setState(() {
          _detailAktif = laporanCubit.state.detail!;
        });
      }
    } else if (conflict == 'petugas_unavailable' ||
        conflict == 'petugas_schedule_conflict') {
      await _muatKandidatUntukSlot();
    }
  }

  List<String> _errorField(
    Map<String, List<String>> fieldErrors,
    bool Function(String key) cocok,
  ) {
    final hasil = <String>[];
    for (final entry in fieldErrors.entries) {
      if (cocok(entry.key.toLowerCase())) {
        for (final msg in entry.value) {
          if (!hasil.contains(msg)) hasil.add(msg);
        }
      }
    }
    return hasil;
  }

  @override
  Widget build(BuildContext context) {
    final jadwalCubit = _dapatkanJadwalCubit();
    final laporan = _detailAktif.laporan;
    final kode = laporan.kodeLaporan ?? 'Laporan';
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return BlocConsumer<AdminJadwalCubit, AdminJadwalState>(
      bloc: jadwalCubit,
      listenWhen: (sebelum, sesudah) =>
          !sebelum.sesiDitolak && sesudah.sesiDitolak,
      listener: (context, state) {
        tanganiSesiBerakhir(
          context,
          pesan: state.pesanSimpanError ?? state.pesanErrorKandidat,
        );
      },
      builder: (context, state) {
        final sedangSimpan = state.menyimpanJadwal;
        final slotCocok =
            _rentangValid &&
            state.slotKandidatMulaiUtc == _mulaiUtc?.toUtc() &&
            state.slotKandidatSelesaiUtc == _selesaiUtc?.toUtc();
        final kandidat = slotCocok
            ? state.kandidat
            : const <PetugasKandidatApi>[];
        final anggotaDipilihObj = kandidat
            .where((p) => _anggotaTerpilih.contains(p.userId))
            .toList(growable: false);
        final jumlahDriverTerpilih = anggotaDipilihObj
            .where((p) => p.adalahDriver)
            .length;
        final jumlahAngkutTerpilih = anggotaDipilihObj
            .where((p) => p.adalahPetugasAngkut)
            .length;
        PetugasKandidatApi? koordinatorTerpilih;
        for (final p in anggotaDipilihObj) {
          if (p.userId == _koordinatorId) {
            koordinatorTerpilih = p;
            break;
          }
        }

        final errMulai = <String>[
          ?_galatWaktuLokal,
          ..._errorField(
            state.fieldErrorsSimpan,
            (k) => k.contains('mulai'),
          ),
        ];
        final errSelesaiLain = _errorField(
          state.fieldErrorsSimpan,
          (k) => !k.contains('mulai') && (k.contains('selesai') || k.contains('waktu')),
        );
        final errTim = <String>[
          ?_galatTimLokal,
          ..._errorField(
            state.fieldErrorsSimpan,
            (k) => k.contains('anggota') || k.contains('petugas'),
          ),
        ];
        final errKoordinator = <String>[
          ?_galatKoordinatorLokal,
          ..._errorField(
            state.fieldErrorsSimpan,
            (k) => k.contains('koordinator'),
          ),
        ];
        final errCatatan = <String>[
          ?_galatCatatanLokal,
          ..._errorField(
            state.fieldErrorsSimpan,
            (k) => k.contains('catatan'),
          ),
        ];

        final jadwalHasil = _jadwalTersimpan ?? _detailAktif.jadwalAktif;

        return PopScope(
          canPop: !sedangSimpan,
          child: KerangkaPeran(
            peran: PeranAkun.admin,
            ruteAktif: '/admin/jadwal',
            menu: _menuAdmin,
            navigasiAktif: !sedangSimpan,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: KontenWarga(
                    maxLebar: 980,
                    children: [
                JudulHalamanWarga(
                  judul: jadwalHasil == null
                      ? 'Buat Jadwal Penanganan'
                      : 'Jadwal Penanganan Tersimpan',
                  deskripsi:
                      '$kode · Status: ${laporan.statusPenanganan.nilaiDatabase} · Versi ${_detailAktif.versi}',
                ),
                PanelGlow(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(kode, style: tema.textTheme.titleMedium),
                          LabelGlow(laporan.statusPenanganan.nilaiDatabase),
                          LabelGlow('Versi ${_detailAktif.versi}'),
                        ],
                      ),
                      if (laporan.alamatPeta case final alamat?)
                        Text(alamat, style: tema.textTheme.bodySmall),
                      Text(
                        '${laporan.kecamatan} · ${laporan.deskripsiLokasi}',
                        style: tema.textTheme.bodySmall,
                      ),
                      Text(
                        'Koordinat: ${laporan.latitude.toStringAsFixed(6)}, '
                        '${laporan.longitude.toStringAsFixed(6)}',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (jadwalHasil != null) ...[
                  const SizedBox(height: 14),
                  _KartuRingkasanJadwalApi(
                    jadwal: jadwalHasil,
                    judul: 'Jadwal aktif dari server (#${jadwalHasil.id})',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('tombol-buka-detail-jadwal-tersimpan'),
                        onPressed: () {
                          Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => HalamanDetailJadwalAdminApi(
                                akun: widget.akun,
                                jadwalId: jadwalHasil.id,
                                ringkasanAwal: jadwalHasil,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Lihat Detail Jadwal'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pop(true),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Kembali ke Detail Laporan'),
                      ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(
                          '1 · Tanggal dan Jam Penanganan (WIB)',
                          style: tema.textTheme.titleMedium,
                        ),
                        Text(
                          'Pilih tanggal serta jam mulai dan selesai dalam WIB. '
                          'Waktu dikirim ke server dalam UTC dan ketersediaan '
                          'petugas diperiksa ulang setiap kali slot berubah.',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onSurfaceVariant,
                          ),
                        ),
                        KisiGlow(
                          kolomMaksimal: 3,
                          lebarMinimum: 200,
                          children: [
                            OutlinedButton.icon(
                              key: const ValueKey('pilih-tanggal-jadwal-api'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                alignment: Alignment.centerLeft,
                              ),
                              onPressed: sedangSimpan ? null : _pilihTanggal,
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: Text(
                                _tanggalWib == null
                                    ? 'Pilih tanggal (WIB)'
                                    : '${KonversiWaktuJadwal.namaHariWib(_tanggalWib!)}, '
                                          '${KonversiWaktuJadwal.formatTanggal(_tanggalWib!)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownButtonFormField<TimeOfDay>(
                              key: ValueKey(
                                'pilih-jam-mulai-api-${_mulaiWib?.hour}-${_mulaiWib?.minute}',
                              ),
                              initialValue: _mulaiWib,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Jam mulai (WIB)',
                                prefixIcon: Icon(Icons.schedule),
                              ),
                              items: [
                                for (final jam in _daftarJam(true))
                                  DropdownMenuItem(
                                    value: jam,
                                    child: Text(
                                      '${KonversiWaktuJadwal.formatJam(jam)} WIB',
                                    ),
                                  ),
                              ],
                              onChanged: sedangSimpan
                                  ? null
                                  : (jam) => _ubahJam(true, jam),
                            ),
                            DropdownButtonFormField<TimeOfDay>(
                              key: ValueKey(
                                'pilih-jam-selesai-api-${_selesaiWib?.hour}-${_selesaiWib?.minute}',
                              ),
                              initialValue: _selesaiWib,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Jam selesai (WIB)',
                                prefixIcon: Icon(Icons.schedule_outlined),
                              ),
                              items: [
                                for (final jam in _daftarJam(false))
                                  DropdownMenuItem(
                                    value: jam,
                                    child: Text(
                                      '${KonversiWaktuJadwal.formatJam(jam)} WIB',
                                    ),
                                  ),
                              ],
                              onChanged: sedangSimpan
                                  ? null
                                  : (jam) => _ubahJam(false, jam),
                            ),
                          ],
                        ),
                        if (_rentangTerbalik)
                          _KotakPesanJadwalApi(
                            pesan: const [
                              'Jam selesai harus setelah jam mulai (WIB).',
                            ],
                          )
                        else if (_rentangValid) ...[
                          Text(
                            'Slot terpilih: ${KonversiWaktuJadwal.formatRentangWib(_mulaiUtc!, _selesaiUtc!)}',
                            style: tema.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: _mulaiSudahLewat
                                  ? skema.error
                                  : skema.primary,
                            ),
                          ),
                          if (_mulaiSudahLewat && _galatWaktuLokal == null)
                            const _KotakPesanJadwalApi(
                              key: ValueKey('peringatan-mulai-lewat-api'),
                              pesan: [
                                'Waktu mulai (WIB) sudah lewat. Pilih tanggal atau jam mulai mendatang.',
                              ],
                            ),
                        ],
                        if (errMulai.isNotEmpty)
                          _KotakPesanJadwalApi(
                            key: const ValueKey('galat-mulai-utc-api'),
                            pesan: errMulai,
                          ),
                        if (errSelesaiLain.isNotEmpty)
                          _KotakPesanJadwalApi(pesan: errSelesaiLain),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '2 · Pilih Tim & Koordinator',
                                style: tema.textTheme.titleMedium,
                              ),
                            ),
                            if (_rentangValid)
                              IconButton(
                                tooltip: 'Periksa ulang ketersediaan',
                                onPressed:
                                    (sedangSimpan || state.memuatKandidat)
                                    ? null
                                    : _muatKandidatUntukSlot,
                                icon: const Icon(Icons.refresh),
                              ),
                          ],
                        ),
                        DecoratedBox(
                          key: const ValueKey('ringkasan-komposisi-tim-api'),
                          decoration: BoxDecoration(
                            color: skema.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: skema.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Text(
                                  'Syarat tim: tepat 1 Driver dan minimal 1 Petugas Angkut. '
                                  'Koordinator wajib 1 orang dari anggota terpilih '
                                  '(boleh dari Driver maupun Petugas Angkut).',
                                  style: tema.textTheme.bodySmall?.copyWith(
                                    color: skema.onSurfaceVariant,
                                  ),
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    LabelGlow(
                                      'Driver: $jumlahDriverTerpilih/1',
                                      icon: jumlahDriverTerpilih == 1
                                          ? Icons.check_circle_outline
                                          : Icons.info_outline,
                                    ),
                                    LabelGlow(
                                      'Petugas Angkut: $jumlahAngkutTerpilih (min. 1)',
                                      icon: jumlahAngkutTerpilih >= 1
                                          ? Icons.check_circle_outline
                                          : Icons.info_outline,
                                    ),
                                    LabelGlow(
                                      koordinatorTerpilih == null
                                          ? 'Koordinator: Belum dipilih'
                                          : 'Koordinator: ${koordinatorTerpilih.nama}',
                                      icon: koordinatorTerpilih != null
                                          ? Icons.star_outline
                                          : Icons.info_outline,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!_rentangValid)
                          Text(
                            'Pilih tanggal, jam mulai, dan jam selesai yang valid '
                            'untuk memeriksa ketersediaan petugas dari server.',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          )
                        else if (state.memuatKandidat) ...[
                          const LinearProgressIndicator(
                            semanticsLabel: 'Memeriksa ketersediaan petugas',
                          ),
                          Text(
                            'Memeriksa ketersediaan petugas untuk slot ini…',
                            style: tema.textTheme.bodySmall,
                          ),
                        ] else if (state.pesanErrorKandidat case final err?) ...[
                          _KotakPesanJadwalApi(pesan: [err]),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: _muatKandidatUntukSlot,
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text('Coba muat ulang petugas'),
                            ),
                          ),
                        ] else if (kandidat.isEmpty)
                          const Text(
                            'Tidak ada petugas aktif yang dikembalikan server untuk slot ini.',
                          )
                        else ...[
                          if (_anggotaPerluDiganti.isNotEmpty)
                            DecoratedBox(
                              key: const ValueKey('peringatan-ganti-tim-api'),
                              decoration: BoxDecoration(
                                color: tema.brightness == Brightness.dark
                                    ? const Color(0xFF422112)
                                    : AppTheme.jinggaLembut,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.jinggaBara,
                                  width: 1.3,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [
                                    Row(
                                      spacing: 8,
                                      children: [
                                        const Icon(
                                          Icons.warning_amber_rounded,
                                          size: 19,
                                          color: AppTheme.jinggaBara,
                                        ),
                                        Expanded(
                                          child: Text(
                                            '${_anggotaPerluDiganti.length} anggota sebelumnya tidak tersedia pada slot baru dan perlu diganti:',
                                            style: tema.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      tema.brightness ==
                                                          Brightness.dark
                                                      ? const Color(0xFFFFD6BF)
                                                      : AppTheme.jinggaTeks,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    for (final p in _anggotaPerluDiganti)
                                      Text(
                                        '• ${p.nama} (${p.labelPeranOperasional}) — ${p.ringkasanAlasan}',
                                        style: tema.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  tema.brightness ==
                                                      Brightness.dark
                                                  ? const Color(0xFFFFE5D6)
                                                  : const Color(0xFF742704),
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  label: Text('Semua (${kandidat.length})'),
                                  selected: _filterKandidat == 'semua',
                                  onSelected: (_) => setState(
                                    () => _filterKandidat = 'semua',
                                  ),
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'Tersedia (${kandidat.where((k) => k.dapatDipilih).length})',
                                  ),
                                  selected: _filterKandidat == 'tersedia',
                                  onSelected: (_) => setState(
                                    () => _filterKandidat = 'tersedia',
                                  ),
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'Tidak tersedia (${kandidat.where((k) => !k.dapatDipilih).length})',
                                  ),
                                  selected: _filterKandidat == 'tidakTersedia',
                                  onSelected: (_) => setState(
                                    () => _filterKandidat = 'tidakTersedia',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'Terpilih: ${_anggotaTerpilih.length} anggota · '
                            'Layak dipilih: ${kandidat.where((k) => k.dapatDipilih).length}/${kandidat.length}',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          ),
                          for (final grup in <(String, List<PetugasKandidatApi>)>[
                            (
                              'Kandidat Driver (pilih tepat 1)',
                              kandidat
                                  .where(
                                    (p) =>
                                        p.adalahDriver &&
                                        (_filterKandidat == 'semua' ||
                                            (_filterKandidat == 'tersedia' &&
                                                p.dapatDipilih) ||
                                            (_filterKandidat ==
                                                    'tidakTersedia' &&
                                                !p.dapatDipilih)),
                                  )
                                  .toList(growable: false),
                            ),
                            (
                              'Kandidat Petugas Angkut (pilih minimal 1)',
                              kandidat
                                  .where(
                                    (p) =>
                                        p.adalahPetugasAngkut &&
                                        (_filterKandidat == 'semua' ||
                                            (_filterKandidat == 'tersedia' &&
                                                p.dapatDipilih) ||
                                            (_filterKandidat ==
                                                    'tidakTersedia' &&
                                                !p.dapatDipilih)),
                                  )
                                  .toList(growable: false),
                            ),
                            (
                              'Peran Operasional Belum Tercatat',
                              kandidat
                                  .where(
                                    (p) =>
                                        !p.punyaPeranValid &&
                                        (_filterKandidat == 'semua' ||
                                            (_filterKandidat == 'tersedia' &&
                                                p.dapatDipilih) ||
                                            (_filterKandidat ==
                                                    'tidakTersedia' &&
                                                !p.dapatDipilih)),
                                  )
                                  .toList(growable: false),
                            ),
                          ])
                            if (grup.$2.isNotEmpty) ...[
                              Text(
                                grup.$1,
                                style: tema.textTheme.titleSmall?.copyWith(
                                  color: skema.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              for (final petugas in grup.$2)
                                Material(
                                  color: petugas.dapatDipilih
                                      ? skema.surfaceContainerLowest
                                      : skema.surfaceContainerHigh.withValues(
                                          alpha: 0.65,
                                        ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                      color: _anggotaTerpilih.contains(
                                        petugas.userId,
                                      )
                                          ? skema.primary
                                          : (_anggotaPerluDiganti.any(
                                                  (p) =>
                                                      p.userId ==
                                                      petugas.userId,
                                                )
                                                ? AppTheme.jinggaBara
                                                : skema.outlineVariant),
                                      width:
                                          (_anggotaTerpilih.contains(
                                                petugas.userId,
                                              ) ||
                                              _anggotaPerluDiganti.any(
                                                (p) =>
                                                    p.userId == petugas.userId,
                                              ))
                                          ? 1.6
                                          : 1,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: CheckboxListTile(
                                    key: ValueKey(
                                      'pilih-petugas-api-${petugas.userId}',
                                    ),
                                    value: _anggotaTerpilih.contains(
                                      petugas.userId,
                                    ),
                                    onChanged:
                                        (sedangSimpan ||
                                            (!petugas.dapatDipilih &&
                                                !_anggotaTerpilih.contains(
                                                  petugas.userId,
                                                )))
                                        ? null
                                        : (dipilih) {
                                            setState(() {
                                              if (dipilih == true &&
                                                  petugas.dapatDipilih) {
                                                _anggotaTerpilih.add(
                                                  petugas.userId,
                                                );
                                              } else {
                                                _anggotaTerpilih.remove(
                                                  petugas.userId,
                                                );
                                                if (_koordinatorId ==
                                                    petugas.userId) {
                                                  _koordinatorId = null;
                                                }
                                              }
                                              _galatTimLokal = null;
                                              _galatKoordinatorLokal = null;
                                              _galatLokal = null;
                                            });
                                            jadwalCubit.bersihkanStatusSimpan();
                                          },
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    title: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          petugas.nama,
                                          style: tema.textTheme.titleSmall,
                                        ),
                                        LabelGlow(petugas.labelPeranOperasional),
                                        if (_koordinatorId == petugas.userId)
                                          const LabelGlow(
                                            'Koordinator',
                                            icon: Icons.star_outline,
                                          ),
                                        LabelGlow(
                                          petugas.dapatDipilih
                                              ? 'Tersedia'
                                              : 'Tidak dapat dipilih',
                                        ),
                                        if (_anggotaPerluDiganti.any(
                                          (p) => p.userId == petugas.userId,
                                        ))
                                          const LabelGlow(
                                            'Perlu diganti',
                                            icon: Icons.warning_amber_rounded,
                                          ),
                                      ],
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: 2,
                                      children: [
                                        if (petugas.kodePegawai != null)
                                          Text(
                                            'Kode: ${petugas.kodePegawai}',
                                            style: tema.textTheme.bodySmall,
                                          ),
                                        if (!petugas.dapatDipilih)
                                          Text(
                                            petugas.ringkasanAlasan,
                                            style: tema.textTheme.bodySmall
                                                ?.copyWith(color: skema.error),
                                          )
                                        else if (petugas.slotHariIni.isNotEmpty)
                                          Text(
                                            'Slot: ${petugas.slotHariIni.join(', ')}',
                                            style: tema.textTheme.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          if (errTim.isNotEmpty)
                            _KotakPesanJadwalApi(
                              key: const ValueKey('galat-tim-jadwal-api'),
                              pesan: errTim,
                            ),
                          KeyedSubtree(
                            key: ValueKey(
                              'koordinator-reset-${_anggotaTerpilih.length}-$_koordinatorId',
                            ),
                            child: DropdownButtonFormField<int>(
                              key: const ValueKey('dropdown-koordinator-api'),
                              initialValue:
                                  (_koordinatorId != null &&
                                      anggotaDipilihObj.any(
                                        (p) => p.userId == _koordinatorId,
                                      ))
                                  ? _koordinatorId
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText:
                                    'Koordinator tim (1 orang dari anggota terpilih, boleh Driver/Petugas Angkut)',
                                prefixIcon: Icon(Icons.star_outline),
                              ),
                              items: [
                                for (final p in anggotaDipilihObj)
                                  DropdownMenuItem(
                                    value: p.userId,
                                    child: Text(
                                      '${p.nama} · ${p.labelPeranOperasional}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged:
                                  (sedangSimpan || anggotaDipilihObj.isEmpty)
                                  ? null
                                  : (id) {
                                      setState(() {
                                        _koordinatorId = id;
                                        _galatKoordinatorLokal = null;
                                        _galatLokal = null;
                                      });
                                      jadwalCubit.bersihkanStatusSimpan();
                                    },
                            ),
                          ),
                          if (errKoordinator.isNotEmpty)
                            _KotakPesanJadwalApi(
                              key: const ValueKey(
                                'galat-koordinator-jadwal-api',
                              ),
                              pesan: errKoordinator,
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        Text(
                          '3 · Catatan Penugasan (Opsional)',
                          style: tema.textTheme.titleMedium,
                        ),
                        TextField(
                          key: const ValueKey('input-catatan-jadwal-api'),
                          controller: _catatanCtrl,
                          enabled: !sedangSimpan,
                          maxLines: 3,
                          maxLength: 2000,
                          decoration: const InputDecoration(
                            labelText: 'Catatan untuk tim (opsional)',
                            hintText:
                                'Contoh: Akses gang sempit, bawa karung tambahan.',
                          ),
                        ),
                        if (errCatatan.isNotEmpty)
                          _KotakPesanJadwalApi(pesan: errCatatan),
                      ],
                    ),
                  ),
                  if (_galatLokal != null ||
                      state.pesanSimpanError != null ||
                      state.unavailableReasonsSimpan.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _KotakPesanJadwalApi(
                      key: const ValueKey('galat-simpan-jadwal-api'),
                      pesan: [
                        ?_galatLokal,
                        if (state.pesanSimpanError != null)
                          state.conflictCodeSimpan != null
                              ? 'Konflik (${state.conflictCodeSimpan}): ${state.pesanSimpanError}'
                              : state.pesanSimpanError!,
                        for (final alasan in state.unavailableReasonsSimpan)
                          alasan,
                      ],
                    ),
                    if (state.unavailableReasonsSimpan.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Draft jadwal dan catatan dipertahankan. Daftar kandidat telah dimuat ulang agar Anda dapat mengganti anggota yang tidak tersedia.',
                          key: const ValueKey('galat-unavailable-reasons-api'),
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                ],
              ],
            ),
                ),
                if (jadwalHasil == null)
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
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Tim: $jumlahDriverTerpilih Driver · $jumlahAngkutTerpilih Angkut'
                                '${koordinatorTerpilih != null ? ' · Koord. ${koordinatorTerpilih.nama}' : ''}',
                                style: tema.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: skema.onSurfaceVariant,
                                ),
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: sedangSimpan
                                        ? null
                                        : () => Navigator.maybePop(context),
                                    child: const Text('Batal'),
                                  ),
                                  FilledButton.icon(
                                    key: const ValueKey(
                                      'tombol-simpan-jadwal-api',
                                    ),
                                    onPressed:
                                        (sedangSimpan ||
                                            state.memuatKandidat ||
                                            !_detailAktif.bolehBuatJadwal)
                                        ? null
                                        : _simpan,
                                    icon: sedangSimpan
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.event_available_outlined,
                                          ),
                                    label: Text(
                                      sedangSimpan
                                          ? 'Menyimpan jadwal…'
                                          : 'Simpan Jadwal',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Daftar jadwal penanganan Admin melalui `GET /api/admin/jadwal`.
class HalamanDaftarJadwalAdminApi extends StatefulWidget {
  const HalamanDaftarJadwalAdminApi({super.key, required this.akun});

  final AkunAktif akun;

  @override
  State<HalamanDaftarJadwalAdminApi> createState() =>
      _HalamanDaftarJadwalAdminApiState();
}

class _HalamanDaftarJadwalAdminApiState
    extends State<HalamanDaftarJadwalAdminApi> {
  AdminJadwalCubit? _cubitLokal;

  AdminJadwalCubit _dapatkanCubit() {
    try {
      return context.read<AdminJadwalCubit>();
    } catch (_) {
      return _cubitLokal ??= AdminJadwalCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _muat();
    });
  }

  @override
  void dispose() {
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muat() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().muatDaftarJadwal(token: token);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _dapatkanCubit();
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return BlocConsumer<AdminJadwalCubit, AdminJadwalState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          !sebelum.sesiDitolak && sesudah.sesiDitolak,
      listener: (context, state) {
        tanganiSesiBerakhir(context, pesan: state.pesanErrorDaftar);
      },
      builder: (context, state) {
        return KerangkaPeran(
          peran: PeranAkun.admin,
          ruteAktif: '/admin/jadwal',
          menu: _menuAdmin,
          onKembali: _muat,
          child: KontenWarga(
            children: [
              JudulHalamanWarga(
                judul: 'Penjadwalan Pengangkutan',
                deskripsi:
                    'Daftar jadwal penanganan aktif dan riwayat penjadwalan dari server.',
                aksi: OutlinedButton.icon(
                  onPressed: state.memuatDaftar ? null : _muat,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Muat ulang'),
                ),
              ),
              if (state.memuatDaftar && state.daftarJadwal.isEmpty)
                const PanelGlow(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      LinearProgressIndicator(
                        semanticsLabel: 'Memuat daftar jadwal',
                      ),
                      Text('Memuat daftar jadwal penanganan…'),
                    ],
                  ),
                )
              else if (state.pesanErrorDaftar case final err?)
                KeadaanGlow(
                  judul: 'Daftar jadwal tidak tersedia',
                  pesan: err,
                  icon: Icons.error_outline,
                  aksi: OutlinedButton.icon(
                    onPressed: _muat,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba lagi'),
                  ),
                )
              else if (state.daftarJadwal.isEmpty)
                KeadaanGlow(
                  judul: 'Belum ada jadwal penanganan',
                  pesan:
                      'Buat jadwal dari halaman Detail Laporan untuk laporan berstatus Diterima.',
                  icon: Icons.event_note_outlined,
                  aksi: FilledButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed<void>(context, '/admin/laporan'),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Buka Laporan Masuk'),
                  ),
                )
              else ...[
                Text(
                  '${state.daftarJadwal.length} jadwal ditemukan',
                  style: tema.textTheme.titleSmall?.copyWith(
                    color: skema.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                KisiGlow(
                  kolomMaksimal: 2,
                  lebarMinimum: 380,
                  jarak: 12,
                  children: [
                    for (final jadwal in state.daftarJadwal)
                      Card(
                        key: ValueKey('kartu-jadwal-api-${jadwal.id}'),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => HalamanDetailJadwalAdminApi(
                                  akun: widget.akun,
                                  jadwalId: jadwal.id,
                                  ringkasanAwal: jadwal,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      jadwal.kodeLaporan,
                                      style: tema.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    LabelGlow(jadwal.status),
                                    LabelGlow('Jadwal #${jadwal.id}'),
                                  ],
                                ),
                                Row(
                                  spacing: 6,
                                  children: [
                                    Icon(
                                      Icons.schedule,
                                      size: 16,
                                      color: skema.primary,
                                    ),
                                    Expanded(
                                      child: Text(
                                        jadwal.rentangWaktuWib,
                                        style: tema.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  jadwal.ringkasanTim,
                                  style: tema.textTheme.bodySmall,
                                ),
                                if (jadwal.alamat != null ||
                                    jadwal.kecamatan != null)
                                  Text(
                                    [
                                      if (jadwal.kecamatan != null)
                                        jadwal.kecamatan!,
                                      if (jadwal.patokan != null &&
                                          jadwal.patokan!.isNotEmpty)
                                        jadwal.patokan!
                                      else if (jadwal.alamat != null)
                                        jadwal.alamat!,
                                    ].join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: tema.textTheme.bodySmall?.copyWith(
                                      color: skema.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Detail jadwal penanganan Admin melalui `GET /api/admin/jadwal/{jadwalId}`.
class HalamanDetailJadwalAdminApi extends StatefulWidget {
  const HalamanDetailJadwalAdminApi({
    super.key,
    required this.akun,
    required this.jadwalId,
    this.ringkasanAwal,
  });

  final AkunAktif akun;
  final int jadwalId;
  final JadwalAdminApi? ringkasanAwal;

  @override
  State<HalamanDetailJadwalAdminApi> createState() =>
      _HalamanDetailJadwalAdminApiState();
}

class _HalamanDetailJadwalAdminApiState
    extends State<HalamanDetailJadwalAdminApi> {
  AdminJadwalCubit? _cubitLokal;

  AdminJadwalCubit _dapatkanCubit() {
    try {
      return context.read<AdminJadwalCubit>();
    } catch (_) {
      return _cubitLokal ??= AdminJadwalCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _muat();
    });
  }

  @override
  void dispose() {
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muat() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().muatDetailJadwal(
      token: token,
      jadwalId: widget.jadwalId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _dapatkanCubit();
    return BlocConsumer<AdminJadwalCubit, AdminJadwalState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          !sebelum.sesiDitolak && sesudah.sesiDitolak,
      listener: (context, state) {
        tanganiSesiBerakhir(context, pesan: state.pesanErrorDetail);
      },
      builder: (context, state) {
        final cocok = state.jadwalDetailIdAktif == widget.jadwalId;
        final jadwal = cocok
            ? (state.detailJadwal ?? widget.ringkasanAwal)
            : widget.ringkasanAwal;

        return KerangkaPeran(
          peran: PeranAkun.admin,
          ruteAktif: '/admin/jadwal',
          menu: _menuAdmin,
          child: KontenWarga(
            maxLebar: 980,
            children: [
              JudulHalamanWarga(
                judul: 'Detail Jadwal #${widget.jadwalId}',
                deskripsi: jadwal?.kodeLaporan ?? 'Memuat jadwal…',
                aksi: OutlinedButton.icon(
                  onPressed: state.memuatDetail ? null : _muat,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Muat ulang'),
                ),
              ),
              if (state.memuatDetail && jadwal == null)
                const PanelGlow(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      LinearProgressIndicator(),
                      Text('Memuat detail jadwal…'),
                    ],
                  ),
                )
              else if (cocok && state.pesanErrorDetail != null && jadwal == null)
                KeadaanGlow(
                  judul: 'Detail jadwal belum tersedia',
                  pesan: state.pesanErrorDetail!,
                  icon: Icons.error_outline,
                  aksi: OutlinedButton.icon(
                    onPressed: _muat,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba lagi'),
                  ),
                )
              else if (jadwal != null) ...[
                _KartuRingkasanJadwalApi(
                  jadwal: jadwal,
                  tampilkanPeta: true,
                ),
                if (jadwal.statusSelesai || jadwal.buktiAfter != null) ...[
                  const SizedBox(height: 14),
                  PanelBuktiAfterApi(
                    kodeLaporan: jadwal.kodeLaporan,
                    buktiAfter: jadwal.buktiAfter,
                    selesaiPadaUtc:
                        jadwal.buktiAfter?.selesaiPadaUtc ??
                        jadwal.selesaiPadaUtc,
                    sedangMemuat: state.memuatDetail,
                    tampilkanStatusSelesai: jadwal.statusSelesai,
                    tampilkanMetrikLokasi: true,
                    judul: 'Hasil Penyelesaian & Foto After',
                    onMuatUlang: _muat,
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _KartuRingkasanJadwalApi extends StatelessWidget {
  const _KartuRingkasanJadwalApi({
    required this.jadwal,
    this.judul,
    this.tampilkanPeta = false,
  });

  final JadwalAdminApi jadwal;
  final String? judul;
  final bool tampilkanPeta;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return PanelGlow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (judul != null)
            Text(judul!, style: tema.textTheme.titleMedium),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                jadwal.kodeLaporan,
                style: tema.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              LabelGlow(jadwal.status),
              if (jadwal.statusLaporan != null)
                LabelGlow('Laporan: ${jadwal.statusLaporan}'),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Icon(Icons.event_outlined, size: 18, color: skema.primary),
              Expanded(
                child: SelectableText(
                  jadwal.rentangWaktuWib,
                  style: tema.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const Divider(height: 1),
          Text('Tim & Koordinator', style: tema.textTheme.titleSmall),
          Text(
            'Koordinator: ${jadwal.labelKoordinator}',
            style: tema.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (jadwal.anggota.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (final anggota in jadwal.anggota)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: skema.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: skema.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            anggota.nama,
                            style: tema.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (anggota.labelPeranOperasionalTampil
                              case final peranOp?)
                            LabelGlow(peranOp),
                          if (anggota.isKoordinator)
                            const LabelGlow(
                              'Koordinator',
                              icon: Icons.star_outline,
                            )
                          else
                            const LabelGlow(
                              'Anggota',
                              icon: Icons.person_outline,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          if (jadwal.catatan.isNotEmpty) ...[
            const Divider(height: 1),
            Text('Catatan penugasan', style: tema.textTheme.titleSmall),
            SelectableText(jadwal.catatan),
          ],
          const Divider(height: 1),
          Text('Lokasi penugasan', style: tema.textTheme.titleSmall),
          if (jadwal.alamat != null && jadwal.alamat!.isNotEmpty)
            SelectableText('Alamat: ${jadwal.alamat}'),
          if (jadwal.kecamatan != null || jadwal.patokan != null)
            SelectableText(
              [
                if (jadwal.kecamatan != null) jadwal.kecamatan!,
                if (jadwal.patokan != null && jadwal.patokan!.isNotEmpty)
                  jadwal.patokan!,
              ].join(' · '),
            ),
          if (jadwal.punyaKoordinat) ...[
            SelectableText(
              'Koordinat: ${jadwal.latitude!.toStringAsFixed(6)}, '
              '${jadwal.longitude!.toStringAsFixed(6)}',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            if (tampilkanPeta)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 240,
                  child: PetaLaporan(
                    pusatAwal: LatLng(jadwal.latitude!, jadwal.longitude!),
                    titik: LatLng(jadwal.latitude!, jadwal.longitude!),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _KotakPesanJadwalApi extends StatelessWidget {
  const _KotakPesanJadwalApi({super.key, required this.pesan});

  final List<String> pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final teks in pesan)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 16,
                    color: skema.onErrorContainer,
                  ),
                  Expanded(
                    child: Text(
                      teks,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onErrorContainer,
                      ),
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
