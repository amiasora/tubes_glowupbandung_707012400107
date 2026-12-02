import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../cubit/buat_laporan_cubit.dart' show BuatLaporanCubit;
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_pengangkutan.dart';
import '../models/penanganan_laporan.dart';
import '../services/layanan_kamera.dart';
import '../services/pemeriksaan_foto.dart';
import '../services/sesi_akun.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/stempel_foto.dart';
import 'kamera_foto.dart';

typedef PembukaKameraSelesai =
    Future<HasilKamera?> Function(BuildContext context);

typedef PenyimpanBuktiSelesai =
    Future<void> Function({
      required int idJadwal,
      required int idPetugas,
      required String catatan,
      required String kunciKirim,
      required FotoLaporan foto,
    });

/// Alur penyelesaian pengangkutan untuk Koordinator:
/// Selesaikan Pengangkutan -> Ambil Foto Bukti -> Pratinjau -> Kirim.
class HalamanSelesaiPengangkutan extends StatefulWidget {
  const HalamanSelesaiPengangkutan({
    super.key,
    required this.akun,
    required this.idJadwal,
    required this.kodeLaporan,
    required this.lokasiTugas,
    this.pembukaKamera,
    this.layananPosisi = const LayananPosisiPerangkat(),
    this.cariKeterangan = cariKeteranganLokasiFoto,
    this.penyimpan,
    this.sekarang,
  });

  final AkunAktif akun;
  final int idJadwal;
  final String kodeLaporan;
  final String lokasiTugas;
  final PembukaKameraSelesai? pembukaKamera;
  final LayananPosisiPengambilan layananPosisi;
  final Future<String?> Function(double latitude, double longitude)
  cariKeterangan;
  final PenyimpanBuktiSelesai? penyimpan;
  final DateTime Function()? sekarang;

  @override
  State<HalamanSelesaiPengangkutan> createState() =>
      _HalamanSelesaiPengangkutanState();
}

