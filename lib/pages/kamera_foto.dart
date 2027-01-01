import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../cubit/buat_laporan_cubit.dart' show panduanSlotFoto, jumlahSlotFoto;
import '../services/analisis_lokasi_foto.dart';
import '../services/layanan_kamera.dart';

const _simKameraAfter = bool.fromEnvironment('GUB_SIMULASI_KAMERA_AFTER');
int _urutanSimulasiKameraAfter = 0;

/// Halaman kamera langsung untuk satu slot foto laporan atau Foto After Petugas.
/// Mengembalikan [HasilKamera] atau null jika pengguna membatalkan.
///
/// Ketika [batasAkurasiMaksMeter] disetel (mode Foto After Petugas), halaman
/// memantau lokasi akurasi tinggi sejak panel dibuka, menampilkan angka akurasi
/// secara langsung sebelum jepretan, serta menggunakan pembacaan lokasi terbaru
/// yang masih berlaku saat tombol Ambil Foto ditekan.
class HalamanKameraFoto extends StatefulWidget {
  const HalamanKameraFoto({
    super.key,
    required this.slot,
    this.layananPosisi = const LayananPosisiPerangkat(),
    this.judulKhusus,
    this.panduanKhusus,
    this.awalanNamaBerkas,
    this.batasAkurasiMaksMeter,
    this.batasRadiusMeter,
    this.latitudeTarget,
    this.longitudeTarget,
    this.batasWaktuAkurasi = const Duration(seconds: 25),
    this.batasKesegaranPosisi = const Duration(seconds: 30),
    this.sekarangUtc,
    @visibleForTesting this.pengambilFotoUji,
  });

  final int slot;
  final LayananPosisiPengambilan layananPosisi;
  final String? judulKhusus;
  final String? panduanKhusus;
  final String? awalanNamaBerkas;
  final double? batasAkurasiMaksMeter;
  final double? batasRadiusMeter;
  final double? latitudeTarget;
  final double? longitudeTarget;
  final Duration batasWaktuAkurasi;
  final Duration batasKesegaranPosisi;
  final DateTime Function()? sekarangUtc;
  final Future<Uint8List> Function()? pengambilFotoUji;

  @override
  State<HalamanKameraFoto> createState() => _HalamanKameraFotoState();
}

class _HalamanKameraFotoState extends State<HalamanKameraFoto> {
  CameraController? _kontrol;
  Future<LokasiPengambilan>? _lokasiSekali;
  StreamSubscription<LokasiPengambilan>? _subLokasi;
  Timer? _timerBatasAkurasi;

  PosisiPengambilan? _posisiTerbaru;
  DateTime? _waktuTerimaTerbaruUtc;
  AlasanPosisiGagal? _alasanLokasiGagal;
  bool _sedangMemantauLokasi = false;
  bool _batasWaktuAkurasiHabis = false;
  int _sesiPantauLokasi = 0;

  bool _memuat = true;
  bool _mengambil = false;
  String? _galat;

  bool get _modePantauAkurasi => widget.batasAkurasiMaksMeter != null;
  bool get _modeSimulasiKameraDebug =>
      kDebugMode &&
      _simKameraAfter &&
      _modePantauAkurasi &&
      widget.pengambilFotoUji == null;
  DateTime _sekarangUtc() => (widget.sekarangUtc?.call() ?? DateTime.now()).toUtc();

  static Uint8List _buatJpegSimulasiDebug() {
    final nomor = ++_urutanSimulasiKameraAfter;
    final gambar = img.Image(width: 320, height: 240);
    final palet = <(int, int, int)>[
      (36, 152, 92), // #1 hijau bersih
      (28, 124, 198), // #2 biru pengganti
      (168, 118, 32), // #3 amber cadangan
    ];
    final (r, g, b) = palet[(nomor - 1) % palet.length];
    img.fill(gambar, color: img.ColorRgb8(r, g, b));
    img.fillRect(
      gambar,
      x1: 24,
      y1: 24,
      x2: 296,
      y2: 216,
      color: img.ColorRgb8((r + 35).clamp(0, 255), (g + 35).clamp(0, 255), (b + 35).clamp(0, 255)),
    );
    return Uint8List.fromList(img.encodeJpg(gambar, quality: 88));
  }

