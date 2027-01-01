import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../cubit/buat_laporan_cubit.dart' show panduanSlotFoto;
import '../cubit/warga_laporan_cubit.dart';
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_pengangkutan.dart';
import '../models/klarifikasi_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/penanganan_laporan.dart';
import '../models/referensi_laporan.dart';
import '../models/titik_laporan.dart';
import '../services/gub_api_service.dart';
import '../services/layanan_foto.dart';
import '../services/sesi_akun.dart';
import '../utils/filter_riwayat_warga.dart';
import '../widgets/bagian_klarifikasi_inline.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/panel_bukti_after_api.dart';
import '../widgets/stempel_foto.dart';
import 'buat_laporan.dart';
import 'jadwal_operasional.dart' show KartuAktivitasPengangkutan;
import 'klarifikasi_warga.dart';
import 'pilih_lokasi_laporan.dart';

class RiwayatLaporan extends StatefulWidget {
  const RiwayatLaporan({
    super.key,
    this.idWarga = 1,
    this.sekarangUtc,
  });

  final int idWarga;
  final DateTime Function()? sekarangUtc;

  @override
  State<RiwayatLaporan> createState() => _RiwayatLaporanState();
}

class _RiwayatLaporanState extends State<RiwayatLaporan> {
  final _database = DatabaseHelper.instance;
  List<LaporanSampah> _semua = [];
  List<KategoriLaporan> _kategori = [];
  String _nama = '';
  bool _memuat = true;
  String? _galat;
  int _nomorMuat = 0;
  StatusPenanganan? _statusPilihan;
  DateTime? _awalPilihan;
  DateTime? _akhirPilihan;
  StatusPenanganan? _statusAktif;
  DateTime? _awalAktif;
  DateTime? _akhirAktif;
  String? _galatFilter;
  int _versiFilter = 0;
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

