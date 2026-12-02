import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../cubit/buat_laporan_cubit.dart' show panduanSlotFoto, jumlahSlotFoto;
import '../services/layanan_kamera.dart';

/// Halaman kamera langsung untuk satu slot foto laporan. Mengembalikan
/// [HasilKamera] atau null jika Warga membatalkan.
///
/// Pencarian posisi dimulai ketika halaman dibuka, sehingga permintaan izin
/// lokasi berjalan bersamaan dengan pratinjau kamera.
class HalamanKameraFoto extends StatefulWidget {
  const HalamanKameraFoto({
    super.key,
    required this.slot,
    this.layananPosisi = const LayananPosisiPerangkat(),
    this.judulKhusus,
    this.panduanKhusus,
    this.awalanNamaBerkas,
  });

  final int slot;
  final LayananPosisiPengambilan layananPosisi;
  final String? judulKhusus;
  final String? panduanKhusus;
  final String? awalanNamaBerkas;

  @override
  State<HalamanKameraFoto> createState() => _HalamanKameraFotoState();
}

class _HalamanKameraFotoState extends State<HalamanKameraFoto> {
  CameraController? _kontrol;
  late final Future<LokasiPengambilan> _lokasi = widget.layananPosisi.cari();
  bool _memuat = true;
  bool _mengambil = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    unawaited(_siapkan());
  }

  @override
  void dispose() {
    unawaited(_kontrol?.dispose());
    super.dispose();
  }

  Future<void> _siapkan() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    final lama = _kontrol;
    _kontrol = null;
    await lama?.dispose();
    try {
      final daftar = await availableCameras();
      if (daftar.isEmpty) {
        throw CameraException('noCamera', 'Kamera tidak ditemukan.');
      }
      final pilihan = daftar.firstWhere(
        (kamera) => kamera.lensDirection == CameraLensDirection.back,
        orElse: () => daftar.first,
      );
      final kontrol = CameraController(
        pilihan,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await kontrol.initialize();
      if (!mounted) {
        await kontrol.dispose();
        return;
      }
      setState(() {
        _kontrol = kontrol;
        _memuat = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final ditolak = e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _memuat = false;
        _galat = ditolak
            ? 'Izin kamera ditolak. Izinkan akses kamera pada browser atau '
                  'pengaturan perangkat, lalu coba lagi.'
            : e.code == 'noCamera'
            ? 'Kamera tidak ditemukan di perangkat ini.'
            : 'Kamera belum dapat dibuka. Tutup aplikasi lain yang memakai '
                  'kamera, lalu coba lagi.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = 'Kamera belum dapat dibuka. Coba lagi.';
      });
    }
  }

  Future<void> _ambil() async {
    final kontrol = _kontrol;
    if (kontrol == null || _mengambil || !kontrol.value.isInitialized) return;
    setState(() => _mengambil = true);
    try {
      final waktu = DateTime.now().toUtc();
      final berkas = await kontrol.takePicture();
      final bytes = await berkas.readAsBytes();
      if (!mounted) return;
      Navigator.of(context).pop(
        HasilKamera(
          bytes: bytes,
          namaBerkas:
              '${widget.awalanNamaBerkas ?? 'gub_foto${widget.slot}'}_${waktu.millisecondsSinceEpoch}.jpg',
          diambilAtUtc: waktu,
          lokasi: _lokasi,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _mengambil = false;
        _galat = 'Foto belum berhasil diambil. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final panduan = panduanSlotFoto[(widget.slot - 1).clamp(0, panduanSlotFoto.length - 1)];
    final judulAppBar =
        widget.judulKhusus ??
        'Foto ${widget.slot} dari $jumlahSlotFoto · ${panduan.judul}';
    final teksPanduan = widget.panduanKhusus ?? panduan.panduan;
    final kontrol = _kontrol;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          judulAppBar,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _memuat
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 12,
                        children: [
                          CircularProgressIndicator(),
                          Text(
                            'Membuka kamera…',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      )
                    : kontrol != null && kontrol.value.isInitialized
                    ? Semantics(
                        label: 'Pratinjau kamera',
                        child: AspectRatio(
                          aspectRatio: kontrol.value.aspectRatio,
                          child: CameraPreview(kontrol),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 14,
                          children: [
                            const Icon(
                              Icons.no_photography_outlined,
                              color: Colors.white,
                              size: 44,
                            ),
                            Text(
                              _galat ?? 'Kamera belum tersedia.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                height: 1.4,
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: _siapkan,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Coba lagi'),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            Container(
              color: tema.colorScheme.surface,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text(teksPanduan, style: tema.textTheme.bodyMedium),
                  FutureBuilder<LokasiPengambilan>(
                    future: _lokasi,
                    builder: (context, snapshot) {
                      final hasil = snapshot.data;
                      final (ikon, teks) = !snapshot.hasData
                          ? (Icons.my_location, 'Mencari lokasi pengambilan…')
                          : hasil!.posisi != null
                          ? (
                              Icons.location_on_outlined,
                              'Lokasi pengambilan siap dicatat.',
                            )
                          : (
                              Icons.location_off_outlined,
                              'Lokasi pengambilan belum tersedia. '
                                  '${hasil.alasan?.pesan ?? ''}',
                            );
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Icon(ikon, size: 18),
                          Expanded(
                            child: Text(teks, style: tema.textTheme.bodySmall),
                          ),
                        ],
                      );
                    },
                  ),
                  if (_galat != null && kontrol != null)
                    Text(
                      _galat!,
                      style: TextStyle(color: tema.colorScheme.error),
                    ),
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: _mengambil
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Batal'),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed:
                              _mengambil ||
                                  kontrol == null ||
                                  !kontrol.value.isInitialized
                              ? null
                              : _ambil,
                          icon: _mengambil
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.photo_camera_outlined),
                          label: Text(
                            _mengambil ? 'Mengambil foto…' : 'Ambil Foto',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