  double? _hitungJarakKeTarget(PosisiPengambilan? posisi) {
    final latT = widget.latitudeTarget;
    final lonT = widget.longitudeTarget;
    if (posisi == null || latT == null || lonT == null) return null;
    return AnalisisLokasiFoto.hitungJarakMeter(
      latT,
      lonT,
      posisi.latitude,
      posisi.longitude,
    );
  }

  bool _akurasiMemenuhi(PosisiPengambilan? posisi) {
    final batas = widget.batasAkurasiMaksMeter;
    if (posisi == null) return false;
    final akurasi = posisi.akurasiMeter;
    if (akurasi == null || !akurasi.isFinite || akurasi <= 0) return false;
    return batas == null || akurasi <= batas;
  }

  bool _posisiMasihBerlakuPada(DateTime waktuJepretUtc) {
    final posisi = _posisiTerbaru;
    if (posisi == null) return false;
    final selisihTimestamp = waktuJepretUtc.difference(posisi.waktuUtc).abs();
    if (selisihTimestamp > widget.batasKesegaranPosisi) {
      return false;
    }
    final terima = _waktuTerimaTerbaruUtc;
    if (terima != null &&
        waktuJepretUtc.difference(terima).abs() > widget.batasKesegaranPosisi) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    if (_modePantauAkurasi) {
      _mulaiPantauLokasi(dariInitState: true);
    } else {
      _lokasiSekali = widget.layananPosisi.cari();
    }
    if (widget.pengambilFotoUji != null || _modeSimulasiKameraDebug) {
      _memuat = false;
    } else {
      unawaited(_siapkan());
    }
  }

  @override
  void dispose() {
    _timerBatasAkurasi?.cancel();
    unawaited(_subLokasi?.cancel());
    unawaited(_kontrol?.dispose());
    super.dispose();
  }

  void _mulaiTimerBatasAkurasi(int sesi) {
    _timerBatasAkurasi?.cancel();
    _timerBatasAkurasi = Timer(widget.batasWaktuAkurasi, () {
      if (!mounted || sesi != _sesiPantauLokasi) return;
      if (_akurasiMemenuhi(_posisiTerbaru)) return;
      unawaited(_subLokasi?.cancel());
      _subLokasi = null;
      setState(() {
        _sedangMemantauLokasi = false;
        _batasWaktuAkurasiHabis = true;
        if (_posisiTerbaru == null && _alasanLokasiGagal == null) {
          _alasanLokasiGagal = AlasanPosisiGagal.habisWaktu;
        }
      });
    });
  }