  Future<void> _muat({bool tampilkanMuat = false}) async {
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
    if (tampilkanMuat || _nama.isEmpty || _galat != null) {
      setState(() {
        _memuat = true;
        _galat = null;
      });
    }
    try {
      final daftar = await _database.ambilLaporanWarga(widget.idWarga);
      final kategori = await _database.ambilKategoriAktif();
      final warga = await _database.ambilWargaAktif();
      String? nama;
      for (final akun in warga) {
        if (akun['id_warga'] == widget.idWarga) nama = akun['nama'] as String;
      }
      final pemilik = nama;
      if (pemilik == null) throw StateError('Akun warga tidak tersedia.');
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _semua = daftar;
        _kategori = kategori;
        _nama = pemilik;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _memuat = false;
        _galat = 'Riwayat belum dapat dimuat. Coba muat ulang.';
      });
    }
  }

  String _namaKategori(LaporanSampah item) {
    if (item.namaKategoriSaatKirim case final nama?
        when nama.trim().isNotEmpty) {
      return nama;
    }
    for (final kategori in _kategori) {
      if (kategori.idKategori == item.idKategori) {
        return kategori.namaKategori;
      }
    }
    return 'Kategori tidak aktif';
  }

  Future<void> _buatLaporan() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => BuatLaporan(idWarga: widget.idWarga)),
    );
    if (mounted) await _muat();
  }

  Future<void> _bukaDetail(LaporanSampah item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => DetailLaporanTersimpan(
          idLaporan: item.idLaporan ?? 0,
          kodeLaporan: item.kodeLaporan,
          idWarga: widget.idWarga,
          namaWarga: _nama,
        ),
      ),
    );
    if (mounted) await _muat();
  }

  DateTime _sekarangUtc() =>
      (widget.sekarangUtc ?? () => DateTime.now().toUtc())();

  String _labelStatusWarga(StatusPenanganan status) =>
      status == StatusPenanganan.baru && _modeApi
      ? 'Menunggu verifikasi'
      : status.nilaiDatabase;

  Future<void> _pilihTanggal(bool awal) async {
    final sekarangUtc = _sekarangUtc();
    final hariIniWib = FilterRiwayatWarga.hariIniWib(sekarangUtc);
    final batasAwal = DateTime(2000);
    final pilihanAwal = FilterRiwayatWarga.clampKeRentang(
      (awal ? _awalPilihan : _akhirPilihan) ?? hariIniWib,
      min: batasAwal,
      max: hariIniWib,
    );
    final pilihan = await showDatePicker(
      context: context,
      initialDate: pilihanAwal,
      firstDate: batasAwal,
      lastDate: hariIniWib,
      currentDate: hariIniWib,
      helpText: awal
          ? 'Tanggal laporan dibuat — Awal (WIB)'
          : 'Tanggal laporan dibuat — Akhir (WIB)',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || pilihan == null) return;
    final bersih = FilterRiwayatWarga.tanggalKalender(pilihan);
    final galatTanggal = FilterRiwayatWarga.validasiRentangTanggal(
      awal: awal ? bersih : null,
      akhir: awal ? null : bersih,
      sekarangUtc: _sekarangUtc(),
    );
    if (galatTanggal != null) {
      setState(() => _galatFilter = galatTanggal);
      return;
    }
    setState(() {
      if (awal) {
        _awalPilihan = bersih;
      } else {
        _akhirPilihan = bersih;
      }
      _galatFilter = null;
    });
  }

  void _terapkanFilter() {
    final awal = _awalPilihan;
    final akhir = _akhirPilihan;
    final galat = FilterRiwayatWarga.validasiRentangTanggal(
      awal: awal,
      akhir: akhir,
      sekarangUtc: _sekarangUtc(),
    );
    if (galat != null) {
      setState(() => _galatFilter = galat);
      return;
    }
    setState(() {
      _statusAktif = _statusPilihan;
      _awalAktif = awal;
      _akhirAktif = akhir;
      _galatFilter = null;
    });
  }

  void _resetFilter() => setState(() {
    _statusPilihan = null;
    _statusAktif = null;
    _awalPilihan = null;
    _akhirPilihan = null;
    _awalAktif = null;
    _akhirAktif = null;
    _galatFilter = null;
    _versiFilter++;
  });

  bool get _adaFilterAktif =>
      _statusAktif != null || _awalAktif != null || _akhirAktif != null;

  bool get _adaPilihanDraft =>
      _statusPilihan != null || _awalPilihan != null || _akhirPilihan != null;

  List<LaporanSampah> _saringDaftar(List<LaporanSampah> sumber) =>
      FilterRiwayatWarga.saring(
        sumber: sumber,
        status: _statusAktif,
        tanggalAwalWib: _awalAktif,
        tanggalAkhirWib: _akhirAktif,
      );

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
          final sumber = apiState.daftar
              .map((item) => item.toLaporanSampah())
              .toList(growable: false);
          return _bangunTampilan(
            context,
            semua: sumber,
            memuat: apiState.memuatDaftar,
            galat: apiState.pesanErrorDaftar,
          );
        },
      );
    }

    return _bangunTampilan(
      context,
      semua: _semua,
      memuat: _memuat,
      galat: _galat,
    );
  }

  Widget _bangunTampilan(
    BuildContext context, {
    required List<LaporanSampah> semua,
    required bool memuat,
    required String? galat,
  }) {
    final hasil = _saringDaftar(semua);
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return KerangkaWarga(
      menuAktif: MenuWarga.riwayat,
      onKembali: _muat,
      child: KontenWarga(
        children: [
          JudulHalamanWarga(
            judul: 'Riwayat Laporan',
            deskripsi:
                'Pantau nomor laporan, status verifikasi, dan perkembangan '
                'penanganannya.',
            aksi: FilledButton.icon(
              onPressed: _buatLaporan,
              icon: const Icon(Icons.add),
              label: const Text('Buat Laporan'),
            ),
          ),
          if (memuat)
            const PanelGlow(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  LinearProgressIndicator(
                    semanticsLabel: 'Memuat riwayat laporan',
                  ),
                  Text('Memuat riwayat laporan Anda…'),
                ],
              ),
            )
          else if (galat != null)
            KeadaanGlow(
              judul: 'Riwayat tidak tersedia',
              pesan: galat,
              icon: Icons.error_outline,
              aksi: OutlinedButton.icon(
                onPressed: _muat,
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang'),
              ),
            )
          else ...[
            PanelGlow(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Icon(Icons.tune, size: 20, color: skema.primary),
                      Expanded(
                        child: Text(
                          'Filter laporan',
                          style: tema.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  KisiGlow(
                    lebarMinimum: 210,
                    children: [
                      DropdownButtonFormField<StatusPenanganan>(
                        key: ValueKey(_versiFilter),
                        initialValue: _statusPilihan,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          hintText: 'Semua status',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Semua status'),
                          ),
                          for (final status in StatusPenanganan.values)
                            DropdownMenuItem(
                              value: status,
                              child: Text(
                                _labelStatusWarga(status),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (nilai) => setState(() {
                          _statusPilihan = nilai;
                          _galatFilter = null;
                        }),
                      ),
                      _kolomTanggal(
                        'Tanggal awal (dibuat)',
                        _awalPilihan,
                        () => _pilihTanggal(true),
                        key: const ValueKey('tombol-tanggal-awal-warga'),
                      ),
                      _kolomTanggal(
                        'Tanggal akhir (dibuat)',
                        _akhirPilihan,
                        () => _pilihTanggal(false),
                        key: const ValueKey('tombol-tanggal-akhir-warga'),
                      ),
                    ],
                  ),
                  Text(
                    'Menyaring berdasarkan tanggal laporan dibuat (WIB), '
                    'sehari penuh 00:00–23:59 WIB. Tanggal hari ini dapat '
                    'dipilih; tanggal mendatang tidak diperbolehkan.',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                  if (_galatFilter case final galat?)
                    DecoratedBox(
                      key: const ValueKey('galat-filter-riwayat-warga'),
                      decoration: BoxDecoration(
                        color: skema.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 18,
                              color: skema.onErrorContainer,
                            ),
                            Expanded(
                              child: Text(
                                galat,
                                style: tema.textTheme.bodySmall?.copyWith(
                                  color: skema.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('tombol-terapkan-filter-warga'),
                        onPressed: _terapkanFilter,
                        icon: const Icon(Icons.filter_list),
                        label: const Text('Terapkan Filter'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('tombol-reset-filter-warga'),
                        onPressed:
                            (_adaFilterAktif ||
                                _adaPilihanDraft ||
                                _galatFilter != null)
                            ? _resetFilter
                            : null,
                        icon: const Icon(Icons.restart_alt, size: 18),
                        label: const Text('Reset Filter'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        '${hasil.length} dari ${semua.length} laporan',
                        style: tema.textTheme.titleMedium,
                      ),
                      if (_adaFilterAktif)
                        Text(
                          _ringkasanFilterAktif(),
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.primary,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang riwayat',
                  onPressed: () => _muat(tampilkanMuat: true),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (semua.isEmpty)
              KeadaanGlow(
                judul: 'Belum ada laporan',
                icon: Icons.inbox_outlined,
                pesan:
                    'Anda belum mengirimkan laporan sampah. Laporan yang '
                    'dikirim akan tampil dan dapat dipantau di sini.',
                aksi: FilledButton.icon(
                  onPressed: _buatLaporan,
                  icon: const Icon(Icons.add),
                  label: const Text('Buat Laporan'),
                ),
              )
            else if (hasil.isEmpty)
              KeadaanGlow(
                judul: 'Tidak ada laporan sesuai filter',
                icon: Icons.search_off,
                pesan:
                    'Tidak ditemukan laporan untuk kriteria yang dipilih '
                    '(${_ringkasanFilterAktif()}).',
                aksi: OutlinedButton.icon(
                  onPressed: _resetFilter,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset Filter'),
                ),
              )
            else
              KisiGlow(
                kolomMaksimal: 2,
                lebarMinimum: 420,
                jarak: 12,
                children: [
                  for (final item in hasil) _kartuLaporan(context, item),
                ],
              ),
          ],
        ],
      ),
    );
  }

  String _ringkasanFilterAktif() {
    final bagian = <String>[];
    if (_statusAktif case final status?) {
      bagian.add('Status: ${_labelStatusWarga(status)}');
    }
    if (_awalAktif != null && _akhirAktif != null) {
      bagian.add(
        'Tanggal dibuat: ${tanggalWarga(_awalAktif!)} – '
        '${tanggalWarga(_akhirAktif!)} (WIB)',
      );
    } else if (_awalAktif case final awal?) {
      bagian.add('Tanggal dibuat mulai ${tanggalWarga(awal)} (WIB)');
    } else if (_akhirAktif case final akhir?) {
      bagian.add('Tanggal dibuat sampai ${tanggalWarga(akhir)} (WIB)');
    }
    return 'Filter aktif · ${bagian.join(' · ')}';
  }

  Widget _kartuLaporan(BuildContext context, LaporanSampah item) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final status = item.statusPenanganan;
    final kategori = _namaKategori(item);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _bukaDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(18),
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
                    item.kodeLaporan ?? 'Laporan',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: skema.onSurface,
                    ),
                  ),
                  LabelGlow(
                    status == StatusPenanganan.baru
                        ? 'Menunggu verifikasi'
                        : status.nilaiDatabase,
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Icon(
                    Icons.category_outlined,
                    size: 16,
                    color: skema.primary,
                  ),
                  Expanded(
                    child: Text(
                      kategori,
                      style: tema.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: skema.onSurfaceVariant,
                  ),
                  Expanded(
                    child: Text(
                      '${item.kecamatan} · ${item.deskripsiLokasi}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 15,
                        color: skema.onSurfaceVariant,
                      ),
                      Text(
                        waktuWibWarga(item.dibuatAtUtc),
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () => _bukaDetail(item),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    iconAlignment: IconAlignment.end,
                    label: const Text('Buka detail'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kolomTanggal(
    String label,
    DateTime? tanggal,
    VoidCallback pilih, {
    Key? key,
  }) => SizedBox(
    width: double.infinity,
    child: OutlinedButton.icon(
      key: key,
      onPressed: pilih,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: const Size(48, 51),
      ),
      icon: const Icon(Icons.calendar_today_outlined, size: 17),
      label: Text(
        tanggal == null ? label : '$label · ${tanggalWarga(tanggal)}',
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}

class DetailLaporanTersimpan extends StatefulWidget {
  const DetailLaporanTersimpan({
    super.key,
    required this.idLaporan,
    this.kodeLaporan,
    this.idWarga = 1,
    this.namaWarga = '',
    this.bukaAktivitas = false,
    this.layananFoto,
  });

  final int idLaporan;
  final String? kodeLaporan;
  final int idWarga;
  final String namaWarga;
  final bool bukaAktivitas;
  final LayananFoto? layananFoto;

  @override
  State<DetailLaporanTersimpan> createState() => _DetailLaporanTersimpanState();
}

class _DetailLaporanTersimpanState extends State<DetailLaporanTersimpan> {
  LaporanSampah? _laporan;
  List<FotoLaporan> _foto = [];
  List<JenisSampah> _jenis = [];
  String _kategori = '';
  String _namaWarga = '';
  Map<String, Object?>? _verifikasi;
  ({String kode, String status})? _laporanUtama;
  JadwalPengangkutan? _jadwal;
  List<AktivitasPengangkutan> _aktivitas = const [];
  List<KlarifikasiLaporan> _klarifikasi = const [];
  List<Map<String, Object?>> _riwayatStatus = [];
  bool _memuat = true;
  String? _galat;
  WargaLaporanCubit? _cubitLokal;

  final _usulanAlamatCtrl = TextEditingController();
  final _usulanPatokanCtrl = TextEditingController();
  final _penjelasanInlineCtrl = TextEditingController();
  final _alamatFocus = FocusNode();
  final _fotoFocus = FocusNode();
  final List<FotoLaporan> _fotoKoreksiDraft = <FotoLaporan>[];
  bool _editAlamatAktif = false;
  bool _editFotoAktif = false;
  bool _memilihFotoKoreksi = false;
  bool _draftAlamatDiinisialisasi = false;
  String? _galatAlamatLokal;
  String? _galatFotoLokal;
  String? _galatUmumInline;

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
    _usulanAlamatCtrl.dispose();
    _usulanPatokanCtrl.dispose();
    _penjelasanInlineCtrl.dispose();
    _alamatFocus.dispose();
    _fotoFocus.dispose();
    _cubitLokal?.close();
    super.dispose();
  }

  void _sinkronkanIzinEdit(DetailLaporanApi? detail) {
    if (detail == null) return;
    final bolehAlamat = detail.bolehEditAlamatWarga;
    final bolehFoto = detail.bolehEditFotoWarga;
    var berubah = false;
    if (!bolehAlamat && _editAlamatAktif) {
      _editAlamatAktif = false;
      _galatAlamatLokal = null;
      berubah = true;
    }
    if (!bolehFoto && _editFotoAktif) {
      _editFotoAktif = false;
      _galatFotoLokal = null;
      berubah = true;
    }
    if (!bolehAlamat && !bolehFoto && (_fotoKoreksiDraft.isNotEmpty || _draftAlamatDiinisialisasi)) {
      _fotoKoreksiDraft.clear();
      _usulanAlamatCtrl.clear();
      _usulanPatokanCtrl.clear();
      _penjelasanInlineCtrl.clear();
      _draftAlamatDiinisialisasi = false;
      _galatUmumInline = null;
      berubah = true;
    }
    if (berubah && mounted) {
      setState(() {});
    }
  }

  void _bukaEditAlamat(LaporanSampah laporan) {
    setState(() {
      if (!_draftAlamatDiinisialisasi) {
        _usulanAlamatCtrl.text = laporan.alamatPeta ?? '';
        _usulanPatokanCtrl.text = laporan.deskripsiLokasi;
        _draftAlamatDiinisialisasi = true;
      }
      _editAlamatAktif = true;
      _galatAlamatLokal = null;
      _galatUmumInline = null;
    });
    _dapatkanCubit().bersihkanStatusKlarifikasi();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _alamatFocus.requestFocus();
    });
  }

  void _tutupEditAlamat() {
    setState(() {
      _editAlamatAktif = false;
      _galatAlamatLokal = null;
    });
  }

  void _bukaEditFoto() {
    setState(() {
      _editFotoAktif = true;
      _galatFotoLokal = null;
      _galatUmumInline = null;
    });
    _dapatkanCubit().bersihkanStatusKlarifikasi();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fotoFocus.requestFocus();
    });
  }

  void _tutupEditFoto() {
    setState(() {
      _editFotoAktif = false;
      _galatFotoLokal = null;
    });
  }

  Future<void> _tambahFotoKoreksi() async {
    if (_memilihFotoKoreksi || _fotoKoreksiDraft.length >= 3) return;
    setState(() {
      _memilihFotoKoreksi = true;
      _galatFotoLokal = null;
      _galatUmumInline = null;
    });
    _dapatkanCubit().bersihkanStatusKlarifikasi();
    try {
      final layanan = widget.layananFoto ?? const LayananFoto();
      final pilihan = await layanan.pilihFoto(
        kapasitasTersisa: 3 - _fotoKoreksiDraft.length,
      );
      if (mounted) {
        setState(() => _fotoKoreksiDraft.addAll(pilihan));
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _galatFotoLokal = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _galatFotoLokal =
              'Foto koreksi belum bisa ditambahkan. Pilih ulang berkasnya.',
        );
      }
    } finally {
      if (mounted) setState(() => _memilihFotoKoreksi = false);
    }
  }

  void _hapusFotoKoreksi(int indeks) {
    if (indeks < 0 || indeks >= _fotoKoreksiDraft.length) return;
    setState(() {
      _fotoKoreksiDraft.removeAt(indeks);
      _galatFotoLokal = null;
    });
  }

  Future<void> _kirimKlarifikasiInline(DetailLaporanApi detail) async {
    final cubit = _dapatkanCubit();
    if (cubit.state.mengirimKlarifikasi || _memilihFotoKoreksi) return;
    final akun = SesiAkun.aktif;
    final token = akun?.token;
    final kode = detail.laporan.kodeLaporan ?? widget.kodeLaporan;
    final permintaanAktif = detail.permintaanKlarifikasiAktif;
    if (token == null ||
        token.isEmpty ||
        kode == null ||
        permintaanAktif == null ||
        !permintaanAktif.menungguBalasan) {
      return;
    }

    final bolehAlamat = detail.bolehEditAlamatWarga;
    final bolehFoto = detail.bolehEditFotoWarga;
    final sertakanAlamat = bolehAlamat && (_editAlamatAktif || _draftAlamatDiinisialisasi);
    final alamatBersih = sertakanAlamat ? _usulanAlamatCtrl.text.trim() : '';
    final patokanBersih = sertakanAlamat ? _usulanPatokanCtrl.text.trim() : '';
    final fotoKirim = bolehFoto
        ? List<FotoLaporan>.from(_fotoKoreksiDraft)
        : const <FotoLaporan>[];
    final penjelasanBersih = _penjelasanInlineCtrl.text.trim();

    String? errAlamat;
    String? errFoto;
    String? errUmum;

    if (alamatBersih.runes.length > 255) {
      errAlamat = 'Usulan alamat maksimal 255 karakter.';
    } else if (patokanBersih.isNotEmpty &&
        (patokanBersih.runes.length < 5 || patokanBersih.runes.length > 500)) {
      errAlamat = 'Usulan patokan harus 5–500 karakter jika diisi.';
    }
    if (penjelasanBersih.runes.length > 2000) {
      errUmum = 'Penjelasan maksimal 2.000 karakter.';
    }

    final adaAlamat = alamatBersih.isNotEmpty || patokanBersih.isNotEmpty;
    final adaFoto = fotoKirim.isNotEmpty;
    if (!adaAlamat && !adaFoto) {
      if (bolehAlamat && !bolehFoto) {
        errAlamat = 'Isi usulan alamat atau patokan terlebih dahulu.';
      } else if (bolehFoto && !bolehAlamat) {
        errFoto = 'Unggah minimal satu foto koreksi terlebih dahulu.';
      } else {
        errUmum =
            'Isi minimal salah satu bagian yang diminta (perbaikan alamat/patokan atau foto koreksi).';
      }
    }

    if (errAlamat != null || errFoto != null || errUmum != null) {
      setState(() {
        _galatAlamatLokal = errAlamat;
        _galatFotoLokal = errFoto;
        _galatUmumInline = errUmum;
      });
      return;
    }

    setState(() {
      _galatAlamatLokal = null;
      _galatFotoLokal = null;
      _galatUmumInline = null;
    });

    final berhasil = await cubit.kirimKlarifikasi(
      token: token,
      kodeLaporan: kode,
      permintaanId: permintaanAktif.id,
      penjelasan: penjelasanBersih.isEmpty ? null : penjelasanBersih,
      fotoTambahan: fotoKirim,
      usulanAlamat: alamatBersih.isEmpty ? null : alamatBersih,
      usulanPatokan: patokanBersih.isEmpty ? null : patokanBersih,
      fallbackNamaWarga:
          widget.namaWarga.isNotEmpty ? widget.namaWarga : (akun?.nama ?? ''),
    );
    if (!mounted) return;
    if (berhasil) {
      setState(() {
        _editAlamatAktif = false;
        _editFotoAktif = false;
        _draftAlamatDiinisialisasi = false;
        _fotoKoreksiDraft.clear();
        _usulanAlamatCtrl.clear();
        _usulanPatokanCtrl.clear();
        _penjelasanInlineCtrl.clear();
        _galatAlamatLokal = null;
        _galatFotoLokal = null;
        _galatUmumInline = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Klarifikasi dikirim untuk diperiksa Admin.'),
        ),
      );
    } else {
      _sinkronkanIzinEdit(cubit.state.detail);
    }
  }

  List<String> _kumpulkanErrorBagian(
    Map<String, List<String>> fieldErrors,
    bool Function(String key) cocok,
    String? lokal,
  ) {
    final hasil = <String>[
      if (lokal != null && lokal.trim().isNotEmpty) lokal.trim(),
    ];
    for (final entry in fieldErrors.entries) {
      if (cocok(entry.key.toLowerCase())) {
        for (final msg in entry.value) {
          if (!hasil.contains(msg)) hasil.add(msg);
        }
      }
    }
    return hasil;
  }

  void _lihatFotoKoreksi(BuktiKlarifikasi bukti) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(bukti.nama),
        content: SizedBox(
          width: 640,
          height: 320,
          child: InteractiveViewer(
            child: Image.memory(
              Uint8List.fromList(bukti.bytes),
              fit: BoxFit.contain,
              errorBuilder: (_, error, stack) => const Center(
                child: Text('Foto koreksi tidak dapat ditampilkan.'),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _muat() async {
    if (_modeApi) {
      final akun = SesiAkun.aktif;
      if (akun == null || akun.token == null || akun.token!.isEmpty) {
        if (mounted) tanganiSesiBerakhir(context);
        return;
      }
      final kode = widget.kodeLaporan?.trim();
      if (kode == null || kode.isEmpty) {
        setState(() {
          _memuat = false;
          _galat = 'Kode laporan tidak tersedia untuk dimuat dari server.';
        });
        return;
      }
      await _dapatkanCubit().muatDetail(
        token: akun.token!,
        kodeLaporan: kode,
        fallbackNamaWarga:
            widget.namaWarga.isNotEmpty ? widget.namaWarga : akun.nama,
      );
      return;
    }

    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final db = DatabaseHelper.instance;
      final laporan = await db.ambilDetailLaporan(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      if (laporan == null) throw StateError('Laporan tidak ditemukan.');
      final foto = await db.ambilFotoLaporan(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final jenis = await db.ambilJenisSampahLaporan(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final kategori = await db.ambilKategoriAktif();
      final verifikasi = await db.ambilVerifikasiTerakhir(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final klarifikasi = await db.ambilKlarifikasiWarga(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final jadwal = await db.ambilJadwalAktifWarga(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final aktivitas = await db.ambilAktivitasWarga(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final utama = await db.ambilRingkasanLaporanUtama(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final riwayat = await db.ambilRiwayatStatus(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
      );
      final warga = await db.ambilWargaAktif();
      String? nama;
      for (final item in warga) {
        if (item['id_warga'] == widget.idWarga) nama = item['nama'] as String;
      }
      final pemilik = nama;
      if (pemilik == null) throw StateError('Akun warga tidak tersedia.');
      if (!mounted) return;
      var namaKategori =
          laporan.namaKategoriSaatKirim ?? 'Kategori tidak aktif';
      for (final item in kategori) {
        if (laporan.namaKategoriSaatKirim == null &&
            item.idKategori == laporan.idKategori) {
          namaKategori = item.namaKategori;
        }
      }
      setState(() {
        _laporan = laporan;
        _foto = foto;
        _jenis = jenis;
        _kategori = namaKategori;
        _namaWarga = pemilik;
        _verifikasi = verifikasi;
        _riwayatStatus = riwayat;
        _memuat = false;
        _laporanUtama = utama;
        _jadwal = jadwal;
        _aktivitas = aktivitas;
        _klarifikasi = klarifikasi;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = 'Rincian belum dapat dibaca. Coba muat ulang.';
      });
    }
  }

  Future<void> _bukaKlarifikasi(
    LaporanSampah laporan,
    int idPermintaan,
    String permintaan,
  ) async {
    final terkirim = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => KlarifikasiWarga(
          idLaporan: widget.idLaporan,
          idWarga: widget.idWarga,
          idPermintaan: idPermintaan,
          kode: laporan.kodeLaporan ?? 'Laporan',
          permintaan: permintaan,
          titikAwal: TitikLaporan.konfirmasi(
            latitude: laporan.latitude,
            longitude: laporan.longitude,
            kecamatan: laporan.kecamatan,
            metodeLokasi: laporan.metodeLokasi,
          ),
        ),
      ),
    );
    if (!mounted) return;
    await _muat();
    if (mounted && terkirim == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Klarifikasi dikirim untuk diperiksa Admin.'),
        ),
      );
    }
  }

  String _labelSlot(FotoLaporan foto, int indeks) {
    final slot = foto.metadata?.slot;
    if (slot != null && slot >= 1 && slot <= panduanSlotFoto.length) {
      return 'Foto $slot · ${panduanSlotFoto[slot - 1].judul}';
    }
    return 'Foto ${indeks + 1} · ${foto.namaBerkas}';
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      final cubit = _dapatkanCubit();
      return BlocConsumer<WargaLaporanCubit, WargaLaporanState>(
        bloc: cubit,
        listenWhen: (sebelum, sesudah) =>
            (!sebelum.sesiDitolak && sesudah.sesiDitolak) ||
            !identical(sebelum.detail, sesudah.detail),
        listener: (context, state) {
          if (state.sesiDitolak) {
            tanganiSesiBerakhir(context, pesan: state.pesanErrorDetail);
            return;
          }
          _sinkronkanIzinEdit(state.detail);
        },
        builder: (context, apiState) {
          final kodeTarget = widget.kodeLaporan?.trim();
          final cocokKode =
              kodeTarget == null ||
              kodeTarget.isEmpty ||
              apiState.kodeDetailAktif == kodeTarget;
          final detail = cocokKode ? apiState.detail : null;
          return _bangunDetail(
            context,
            memuat:
                apiState.memuatDetail ||
                (!cocokKode && apiState.pesanErrorDetail == null),
            galat: _galat ?? (cocokKode ? apiState.pesanErrorDetail : null),
            laporan: detail?.laporan,
            foto: detail?.foto.map((e) => e.foto).toList(growable: false) ??
                const <FotoLaporan>[],
            jenis: detail?.jenis ?? const <JenisSampah>[],
            kategori: detail?.kategori ?? '',
            namaWarga: detail?.namaPelapor ??
                (widget.namaWarga.isNotEmpty
                    ? widget.namaWarga
                    : (SesiAkun.aktif?.nama ?? '')),
            verifikasi: detail?.keputusanTerakhir ??
                (detail != null && detail.keputusan.isNotEmpty
                    ? detail.keputusan.first
                    : null),
            riwayatVerifikasi: detail?.keputusan ?? const [],
            riwayatStatus: detail?.riwayatStatus ?? const [],
            klarifikasi: detail?.klarifikasi ?? const [],
            aktivitas: detail?.aktivitas ?? const [],
            jadwal: null,
            laporanUtama: null,
            detailApi: detail,
            apiState: apiState,
            modeApi: true,
          );
        },
      );
    }

    return _bangunDetail(
      context,
      memuat: _memuat,
      galat: _galat,
      laporan: _laporan,
      foto: _foto,
      jenis: _jenis,
      kategori: _kategori,
      namaWarga: _namaWarga,
      verifikasi: _verifikasi,
      riwayatVerifikasi: _verifikasi == null ? const [] : [_verifikasi!],
      riwayatStatus: _riwayatStatus,
      klarifikasi: _klarifikasi,
      aktivitas: _aktivitas,
      jadwal: _jadwal,
      laporanUtama: _laporanUtama,
      detailApi: null,
      apiState: null,
      modeApi: false,
    );
  }

  Widget _bangunDetail(
    BuildContext context, {
    required bool memuat,
    required String? galat,
    required LaporanSampah? laporan,
    required List<FotoLaporan> foto,
    required List<JenisSampah> jenis,
    required String kategori,
    required String namaWarga,
    required Map<String, Object?>? verifikasi,
    required List<Map<String, Object?>> riwayatVerifikasi,
    required List<Map<String, Object?>> riwayatStatus,
    required List<KlarifikasiLaporan> klarifikasi,
    required List<AktivitasPengangkutan> aktivitas,
    required JadwalPengangkutan? jadwal,
    required ({String kode, String status})? laporanUtama,
    required DetailLaporanApi? detailApi,
    required WargaLaporanState? apiState,
    required bool modeApi,
  }) {
    final tema = Theme.of(context);
    final permintaanAktifApi = detailApi?.permintaanKlarifikasiAktif;
    final idPermintaan = modeApi
        ? permintaanAktifApi?.id
        : verifikasi?['id_verifikasi'] as int?;
    final permintaan = modeApi
        ? permintaanAktifApi?.kebutuhanKlarifikasi
        : verifikasi?['kebutuhan_klarifikasi'] as String?;
    final butuhKlarifikasi = modeApi
        ? (laporan != null &&
              laporan.statusPenanganan ==
                  StatusPenanganan.menungguKlarifikasi &&
              idPermintaan != null &&
              permintaan != null &&
              permintaan.trim().isNotEmpty &&
              (permintaanAktifApi!.menungguBalasan ||
                  detailApi!.adaBalasanBelumDitinjau))
        : (laporan != null &&
              idPermintaan != null &&
              permintaan != null &&
              laporan.idVerifikasiTerakhir == idPermintaan &&
              laporan.statusPenanganan ==
                  StatusPenanganan.menungguKlarifikasi);
    final klarifikasiSudahMasuk = modeApi
        ? (butuhKlarifikasi && !(permintaanAktifApi?.menungguBalasan ?? false))
        : (butuhKlarifikasi &&
              klarifikasi.any((data) => data.idPermintaan == idPermintaan));

    return KerangkaWarga(
      menuAktif: MenuWarga.riwayat,
      child: memuat
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  CircularProgressIndicator(),
                  Text('Memuat detail laporan…'),
                ],
              ),
            )
          : galat != null || laporan == null
          ? KontenWarga(
              children: [
                const JudulHalamanWarga(judul: 'Detail Laporan'),
                KeadaanGlow(
                  judul: 'Detail belum tersedia',
                  pesan: galat ?? 'Laporan tidak ditemukan.',
                  icon: Icons.error_outline,
                  aksi: OutlinedButton.icon(
                    onPressed: _muat,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Muat ulang'),
                  ),
                ),
              ],
            )
          : DefaultTabController(
              length: 2,
              initialIndex: widget.bukaAktivitas ? 1 : 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: tema.colorScheme.surface,
                    child: const TabBar(
                      tabs: [
                        Tab(text: 'Ringkasan'),
                        Tab(text: 'Penanganan'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _tabRingkasan(
                          context,
                          laporan: laporan,
                          foto: foto,
                          jenis: jenis,
                          kategori: kategori,
                          namaWarga: namaWarga,
                          laporanUtama: laporanUtama,
                          butuhKlarifikasi: butuhKlarifikasi,
                          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
                          idPermintaan: idPermintaan,
                          permintaan: permintaan,
                          klarifikasi: klarifikasi,
                          detailApi: detailApi,
                          apiState: apiState,
                          modeApi: modeApi,
                        ),
                        _tabPenanganan(
                          context,
                          laporan: laporan,
                          kategori: kategori,
                          namaWarga: namaWarga,
                          verifikasi: verifikasi,
                          riwayatVerifikasi: riwayatVerifikasi,
                          riwayatStatus: riwayatStatus,
                          klarifikasi: klarifikasi,
                          aktivitas: aktivitas,
                          jadwal: jadwal,
                          detailApi: detailApi,
                          apiState: apiState,
                          modeApi: modeApi,
                          butuhKlarifikasi: butuhKlarifikasi,
                          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
                          idPermintaan: idPermintaan,
                          permintaan: permintaan,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _headerDetail(
    BuildContext context, {
    required LaporanSampah laporan,
    required String kategori,
    required String namaWarga,
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
    required DetailLaporanApi? detailApi,
    required WargaLaporanState? apiState,
    required bool modeApi,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = laporan.kodeLaporan ?? 'Laporan';
    final status = laporan.statusPenanganan;
    final modeTerarah = modeApi && (detailApi?.modeKlarifikasiTerarah == true);
    final bagianDiminta =
        detailApi?.permintaanKlarifikasiAktif?.bagianDiminta ??
        const <String>[];
    final adaIzinInline =
        modeTerarah &&
        ((detailApi?.bolehEditAlamatWarga ?? false) ||
            (detailApi?.bolehEditFotoWarga ?? false));
    final pesanKonflikBanner =
        (!adaIzinInline && apiState?.conflictCodeKlarifikasi != null)
            ? apiState?.pesanKlarifikasiError
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        PanelGlow(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Semantics(
                        header: true,
                        child: SelectableText(
                          kode,
                          style: tema.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LabelGlow(
                            status == StatusPenanganan.baru
                                ? 'Menunggu verifikasi'
                                : status.nilaiDatabase,
                          ),
                          if (klarifikasiSudahMasuk)
                            const LabelGlow('Klarifikasi masuk'),
                        ],
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: _muat,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Muat ulang'),
                  ),
                ],
              ),
              const Divider(height: 1),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _metaRingkas(
                    context,
                    Icons.category_outlined,
                    kategori,
                  ),
                  _metaRingkas(
                    context,
                    Icons.schedule,
                    waktuWibWarga(laporan.dibuatAtUtc),
                  ),
                  _metaRingkas(
                    context,
                    Icons.person_outline,
                    namaWarga,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (butuhKlarifikasi)
          DecoratedBox(
            decoration: BoxDecoration(
              color: tema.brightness == Brightness.dark
                  ? const Color(0xFF42341F)
                  : const Color(0xFFFFF4D9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: tema.brightness == Brightness.dark
                    ? const Color(0xFF8C6B32)
                    : const Color(0xFFE6BE6A),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Icon(
                        Icons.fact_check_outlined,
                        color: tema.brightness == Brightness.dark
                            ? const Color(0xFFFFDEA1)
                            : const Color(0xFF75501C),
                      ),
                      Expanded(
                        child: Text(
                          'Permintaan Klarifikasi dari Admin',
                          style: tema.textTheme.titleMedium?.copyWith(
                            color: tema.brightness == Brightness.dark
                                ? const Color(0xFFFFDEA1)
                                : const Color(0xFF5D3E12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SelectableText(
                    permintaan!,
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: skema.onSurface,
                    ),
                  ),
                  if (bagianDiminta.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final bagian in bagianDiminta)
                          LabelGlow(BagianKlarifikasi.label(bagian)),
                      ],
                    ),
                  if (klarifikasiSudahMasuk)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        const LabelGlow('Klarifikasi masuk'),
                        Text(
                          'Balasan klarifikasi Anda sudah terkirim dan sedang '
                          'menunggu tindak lanjut Admin.',
                          style: tema.textTheme.bodySmall,
                        ),
                      ],
                    )
                  else if (adaIzinInline)
                    Text(
                      'Gunakan tombol Edit pada bagian yang diminta di bawah '
                      'ini untuk mengirim perbaikan langsung dari Detail Laporan.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    FilledButton.icon(
                      key: const ValueKey('tombol-buka-klarifikasi-warga'),
                      onPressed: () => _bukaKlarifikasi(
                        laporan,
                        idPermintaan!,
                        permintaan,
                      ),
                      icon: const Icon(Icons.reply_outlined),
                      label: const Text('Kirim Klarifikasi'),
                    ),
                ],
              ),
            ),
          ),
        if (pesanKonflikBanner != null && pesanKonflikBanner.isNotEmpty)
          DecoratedBox(
            decoration: BoxDecoration(
              color: skema.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Konflik (${apiState!.conflictCodeKlarifikasi}): $pesanKonflikBanner',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onErrorContainer,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _metaRingkas(BuildContext context, IconData ikon, String teks) {
    final tema = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Icon(ikon, size: 16, color: tema.colorScheme.primary),
        Flexible(
          child: Text(
            teks,
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabRingkasan(
    BuildContext context, {
    required LaporanSampah laporan,
    required List<FotoLaporan> foto,
    required List<JenisSampah> jenis,
    required String kategori,
    required String namaWarga,
    required ({String kode, String status})? laporanUtama,
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
    required List<KlarifikasiLaporan> klarifikasi,
    required DetailLaporanApi? detailApi,
    required WargaLaporanState? apiState,
    required bool modeApi,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = laporan.kodeLaporan ?? 'Laporan';
    final bolehEditAlamat = modeApi && (detailApi?.bolehEditAlamatWarga == true);
    final bolehEditFoto = modeApi && (detailApi?.bolehEditFotoWarga == true);
    final sedangMengirimInline = apiState?.mengirimKlarifikasi == true;
    final fieldErrorsApi =
        apiState?.fieldErrorsKlarifikasi ?? const <String, List<String>>{};
    final errorAlamat = _kumpulkanErrorBagian(
      fieldErrorsApi,
      (k) => k.contains('alamat') || k.contains('patokan'),
      _galatAlamatLokal,
    );
    final errorFoto = _kumpulkanErrorBagian(
      fieldErrorsApi,
      (k) => k.contains('foto'),
      _galatFotoLokal,
    );
    final errorLain = _kumpulkanErrorBagian(
      fieldErrorsApi,
      (k) => !k.contains('alamat') && !k.contains('patokan') && !k.contains('foto'),
      null,
    );
    final pesanErrorUmum = _galatUmumInline ??
        (errorLain.isNotEmpty
            ? errorLain.join(' ')
            : (errorAlamat.isEmpty && errorFoto.isEmpty
                  ? apiState?.pesanKlarifikasiError
                  : null));
    final tampilkanPanelKirim =
        modeApi &&
        detailApi != null &&
        (bolehEditAlamat || bolehEditFoto) &&
        (_editAlamatAktif ||
            _editFotoAktif ||
            _fotoKoreksiDraft.isNotEmpty ||
            _draftAlamatDiinisialisasi ||
            pesanErrorUmum != null ||
            apiState?.conflictCodeKlarifikasi != null);
    final fotoKoreksiTersimpan = <BuktiKlarifikasi>[
      for (final item in klarifikasi) ...item.foto,
    ];
    final ringkasanBagian = bolehEditAlamat && bolehEditFoto
        ? 'Anda dapat mengirim perbaikan alamat/patokan, foto koreksi, atau keduanya.'
        : bolehEditAlamat
        ? 'Perbaikan alamat/patokan akan dikirim ke Admin (koordinat tetap sama).'
        : 'Foto koreksi akan dikirim ke Admin terpisah dari tiga foto awal.';

    return KontenWarga(
      key: PageStorageKey('ringkasan-laporan-${widget.kodeLaporan ?? widget.idLaporan}'),
      children: [
        _headerDetail(
          context,
          laporan: laporan,
          kategori: kategori,
          namaWarga: namaWarga,
          butuhKlarifikasi: butuhKlarifikasi,
          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
          idPermintaan: idPermintaan,
          permintaan: permintaan,
          detailApi: detailApi,
          apiState: apiState,
          modeApi: modeApi,
        ),
        const SizedBox(height: 14),
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 330,
          children: [
            _panel(
              'Deskripsi laporan',
              Icons.description_outlined,
              [
                _bagian('Kategori', kategori),
                _bagian('Deskripsi kondisi sampah', laporan.deskripsiLaporan),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('Jenis sampah', style: tema.textTheme.bodySmall),
                    if (jenis.isEmpty)
                      const Text('Tidak tercatat')
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in jenis) LabelGlow(item.namaJenis),
                        ],
                      ),
                  ],
                ),
                if (laporanUtama case final utama?)
                  _bagian(
                    'Laporan utama',
                    '${utama.kode} · ${utama.status}',
                  ),
              ],
            ),
            _panel(
              'Lokasi sampah',
              Icons.location_on_outlined,
              [
                _bagian('Kecamatan', laporan.kecamatan),
                if (laporan.alamatPeta case final alamat?)
                  _bagian('Detail lokasi peta', alamat),
                _bagian('Patokan', laporan.deskripsiLokasi),
                _bagian(
                  'Koordinat pin lokasi sampah',
                  '${laporan.latitude.toStringAsFixed(6)}, '
                      '${laporan.longitude.toStringAsFixed(6)}',
                ),
                _bagian(
                  'Sumber titik lokasi',
                  laporan.metodeLokasi == MetodeLokasi.perangkat
                      ? 'Lokasi perangkat'
                      : 'Pilihan pada peta',
                ),
                _bagian(
                  'Lokasi dikonfirmasi',
                  waktuWibWarga(laporan.lokasiDikonfirmasiAtUtc),
                ),
                if (bolehEditAlamat)
                  PanelEditAlamatKlarifikasi(
                    instruksiAdmin: permintaan ?? '',
                    sedangEdit: _editAlamatAktif,
                    terkunci: sedangMengirimInline,
                    alamatController: _usulanAlamatCtrl,
                    patokanController: _usulanPatokanCtrl,
                    alamatFocusNode: _alamatFocus,
                    onBukaEdit: () => _bukaEditAlamat(laporan),
                    onTutupEdit: _tutupEditAlamat,
                    pesanError: errorAlamat,
                  ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 240,
                    child: PetaLaporan(
                      pusatAwal: LatLng(laporan.latitude, laporan.longitude),
                      titik: LatLng(laporan.latitude, laporan.longitude),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (tampilkanPanelKirim && !bolehEditFoto) ...[
          const SizedBox(height: 14),
          PanelKirimKlarifikasiInline(
            penjelasanController: _penjelasanInlineCtrl,
            sedangMengirim: sedangMengirimInline,
            onKirim: () => _kirimKlarifikasiInline(detailApi),
            pesanErrorUmum: pesanErrorUmum,
            conflictCode: apiState?.conflictCodeKlarifikasi,
            ringkasanBagian: ringkasanBagian,
          ),
        ],
        const SizedBox(height: 14),
        _panel(
          'Foto bukti laporan',
          Icons.photo_library_outlined,
          [
            Text(
              '${foto.length} foto awal tersimpan · Ketuk foto untuk melihat '
              'stempel dan rincian lokasi pengambilan secara penuh.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            if (foto.isEmpty)
              const Text('Belum ada foto bukti tersimpan.')
            else
              KisiGlow(
                lebarMinimum: 260,
                kolomMaksimal: 3,
                children: [
                  for (var i = 0; i < foto.length; i++)
                    _kartuFotoBukti(context, foto[i], i, kode),
                ],
              ),
            if (bolehEditFoto) ...[
              const Divider(height: 20),
              PanelEditFotoKlarifikasi(
                instruksiAdmin: permintaan ?? '',
                sedangEdit: _editFotoAktif,
                terkunci: sedangMengirimInline,
                memilihFoto: _memilihFotoKoreksi,
                fotoKoreksi: _fotoKoreksiDraft,
                fotoFocusNode: _fotoFocus,
                onBukaEdit: _bukaEditFoto,
                onTutupEdit: _tutupEditFoto,
                onTambahFoto: _tambahFotoKoreksi,
                onHapusFoto: _hapusFotoKoreksi,
                pesanError: errorFoto,
              ),
            ],
            if (fotoKoreksiTersimpan.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                'Foto koreksi klarifikasi (${fotoKoreksiTersimpan.length} foto)',
                style: tema.textTheme.titleSmall,
              ),
              Text(
                'Terpisah dari tiga foto laporan awal.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final bukti in fotoKoreksiTersimpan)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _lihatFotoKoreksi(bukti),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              Uint8List.fromList(bukti.bytes),
                              width: 148,
                              height: 104,
                              fit: BoxFit.cover,
                              errorBuilder: (_, error, stack) => Container(
                                width: 148,
                                height: 104,
                                alignment: Alignment.center,
                                color: skema.surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _lihatFotoKoreksi(bukti),
                          icon: const Icon(Icons.image_outlined, size: 18),
                          label: Text(bukti.nama),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
        if (tampilkanPanelKirim && bolehEditFoto) ...[
          const SizedBox(height: 14),
          PanelKirimKlarifikasiInline(
            penjelasanController: _penjelasanInlineCtrl,
            sedangMengirim: sedangMengirimInline,
            onKirim: () => _kirimKlarifikasiInline(detailApi),
            pesanErrorUmum: pesanErrorUmum,
            conflictCode: apiState?.conflictCodeKlarifikasi,
            ringkasanBagian: ringkasanBagian,
          ),
        ],
        if (modeApi &&
            (laporan.statusPenanganan == StatusPenanganan.selesai ||
                detailApi?.buktiAfter?.isFinalDisetujui == true)) ...[
          const SizedBox(height: 14),
          PanelBuktiAfterApi(
            kodeLaporan: kode,
            buktiAfter: detailApi?.buktiAfter,
            selesaiPadaUtc:
                detailApi?.buktiAfter?.selesaiPadaUtc ?? laporan.selesaiAtUtc,
            sedangMemuat: apiState?.memuatDetail ?? false,
            tampilkanStatusSelesai:
                laporan.statusPenanganan == StatusPenanganan.selesai,
            tampilkanMetrikLokasi: false,
            judul: 'Bukti Penyelesaian & Foto After',
            onMuatUlang: _muat,
          ),
        ],
      ],
    );
  }

  Widget _kartuFotoBukti(
    BuildContext context,
    FotoLaporan foto,
    int indeks,
    String kode,
  ) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final info = KeteranganFoto.dari(foto);
    final label = _labelSlot(foto, indeks);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _lihatFoto(foto, indeks, kode),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FotoBuktiBerstempel(
              foto: foto,
              kodeLaporan: kode,
              tinggi: 210,
              cacheWidth: 640,
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    label,
                    style: tema.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  LabelGlow(
                    info.sumber,
                    icon: foto.metadata?.asal == AsalFoto.kamera
                        ? Icons.photo_camera_outlined
                        : Icons.photo_library_outlined,
                  ),
                  Text(
                    info.waktu,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    info.koordinat,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _lihatFoto(foto, indeks, kode),
                      icon: const Icon(Icons.zoom_in, size: 18),
                      label: const Text('Perbesar foto'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabPenanganan(
    BuildContext context, {
    required LaporanSampah laporan,
    required String kategori,
    required String namaWarga,
    required Map<String, Object?>? verifikasi,
    required List<Map<String, Object?>> riwayatVerifikasi,
    required List<Map<String, Object?>> riwayatStatus,
    required List<KlarifikasiLaporan> klarifikasi,
    required List<AktivitasPengangkutan> aktivitas,
    required JadwalPengangkutan? jadwal,
    required DetailLaporanApi? detailApi,
    required WargaLaporanState? apiState,
    required bool modeApi,
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
  }) {
    final tema = Theme.of(context);
    return KontenWarga(
      key: PageStorageKey('penanganan-laporan-${widget.kodeLaporan ?? widget.idLaporan}'),
      children: [
        _headerDetail(
          context,
          laporan: laporan,
          kategori: kategori,
          namaWarga: namaWarga,
          butuhKlarifikasi: butuhKlarifikasi,
          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
          idPermintaan: idPermintaan,
          permintaan: permintaan,
          detailApi: detailApi,
          apiState: apiState,
          modeApi: modeApi,
        ),
        const SizedBox(height: 14),
        if (modeApi) ...[
          const PanelGlow(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'Informasi integrasi server',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Verifikasi Admin dan balasan klarifikasi Warga terhubung '
                  'langsung ke server. Penjadwalan dan progres pengangkutan '
                  'Petugas akan diintegrasikan pada tahap berikutnya.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 325,
          children: [
            _panel('Verifikasi Admin', Icons.fact_check_outlined, [
              if (verifikasi != null) ...[
                LabelGlow('${verifikasi['hasil_tampil']}'),
                if (((verifikasi['alasan'] as String?) ?? '').isNotEmpty)
                  SelectableText('${verifikasi['alasan']}'),
                if (verifikasi['kebutuhan_klarifikasi'] != null &&
                    '${verifikasi['kebutuhan_klarifikasi']}'.trim().isNotEmpty)
                  SelectableText(
                    'Kebutuhan klarifikasi · ${verifikasi['kebutuhan_klarifikasi']}',
                  ),
                if (verifikasi['terapkan_usulan_lokasi'] == true)
                  const LabelGlow(
                    'Usulan lokasi diterapkan',
                    icon: Icons.where_to_vote_outlined,
                  ),
                if (verifikasi['terapkan_perbaikan_alamat'] == true)
                  const LabelGlow(
                    'Perbaikan alamat diterapkan',
                    icon: Icons.home_work_outlined,
                  ),
                Text('Pemeriksa · ${verifikasi['nama_admin']}'),
                Text(
                  waktuWibWarga(
                    DateTime.parse(verifikasi['diperiksa_at_utc'] as String),
                  ),
                  style: tema.textTheme.bodySmall,
                ),
                if (riwayatVerifikasi.length > 1) ...[
                  const Divider(height: 12),
                  Text(
                    'Riwayat verifikasi (${riwayatVerifikasi.length} putaran)',
                    style: tema.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final item in riwayatVerifikasi.skip(1))
                    Text(
                      '• ${item['hasil_tampil']} (${item['nama_admin']}, '
                      '${waktuWibWarga(DateTime.parse(item['diperiksa_at_utc'] as String))})'
                      '${((item['alasan'] as String?) ?? '').isEmpty ? '' : ' — ${item['alasan']}'}',
                      style: tema.textTheme.bodySmall,
                    ),
                ],
              ] else
                const Text(
                  'Laporan sedang menunggu verifikasi dari admin.',
                ),
              if (laporan.diterimaAtUtc case final waktu?)
                _bagian('Diterima', waktuWibWarga(waktu)),
              if (laporan.selesaiAtUtc case final waktu?)
                _bagian('Selesai', waktuWibWarga(waktu)),
            ]),
            _panel('Jadwal Pengangkutan', Icons.event_outlined, [
              if (modeApi && detailApi?.jadwalAktif != null) ...[
                LabelGlow(detailApi!.jadwalAktif!.status),
                _bagian('Waktu penanganan', detailApi.jadwalAktif!.rentangWaktuWib),
              ] else if (jadwal != null) ...[
                LabelGlow(jadwal.status),
                _bagian('Mulai', waktuWibWarga(jadwal.mulaiUtc)),
                _bagian(
                  'Perkiraan selesai',
                  waktuWibWarga(jadwal.selesaiUtc),
                ),
              ] else
                const Text('Jadwal pengangkutan belum tersedia.'),
            ]),
          ],
        ),
        for (final data in klarifikasi) ...[
          const SizedBox(height: 12),
          KartuRiwayatKlarifikasi(klarifikasi: data),
        ],
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            'Aktivitas pengangkutan',
            style: tema.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 10),
        if (aktivitas.isEmpty)
          const PanelGlow(
            child: Text('Belum ada aktivitas pengangkutan.'),
          ),
        for (final item in aktivitas)
          KartuAktivitasPengangkutan(aktivitas: item),
        const SizedBox(height: 20),
        _panel('Riwayat status laporan', Icons.timeline, [
          if (riwayatStatus.isEmpty)
            const Text('Belum ada perubahan status.'),
          for (final item in riwayatStatus)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.adjust,
                color: tema.colorScheme.primary,
              ),
              title: Text(
                "${item['status_lama'] ?? 'Laporan dikirim'} → ${item['status_baru']}",
              ),
              subtitle: Text(
                waktuWibWarga(
                  DateTime.parse(item['diubah_at_utc'] as String),
                ),
              ),
            ),
        ]),
      ],
    );
  }

  void _lihatFoto(FotoLaporan foto, int indeks, String kode) {
    final info = KeteranganFoto.dari(foto);
    final label = _labelSlot(foto, indeks);
    showDialog<void>(
      context: context,
      builder: (context) {
        final ukuran = MediaQuery.sizeOf(context);
        final tema = Theme.of(context);
        return AlertDialog(
          title: Text(label),
          content: SizedBox(
            width: (ukuran.width - 48).clamp(260, 720).toDouble(),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      child: FotoBuktiBerstempel(
                        foto: foto,
                        kodeLaporan: kode,
                        tinggi: (ukuran.height * .42)
                            .clamp(200, 380)
                            .toDouble(),
                        fit: BoxFit.contain,
                        lengkap: true,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      LabelGlow(info.sumber),
                      LabelGlow(kode, icon: Icons.tag),
                    ],
                  ),
                  _rincianDialog(tema, 'Waktu pengambilan (WIB)', info.waktu),
                  _rincianDialog(
                    tema,
                    'Koordinat pengambilan',
                    info.koordinat,
                  ),
                  _rincianDialog(
                    tema,
                    'Keterangan lokasi pengambilan',
                    info.keterangan,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TombolUnduhFotoBukti(foto: foto, kodeLaporan: kode),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup foto'),
            ),
          ],
        );
      },
    );
  }

  Widget _rincianDialog(ThemeData tema, String judul, String isi) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 2,
    children: [
      Text(judul, style: tema.textTheme.bodySmall),
      SelectableText(isi, style: tema.textTheme.bodyMedium),
    ],
  );

  Widget _panel(String judul, IconData icon, List<Widget> isi) => PanelGlow(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 11,
      children: [
        Row(
          spacing: 10,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  judul,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
          ],
        ),
        ...isi,
      ],
    ),
  );

  Widget _bagian(String judul, String isi) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      Text(judul, style: Theme.of(context).textTheme.bodySmall),
      SelectableText(isi),
    ],
  );
}