class _HalamanSelesaiPengangkutanState
    extends State<HalamanSelesaiPengangkutan> {
  final _catatan = TextEditingController();
  final _kunci =
      'selesai-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';

  FotoLaporan? _foto;
  bool _membukaKamera = false;
  bool _memprosesFoto = false;
  bool _memuatLokasi = false;
  bool _menyimpan = false;
  String? _pesanLokasi;
  String? _galatFoto;
  String? _galatKirim;
  int _nomorProses = 0;

  bool get _sibuk =>
      _membukaKamera || _memprosesFoto || _memuatLokasi || _menyimpan;

  DateTime _waktuSekarang() => (widget.sekarang ?? DateTime.now)().toUtc();

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<HasilKamera?> _bukaKameraBawaan(BuildContext context) =>
      Navigator.of(context).push<HasilKamera>(
        MaterialPageRoute(
          builder: (_) => HalamanKameraFoto(
            slot: 1,
            layananPosisi: widget.layananPosisi,
            judulKhusus: 'Bukti Selesai · ${widget.kodeLaporan}',
            panduanKhusus:
                'Ambil satu foto kondisi lokasi setelah sampah selesai '
                'diangkut.',
            awalanNamaBerkas: 'gub_selesai',
          ),
        ),
      );

  Future<void> _ambilFoto() async {
    if (_sibuk) return;
    setState(() {
      _membukaKamera = true;
      _galatFoto = null;
      _galatKirim = null;
    });
    HasilKamera? hasil;
    try {
      hasil = await (widget.pembukaKamera ?? _bukaKameraBawaan)(context);
    } finally {
      if (mounted) setState(() => _membukaKamera = false);
    }
    if (!mounted || hasil == null) return;
    await _siapkanFoto(hasil);
  }

  Future<void> _siapkanFoto(HasilKamera hasil) async {
    final nomor = ++_nomorProses;
    setState(() {
      _memprosesFoto = true;
      _galatFoto = null;
      _pesanLokasi = null;
      _galatKirim = null;
    });
    try {
      final lokasiMenunggu = hasil.lokasi.timeout(
        const Duration(seconds: 20),
        onTimeout: () => (posisi: null, alasan: AlasanPosisiGagal.habisWaktu),
      );
      final foto = await PemeriksaanFoto.siapkan(
        namaBerkas: hasil.namaBerkas,
        bytes: hasil.bytes,
        batasMasukanByte: BuatLaporanCubit.batasMasukanKameraByte,
      );
      final lokasi = await lokasiMenunggu;

      final posisi = lokasi.posisi;
      final selisih = posisi?.waktuUtc.difference(hasil.diambilAtUtc).abs();
      final posisiSah =
          posisi != null && selisih! <= BuatLaporanCubit.toleransiPosisi;
      final alasan = posisiSah
          ? null
          : (lokasi.alasan ??
                (posisi == null
                    ? AlasanPosisiGagal.tidakTersedia
                    : AlasanPosisiGagal.kedaluwarsa));
      final keterangan = posisiSah
          ? await widget.cariKeterangan(posisi.latitude, posisi.longitude)
          : null;

      final lengkap = PemeriksaanFoto.denganMetadata(
        foto,
        MetadataPengambilan.kamera(
          slot: 1,
          diambilAtUtc: hasil.diambilAtUtc,
          latitude: posisiSah ? posisi.latitude : null,
          longitude: posisiSah ? posisi.longitude : null,
          akurasiMeter: posisiSah ? posisi.akurasiMeter : null,
          keteranganLokasi: keterangan,
        ),
      );
      if (!mounted || nomor != _nomorProses) return;
      setState(() {
        _foto = lengkap;
        _memprosesFoto = false;
        _pesanLokasi = alasan?.pesan;
        _galatFoto = null;
      });
    } catch (galat) {
      if (!mounted || nomor != _nomorProses) return;
      setState(() {
        _memprosesFoto = false;
        _galatFoto = galat is FormatException
            ? galat.message
            : 'Foto belum dapat disiapkan. Ambil ulang foto bukti.';
      });
    }
  }

  Future<void> _cobaLagiLokasi() async {
    final foto = _foto;
    final meta = foto?.metadata;
    if (_sibuk ||
        foto == null ||
        meta == null ||
        meta.asal != AsalFoto.kamera ||
        meta.lokasiTersedia) {
      return;
    }

    final diambil = meta.diambilAtUtc!;
    if (_waktuSekarang().difference(diambil) >
        BuatLaporanCubit.batasCobaLagiLokasi) {
      setState(() {
        _pesanLokasi =
            'Waktu jepretan sudah terlalu lama untuk mencatat lokasi. '
            'Ambil ulang foto bukti.';
      });
      return;
    }

    final nomor = ++_nomorProses;
    setState(() {
      _memuatLokasi = true;
      _pesanLokasi = null;
    });
    try {
      final lokasi = await widget.layananPosisi.cari();
      final posisi = lokasi.posisi;
      if (!mounted || nomor != _nomorProses) return;
      if (posisi == null) {
        setState(() {
          _memuatLokasi = false;
          _pesanLokasi = (lokasi.alasan ?? AlasanPosisiGagal.tidakTersedia)
              .pesan;
        });
        return;
      }
      final keterangan = await widget.cariKeterangan(
        posisi.latitude,
        posisi.longitude,
      );
      if (!mounted || nomor != _nomorProses) return;
      final diperbarui = PemeriksaanFoto.denganMetadata(
        foto,
        MetadataPengambilan.kamera(
          slot: 1,
          diambilAtUtc: diambil,
          latitude: posisi.latitude,
          longitude: posisi.longitude,
          akurasiMeter: posisi.akurasiMeter,
          keteranganLokasi: keterangan,
        ),
      );
      setState(() {
        _foto = diperbarui;
        _memuatLokasi = false;
        _pesanLokasi = null;
      });
    } catch (_) {
      if (!mounted || nomor != _nomorProses) return;
      setState(() {
        _memuatLokasi = false;
        _pesanLokasi = AlasanPosisiGagal.tidakTersedia.pesan;
      });
    }
  }

  Future<void> _kirim() async {
    final foto = _foto;
    if (_sibuk || foto == null || !identical(SesiAkun.aktif, widget.akun)) {
      return;
    }
    setState(() {
      _menyimpan = true;
      _galatKirim = null;
    });
    try {
      final simpan =
          widget.penyimpan ??
          ({
            required int idJadwal,
            required int idPetugas,
            required String catatan,
            required String kunciKirim,
            required FotoLaporan foto,
          }) => DatabaseHelper.instance.simpanAktivitasPengangkutan(
            idJadwal: idJadwal,
            idPetugas: idPetugas,
            tahap: TahapPengangkutan.selesai,
            catatan: catatan,
            kunciKirim: kunciKirim,
            foto: [foto],
          );

      await simpan(
        idJadwal: widget.idJadwal,
        idPetugas: widget.akun.id,
        catatan: _catatan.text,
        kunciKirim: _kunci,
        foto: foto,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on GalatJadwal catch (e) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galatKirim = e.pesan;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galatKirim =
            'Bukti selesai belum tersimpan. Status tugas tidak berubah; '
            'coba kirim lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final foto = _foto;
    final info = foto == null ? null : KeteranganFoto.dari(foto);

    return PopScope(
      canPop: !_menyimpan,
      child: KerangkaPeran(
        peran: PeranAkun.petugas,
        ruteAktif: '/petugas/jadwal',
        menu: const {'/': 'Dashboard'},
        navigasiAktif: !_menyimpan,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: KontenWarga(
                maxLebar: 880,
                children: [
                  JudulHalamanWarga(
                    judul: 'Selesaikan Pengangkutan',
                    deskripsi: '${widget.kodeLaporan} · ${widget.lokasiTugas}',
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _BadgeLangkah(
                        label: '1 · Ambil Foto Bukti',
                        selesai: foto != null,
                        aktif: foto == null,
                      ),
                      _BadgeLangkah(
                        label: '2 · Pratinjau & Stempel',
                        selesai: false,
                        aktif: foto != null && !_menyimpan,
                      ),
                      _BadgeLangkah(
                        label: '3 · Kirim',
                        selesai: false,
                        aktif: _menyimpan,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_memprosesFoto)
                    const PanelGlow(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          LinearProgressIndicator(
                            semanticsLabel: 'Menyiapkan foto bukti selesai',
                          ),
                          Text(
                            'Menyiapkan foto bukti dan membaca lokasi pengambilan…',
                          ),
                        ],
                      ),
                    )
                  else if (foto == null)
                    PanelGlow(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Row(
                            spacing: 10,
                            children: [
                              Icon(
                                Icons.photo_camera_outlined,
                                color: skema.primary,
                              ),
                              Expanded(
                                child: Text(
                                  'Ambil Foto Bukti Kondisi Lokasi',
                                  style: tema.textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const Text(
                            'Wajib mengambil satu foto langsung dari kamera '
                            'yang memperlihatkan lokasi setelah sampah selesai '
                            'diangkut. Waktu WIB, koordinat pengambilan, dan '
                            'nomor GUB akan tampil pada stempel pratinjau.',
                          ),
                          if (_galatFoto case final pesan?)
                            _KotakGalat(pesan: pesan),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(220, 50),
                            ),
                            onPressed: _sibuk ? null : _ambilFoto,
                            icon: Icon(
                              _membukaKamera
                                  ? Icons.hourglass_top
                                  : Icons.photo_camera_outlined,
                            ),
                            label: Text(
                              _membukaKamera
                                  ? 'Membuka kamera…'
                                  : 'Ambil Foto Bukti',
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    PanelGlow(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Pratinjau Bukti Selesai',
                                style: tema.textTheme.titleMedium,
                              ),
                              const LabelGlow(
                                'Kamera',
                                icon: Icons.photo_camera_outlined,
                              ),
                            ],
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: FotoBuktiBerstempel(
                              foto: foto,
                              kodeLaporan: widget.kodeLaporan,
                              tinggi: MediaQuery.sizeOf(context).width < 640
                                  ? 240
                                  : 320,
                              fit: BoxFit.contain,
                              lengkap: true,
                            ),
                          ),
                          if (_memuatLokasi)
                            const LinearProgressIndicator(
                              semanticsLabel: 'Mencari lokasi pengambilan',
                            ),
                          if (info != null) ...[
                            _BarisInfo(Icons.schedule, 'Dijepret ${info.waktu}'),
                            if (info.lokasiTersedia) ...[
                              _BarisInfo(Icons.my_location, info.koordinat),
                              _BarisInfo(Icons.place_outlined, info.keterangan),
                            ] else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 6,
                                children: [
                                  const _BarisInfo(
                                    Icons.location_off_outlined,
                                    'Lokasi pengambilan belum tersedia',
                                  ),
                                  if (_pesanLokasi case final pesan?)
                                    Text(
                                      pesan,
                                      style: tema.textTheme.bodySmall,
                                    ),
                                  OutlinedButton.icon(
                                    onPressed: _sibuk ? null : _cobaLagiLokasi,
                                    icon: const Icon(Icons.refresh, size: 18),
                                    label: const Text('Coba lagi'),
                                  ),
                                ],
                              ),
                          ],
                          if (_galatFoto case final pesan?)
                            _KotakGalat(pesan: pesan),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(160, 48),
                              ),
                              onPressed: _sibuk ? null : _ambilFoto,
                              icon: const Icon(Icons.cameraswitch_outlined),
                              label: const Text('Ambil Ulang'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    PanelGlow(
                      padding: const EdgeInsets.all(18),
                      child: TextField(
                        controller: _catatan,
                        enabled: !_menyimpan,
                        maxLength: 2000,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Catatan penyelesaian (opsional)',
                          hintText:
                              'Misalnya: Sampah seluruhnya sudah diangkut dan '
                              'area trotoar kembali bersih.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
            _barKirim(context),
          ],
        ),
      ),
    );
  }

  Widget _barKirim(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final siapKirim = _foto != null && !_sibuk;

    final (ikon, teks, warna) = _menyimpan
        ? (
            Icons.cloud_upload_outlined,
            'Menyimpan bukti dan menyelesaikan pengangkutan…',
            skema.onSurface,
          )
        : _galatKirim != null
        ? (Icons.error_outline, _galatKirim!, skema.error)
        : _foto == null
        ? (
            Icons.info_outline,
            'Ambil satu foto kamera kondisi lokasi setelah sampah diangkut.',
            skema.onSurfaceVariant,
          )
        : (
            Icons.check_circle,
            'Foto bukti siap dikirim untuk menyelesaikan ${widget.kodeLaporan}.',
            skema.primary,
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
              constraints: const BoxConstraints(maxWidth: 880),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: LayoutBuilder(
                  builder: (context, batas) {
                    final pesan = Semantics(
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
                    final tombol = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(100, 48),
                          ),
                          onPressed: _menyimpan
                              ? null
                              : () => Navigator.maybePop(context, false),
                          child: const Text('Batal'),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(190, 48),
                            backgroundColor: skema.primary,
                            foregroundColor: skema.onPrimary,
                            iconColor: skema.onPrimary,
                            disabledBackgroundColor: skema.onSurface.withValues(
                              alpha: 0.12,
                            ),
                            disabledForegroundColor: skema.onSurface.withValues(
                              alpha: 0.45,
                            ),
                          ),
                          onPressed: siapKirim ? _kirim : null,
                          icon: _menyimpan
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  _galatKirim != null
                                      ? Icons.refresh
                                      : Icons.send_outlined,
                                ),
                          label: Text(
                            _menyimpan
                                ? 'Mengirim…'
                                : _galatKirim != null
                                ? 'Coba Kirim Lagi'
                                : 'Kirim',
                          ),
                        ),
                      ],
                    );
                    if (batas.maxWidth >= 640) {
                      return Row(
                        spacing: 16,
                        children: [Expanded(child: pesan), tombol],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [pesan, tombol],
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

class _BadgeLangkah extends StatelessWidget {
  const _BadgeLangkah({
    required this.label,
    required this.selesai,
    required this.aktif,
  });

  final String label;
  final bool selesai;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final latar = selesai
        ? skema.primary
        : aktif
        ? skema.primaryContainer
        : skema.surfaceContainerHigh;
    final warna = selesai
        ? skema.onPrimary
        : aktif
        ? skema.onPrimaryContainer
        : skema.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(
              selesai
                  ? Icons.check_circle
                  : aktif
                  ? Icons.adjust
                  : Icons.radio_button_unchecked,
              size: 16,
              color: warna,
            ),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: warna,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarisInfo extends StatelessWidget {
  const _BarisInfo(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(ikon, size: 17, color: tema.colorScheme.primary),
        Expanded(child: Text(teks, style: tema.textTheme.bodySmall)),
      ],
    );
  }
}

class _KotakGalat extends StatelessWidget {
  const _KotakGalat({required this.pesan});

  final String pesan;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Icon(Icons.error_outline, color: skema.onErrorContainer),
            Expanded(
              child: Text(
                pesan,
                style: TextStyle(color: skema.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