  void _mulaiPantauLokasi({bool dariInitState = false}) {
    final sesi = ++_sesiPantauLokasi;
    _timerBatasAkurasi?.cancel();
    unawaited(_subLokasi?.cancel());
    _subLokasi = null;

    void resetKeadaan() {
      _sedangMemantauLokasi = true;
      _batasWaktuAkurasiHabis = false;
      _alasanLokasiGagal = null;
      _posisiTerbaru = null;
      _waktuTerimaTerbaruUtc = null;
    }

    if (dariInitState) {
      resetKeadaan();
    } else {
      setState(resetKeadaan);
    }

    _mulaiTimerBatasAkurasi(sesi);

    final layanan = widget.layananPosisi;
    final stream = layanan is PemantauPosisiPengambilan
        ? (layanan as PemantauPosisiPengambilan).pantau()
        : Stream<LokasiPengambilan>.fromFuture(layanan.cari());

    _subLokasi = stream.listen(
      (hasil) {
        if (!mounted || sesi != _sesiPantauLokasi) return;
        final posisi = hasil.posisi;
        if (posisi != null) {
          final sudahAkurat = _akurasiMemenuhi(posisi);
          if (sudahAkurat) {
            _timerBatasAkurasi?.cancel();
          } else if (_timerBatasAkurasi == null ||
              !_timerBatasAkurasi!.isActive) {
            _mulaiTimerBatasAkurasi(sesi);
          }
          setState(() {
            _posisiTerbaru = posisi;
            _waktuTerimaTerbaruUtc = _sekarangUtc();
            _alasanLokasiGagal = null;
            _batasWaktuAkurasiHabis = false;
            _sedangMemantauLokasi = !sudahAkurat;
          });
          return;
        }

        final alasan = hasil.alasan ?? AlasanPosisiGagal.tidakTersedia;
        if (alasan == AlasanPosisiGagal.izinDitolak ||
            alasan == AlasanPosisiGagal.layananNonaktif ||
            _posisiTerbaru == null) {
          _timerBatasAkurasi?.cancel();
          unawaited(_subLokasi?.cancel());
          _subLokasi = null;
          setState(() {
            _sedangMemantauLokasi = false;
            _alasanLokasiGagal = alasan;
            if (alasan == AlasanPosisiGagal.izinDitolak ||
                alasan == AlasanPosisiGagal.layananNonaktif) {
              _posisiTerbaru = null;
              _waktuTerimaTerbaruUtc = null;
            }
          });
        }
      },
      onError: (_) {
        if (!mounted || sesi != _sesiPantauLokasi) return;
        if (_posisiTerbaru == null) {
          _timerBatasAkurasi?.cancel();
          setState(() {
            _sedangMemantauLokasi = false;
            _alasanLokasiGagal = AlasanPosisiGagal.tidakTersedia;
          });
        }
      },
      onDone: () {
        if (!mounted || sesi != _sesiPantauLokasi) return;
        if (_sedangMemantauLokasi && !_akurasiMemenuhi(_posisiTerbaru)) {
          _timerBatasAkurasi?.cancel();
          setState(() {
            _sedangMemantauLokasi = false;
            if (_posisiTerbaru != null) {
              _batasWaktuAkurasiHabis = true;
            } else {
              _alasanLokasiGagal ??= AlasanPosisiGagal.tidakTersedia;
            }
          });
        }
      },
    );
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

  Future<LokasiPengambilan> _resolusiLokasiSaatJepret(
    DateTime waktuJepretUtc,
  ) {
    if (!_modePantauAkurasi) {
      return _lokasiSekali ?? widget.layananPosisi.cari();
    }
    if (_posisiMasihBerlakuPada(waktuJepretUtc)) {
      return Future<LokasiPengambilan>.value((
        posisi: _posisiTerbaru,
        alasan: null,
      ));
    }
    if (_alasanLokasiGagal == AlasanPosisiGagal.izinDitolak ||
        _alasanLokasiGagal == AlasanPosisiGagal.layananNonaktif) {
      return Future<LokasiPengambilan>.value((
        posisi: null,
        alasan: _alasanLokasiGagal,
      ));
    }
    return widget.layananPosisi.cari();
  }

  Future<void> _ambil() async {
    final pengambilUji = widget.pengambilFotoUji;
    final kontrol = _kontrol;
    if (_mengambil) return;
    if (pengambilUji == null &&
        !_modeSimulasiKameraDebug &&
        (kontrol == null || !kontrol.value.isInitialized)) {
      return;
    }
    setState(() => _mengambil = true);
    try {
      final waktu = _sekarangUtc();
      final bytes = pengambilUji != null
          ? await pengambilUji()
          : _modeSimulasiKameraDebug
          ? _buatJpegSimulasiDebug()
          : await (await kontrol!.takePicture()).readAsBytes();
      final lokasiSaatJepret = _resolusiLokasiSaatJepret(waktu);
      if (!mounted) return;
      Navigator.of(context).pop(
        HasilKamera(
          bytes: bytes,
          namaBerkas:
              '${widget.awalanNamaBerkas ?? 'gub_foto${widget.slot}'}_${waktu.millisecondsSinceEpoch}.jpg',
          diambilAtUtc: waktu,
          lokasi: lokasiSaatJepret,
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

  String _formatMeter(double nilai) =>
      nilai.toStringAsFixed(1).replaceAll('.', ',');

  Widget _panelStatusLokasiPantau(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final batasAkurasi = widget.batasAkurasiMaksMeter!;
    final batasRadius = widget.batasRadiusMeter;
    final posisi = _posisiTerbaru;
    final akurasi = posisi?.akurasiMeter;
    final jarak = _hitungJarakKeTarget(posisi);
    final akurasiOk = _akurasiMemenuhi(posisi);
    final radiusOk =
        batasRadius == null || jarak == null || jarak <= batasRadius;

    final bool tampilkanLoading;
    final IconData ikon;
    final Color warnaAksen;
    final Color warnaLatar;
    final String judulStatus;
    final String? rincianStatus;
    final bool tampilkanCobaLagi;

    if (_alasanLokasiGagal != null && posisi == null) {
      tampilkanLoading = false;
      ikon = Icons.location_off_outlined;
      warnaAksen = skema.error;
      warnaLatar = skema.errorContainer;
      judulStatus = _alasanLokasiGagal == AlasanPosisiGagal.izinDitolak
          ? 'Izin lokasi ditolak'
          : _alasanLokasiGagal == AlasanPosisiGagal.layananNonaktif
          ? 'Layanan lokasi nonaktif'
          : 'Lokasi belum terbaca';
      rincianStatus = _alasanLokasiGagal!.pesan;
      tampilkanCobaLagi = true;
    } else if (posisi == null) {
      tampilkanLoading = _sedangMemantauLokasi;
      ikon = Icons.my_location;
      warnaAksen = skema.primary;
      warnaLatar = skema.surfaceContainerLow;
      judulStatus = 'Mencari lokasi akurasi tinggi…';
      rincianStatus =
          'Meminta pembacaan lokasi terbaru (batas akurasi ≤ ${batasAkurasi.round()} m'
          '${batasRadius == null ? '' : ', radius ≤ ${batasRadius.round()} m'}).';
      tampilkanCobaLagi = !_sedangMemantauLokasi;
    } else if (!akurasiOk) {
      tampilkanLoading = _sedangMemantauLokasi && !_batasWaktuAkurasiHabis;
      ikon = Icons.gps_not_fixed;
      warnaAksen = _batasWaktuAkurasiHabis ? skema.error : skema.secondary;
      warnaLatar = _batasWaktuAkurasiHabis
          ? skema.errorContainer
          : skema.secondaryContainer;
      final labelAkurasi = akurasi == null
          ? 'belum terbaca'
          : '±${_formatMeter(akurasi)} m';
      final labelJarak = jarak == null
          ? ''
          : ' · Jarak ${_formatMeter(jarak)} m';
      judulStatus = _batasWaktuAkurasiHabis
          ? 'Akurasi masih di atas ${batasAkurasi.round()} m'
          : 'Menunggu lokasi lebih akurat';
      rincianStatus = _batasWaktuAkurasiHabis
          ? 'Akurasi saat ini $labelAkurasi (target ideal ≤ ${batasAkurasi.round()} m)$labelJarak. '
                'Tekan Coba Lagi atau tetap Ambil Foto untuk ditinjau server/Admin.'
          : 'Akurasi saat ini $labelAkurasi (target ideal ≤ ${batasAkurasi.round()} m)$labelJarak.';
      tampilkanCobaLagi = true;
    } else if (!radiusOk) {
      tampilkanLoading = false;
      ikon = Icons.wrong_location_outlined;
      warnaAksen = skema.error;
      warnaLatar = skema.errorContainer;
      judulStatus = 'Di luar radius ${batasRadius.round()} m';
      rincianStatus =
          'Akurasi ±${_formatMeter(akurasi!)} m (memenuhi ≤ ${batasAkurasi.round()} m), '
          'tetapi jarak ${_formatMeter(jarak)} m melebihi batas radius ${batasRadius.round()} m.';
      tampilkanCobaLagi = true;
    } else {
      tampilkanLoading = false;
      ikon = Icons.gps_fixed;
      warnaAksen = tema.brightness == Brightness.dark
          ? const Color(0xFF8CE0B5)
          : const Color(0xFF0E684B);
      warnaLatar = tema.brightness == Brightness.dark
          ? const Color(0xFF17362A)
          : const Color(0xFFE4F6EC);
      judulStatus = 'Lokasi akurat siap dicatat';
      rincianStatus =
          'Akurasi ±${_formatMeter(akurasi!)} m (≤ ${batasAkurasi.round()} m)'
          '${jarak == null ? '' : ' · Jarak ${_formatMeter(jarak)} m dari titik (≤ ${batasRadius?.round() ?? 25} m)'}';
      tampilkanCobaLagi = false;
    }

    return DecoratedBox(
      key: const ValueKey('status-lokasi-kamera-after'),
      decoration: BoxDecoration(
        color: warnaLatar,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warnaAksen.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (tampilkanLoading)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: warnaAksen,
                      ),
                    ),
                  )
                else
                  Icon(ikon, size: 18, color: warnaAksen),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        judulStatus,
                        style: tema.textTheme.labelLarge?.copyWith(
                          color: warnaAksen,
                        ),
                      ),
                      Text(
                        rincianStatus,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (tampilkanCobaLagi)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('tombol-coba-lagi-lokasi-kamera'),
                  onPressed: _mengambil ? null : _mulaiPantauLokasi,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Coba Lagi'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final panduan =
        panduanSlotFoto[(widget.slot - 1).clamp(0, panduanSlotFoto.length - 1)];
    final judulAppBar =
        widget.judulKhusus ??
        'Foto ${widget.slot} dari $jumlahSlotFoto · ${panduan.judul}';
    final teksPanduan = widget.panduanKhusus ?? panduan.panduan;
    final kontrol = _kontrol;
    final kameraSiap =
        widget.pengambilFotoUji != null ||
        _modeSimulasiKameraDebug ||
        (kontrol != null && kontrol.value.isInitialized);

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
                    : (widget.pengambilFotoUji != null ||
                          _modeSimulasiKameraDebug)
                    ? Text(
                        _modeSimulasiKameraDebug
                            ? 'Pratinjau kamera siap (simulasi uji lokal)'
                            : 'Pratinjau kamera siap',
                        style: const TextStyle(color: Colors.white),
                      )
                    : kontrol != null && kontrol.value.isInitialized
                    ? Semantics(
                        label: 'Pratinjau kamera',
                        child: (!kIsWeb &&
                                (defaultTargetPlatform ==
                                        TargetPlatform.android ||
                                    defaultTargetPlatform ==
                                        TargetPlatform.iOS))
                            ? CameraPreview(kontrol)
                            : AspectRatio(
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
                  if (_modePantauAkurasi)
                    _panelStatusLokasiPantau(context)
                  else
                    FutureBuilder<LokasiPengambilan>(
                      future: _lokasiSekali,
                      builder: (context, snapshot) {
                        final hasil = snapshot.data;
                        final (ikon, teks) = !snapshot.hasData
                            ? (
                                Icons.my_location,
                                'Mencari lokasi pengambilan…',
                              )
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
                              child: Text(
                                teks,
                                style: tema.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  if (_galat != null && kameraSiap)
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
                          key: const ValueKey('tombol-jepret-kamera'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: _mengambil || !kameraSiap ? null : _ambil,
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
