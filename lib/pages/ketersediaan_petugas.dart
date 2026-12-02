import 'package:flutter/material.dart';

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
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Pilih hari',
                              style: tema.textTheme.titleMedium,
                            ),
                            LabelGlow(
                              '$_totalSlotMingguan slot / minggu',
                              icon: Icons.event_available_outlined,
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final hari in HariKetersediaan.values)
                              _TombolHari(
                                hari: hari,
                                aktif: hari == _hariAktif,
                                jumlahSlot: _pilihan[hari]!.length,
                                berubah: _hariBerubah(hari),
                                onTap: () => setState(() => _hariAktif = hari),
                              ),
                          ],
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
}

class _TombolHari extends StatelessWidget {
  const _TombolHari({
    required this.hari,
    required this.aktif,
    required this.jumlahSlot,
    required this.berubah,
    required this.onTap,
  });

  final HariKetersediaan hari;
  final bool aktif;
  final int jumlahSlot;
  final bool berubah;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final label = jumlahSlot > 0 ? '${hari.nama} ($jumlahSlot)' : hari.nama;
    return Semantics(
      button: true,
      selected: aktif,
      label:
          '${hari.nama}, $jumlahSlot slot terpilih${berubah ? ', belum disimpan' : ''}',
      child: Material(
        color: aktif
            ? skema.primary
            : jumlahSlot > 0
            ? skema.primaryContainer
            : skema.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: aktif
                        ? skema.onPrimary
                        : jumlahSlot > 0
                        ? skema.onPrimaryContainer
                        : skema.onSurface,
                  ),
                ),
                if (berubah)
                  const Icon(
                    Icons.circle,
                    size: 8,
                    color: Color(0xFFFD691F),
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
