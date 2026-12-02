import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../cubit/buat_laporan_cubit.dart' show panduanSlotFoto;
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_pengangkutan.dart';
import '../models/klarifikasi_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/penanganan_laporan.dart';
import '../models/referensi_laporan.dart';
import '../models/titik_laporan.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/stempel_foto.dart';
import 'buat_laporan.dart';
import 'jadwal_operasional.dart' show KartuAktivitasPengangkutan;
import 'klarifikasi_warga.dart';
import 'pilih_lokasi_laporan.dart';

class RiwayatLaporan extends StatefulWidget {
  const RiwayatLaporan({super.key, this.idWarga = 1});
  final int idWarga;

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

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat({bool tampilkanMuat = false}) async {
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
          idLaporan: item.idLaporan!,
          idWarga: widget.idWarga,
          namaWarga: _nama,
        ),
      ),
    );
    if (mounted) await _muat();
  }

  Future<void> _pilihTanggal(bool awal) async {
    final sekarang = DateTime.now().toUtc().add(const Duration(hours: 7));
    final pilihan = await showDatePicker(
      context: context,
      initialDate:
          (awal ? _awalPilihan : _akhirPilihan) ??
          DateTime(sekarang.year, sekarang.month, sekarang.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(sekarang.year + 10, 12, 31),
      helpText: awal ? 'Tanggal awal (WIB)' : 'Tanggal akhir (WIB)',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || pilihan == null) return;
    setState(() {
      if (awal) {
        _awalPilihan = pilihan;
      } else {
        _akhirPilihan = pilihan;
      }
      _galatFilter = null;
    });
  }

  void _terapkanFilter() {
    final awal = _awalPilihan;
    final akhir = _akhirPilihan;
    if (awal != null && akhir != null && akhir.isBefore(awal)) {
      setState(
        () => _galatFilter =
            'Tanggal akhir harus sama atau setelah tanggal awal.',
      );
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

  List<LaporanSampah> get _hasilFilter {
    final awal = _awalAktif;
    final akhir = _akhirAktif;
    final mulaiUtc = awal == null
        ? null
        : DateTime.utc(
            awal.year,
            awal.month,
            awal.day,
          ).subtract(const Duration(hours: 7));
    final sebelumUtc = akhir == null
        ? null
        : DateTime.utc(
            akhir.year,
            akhir.month,
            akhir.day + 1,
          ).subtract(const Duration(hours: 7));
    return _semua
        .where((item) {
          if (_statusAktif != null && item.statusPenanganan != _statusAktif) {
            return false;
          }
          if (mulaiUtc != null && item.dibuatAtUtc.isBefore(mulaiUtc)) {
            return false;
          }
          if (sebelumUtc != null && !item.dibuatAtUtc.isBefore(sebelumUtc)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasilFilter;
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
          if (_memuat)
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
          else if (_galat case final galat?)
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
                                status.nilaiDatabase,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (nilai) =>
                            setState(() => _statusPilihan = nilai),
                      ),
                      _kolomTanggal(
                        'Tanggal awal',
                        _awalPilihan,
                        () => _pilihTanggal(true),
                      ),
                      _kolomTanggal(
                        'Tanggal akhir',
                        _akhirPilihan,
                        () => _pilihTanggal(false),
                      ),
                    ],
                  ),
                  Text(
                    'Tanggal pengiriman dalam WIB, termasuk kedua batas tanggal.',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                  if (_galatFilter case final galat?)
                    Row(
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
                            galat,
                            style: TextStyle(color: skema.error),
                          ),
                        ),
                      ],
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _terapkanFilter,
                        icon: const Icon(Icons.filter_list),
                        label: const Text('Terapkan Filter'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _resetFilter,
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
                        '${hasil.length} dari ${_semua.length} laporan',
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
            if (_semua.isEmpty)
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
                    'Tidak ditemukan laporan untuk kriteria status atau '
                    'rentang tanggal yang dipilih.',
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
      bagian.add('Status: ${status.nilaiDatabase}');
    }
    if (_awalAktif case final awal?) {
      bagian.add('Dari ${tanggalWarga(awal)}');
    }
    if (_akhirAktif case final akhir?) {
      bagian.add('Sampai ${tanggalWarga(akhir)}');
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

  Widget _kolomTanggal(String label, DateTime? tanggal, VoidCallback pilih) =>
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: pilih,
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            minimumSize: const Size(48, 51),
          ),
          icon: const Icon(Icons.calendar_today_outlined, size: 17),
          label: Text(
            tanggal == null ? label : '$label · ${tanggalWarga(tanggal)}',
          ),
        ),
      );
}

class DetailLaporanTersimpan extends StatefulWidget {
  const DetailLaporanTersimpan({
    super.key,
    required this.idLaporan,
    this.idWarga = 1,
    this.namaWarga = '',
    this.bukaAktivitas = false,
  });

  final int idLaporan;
  final int idWarga;
  final String namaWarga;
  final bool bukaAktivitas;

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

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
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
    final laporan = _laporan;
    final tema = Theme.of(context);
    final idPermintaan = _verifikasi?['id_verifikasi'] as int?;
    final permintaan = _verifikasi?['kebutuhan_klarifikasi'] as String?;
    final butuhKlarifikasi =
        laporan != null &&
        idPermintaan != null &&
        permintaan != null &&
        laporan.idVerifikasiTerakhir == idPermintaan &&
        laporan.statusPenanganan == StatusPenanganan.menungguKlarifikasi;
    final klarifikasiSudahMasuk =
        butuhKlarifikasi &&
        _klarifikasi.any((data) => data.idPermintaan == idPermintaan);

    return KerangkaWarga(
      menuAktif: MenuWarga.riwayat,
      child: _memuat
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
          : _galat != null || laporan == null
          ? KontenWarga(
              children: [
                const JudulHalamanWarga(judul: 'Detail Laporan'),
                KeadaanGlow(
                  judul: 'Detail belum tersedia',
                  pesan: _galat ?? 'Laporan tidak ditemukan.',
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
                          butuhKlarifikasi: butuhKlarifikasi,
                          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
                          idPermintaan: idPermintaan,
                          permintaan: permintaan,
                        ),
                        _tabPenanganan(
                          context,
                          laporan: laporan,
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
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = laporan.kodeLaporan ?? 'Laporan';
    final status = laporan.statusPenanganan;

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
                    _kategori,
                  ),
                  _metaRingkas(
                    context,
                    Icons.schedule,
                    waktuWibWarga(laporan.dibuatAtUtc),
                  ),
                  _metaRingkas(
                    context,
                    Icons.person_outline,
                    _namaWarga,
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
                  if (klarifikasiSudahMasuk)
                    const LabelGlow('Klarifikasi masuk')
                  else
                    FilledButton.icon(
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
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = laporan.kodeLaporan ?? 'Laporan';
    return KontenWarga(
      key: PageStorageKey('ringkasan-laporan-${widget.idLaporan}'),
      children: [
        _headerDetail(
          context,
          laporan: laporan,
          butuhKlarifikasi: butuhKlarifikasi,
          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
          idPermintaan: idPermintaan,
          permintaan: permintaan,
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
                _bagian('Kategori', _kategori),
                _bagian('Deskripsi kondisi sampah', laporan.deskripsiLaporan),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('Jenis sampah', style: tema.textTheme.bodySmall),
                    if (_jenis.isEmpty)
                      const Text('Tidak tercatat')
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in _jenis) LabelGlow(item.namaJenis),
                        ],
                      ),
                  ],
                ),
                if (_laporanUtama case final utama?)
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
        const SizedBox(height: 14),
        _panel(
          'Foto bukti laporan',
          Icons.photo_library_outlined,
          [
            Text(
              '${_foto.length} foto tersimpan · Ketuk foto untuk melihat '
              'stempel dan rincian lokasi pengambilan secara penuh.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            if (_foto.isEmpty)
              const Text('Belum ada foto bukti tersimpan.')
            else
              KisiGlow(
                lebarMinimum: 260,
                kolomMaksimal: 3,
                children: [
                  for (var i = 0; i < _foto.length; i++)
                    _kartuFotoBukti(context, _foto[i], i, kode),
                ],
              ),
          ],
        ),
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
    required bool butuhKlarifikasi,
    required bool klarifikasiSudahMasuk,
    required int? idPermintaan,
    required String? permintaan,
  }) {
    final tema = Theme.of(context);
    return KontenWarga(
      key: PageStorageKey('penanganan-laporan-${widget.idLaporan}'),
      children: [
        _headerDetail(
          context,
          laporan: laporan,
          butuhKlarifikasi: butuhKlarifikasi,
          klarifikasiSudahMasuk: klarifikasiSudahMasuk,
          idPermintaan: idPermintaan,
          permintaan: permintaan,
        ),
        const SizedBox(height: 14),
        KisiGlow(
          kolomMaksimal: 2,
          lebarMinimum: 325,
          children: [
            _panel('Verifikasi Admin', Icons.fact_check_outlined, [
              if (_verifikasi case final verifikasi?) ...[
                LabelGlow('${verifikasi['hasil_tampil']}'),
                SelectableText('${verifikasi['alasan']}'),
                Text('Pemeriksa · ${verifikasi['nama_admin']}'),
                Text(
                  waktuWibWarga(
                    DateTime.parse(verifikasi['diperiksa_at_utc'] as String),
                  ),
                  style: tema.textTheme.bodySmall,
                ),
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
              if (_jadwal case final jadwal?) ...[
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
        for (final data in _klarifikasi) ...[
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
        if (_aktivitas.isEmpty)
          const PanelGlow(
            child: Text('Belum ada aktivitas pengangkutan.'),
          ),
        for (final aktivitas in _aktivitas)
          KartuAktivitasPengangkutan(aktivitas: aktivitas),
        const SizedBox(height: 20),
        _panel('Riwayat status laporan', Icons.timeline, [
          if (_riwayatStatus.isEmpty)
            const Text('Belum ada perubahan status.'),
          for (final item in _riwayatStatus)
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
