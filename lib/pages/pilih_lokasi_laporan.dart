import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';

import '../models/laporan_sampah.dart';
import '../models/titik_laporan.dart';
import '../services/layanan_lokasi.dart';
import '../services/layanan_posisi.dart';
import '../services/pemuat_google_maps.dart';
import '../widgets/kerangka_warga.dart';

const _pusatBandung = LatLng(-6.917474, 107.609810);
const _titikAlternatifCoblong = LatLng(-6.890123, 107.613456);

/// Pengendali kamera bersama untuk [PetaLaporan] berbasis Google Maps.
class PengendaliPetaLaporan {
  gmaps.GoogleMapController? _googleController;
  void Function(LatLng titik, double zoom)? _pendengarCadangan;

  void _pasangGoogle(gmaps.GoogleMapController controller) {
    _googleController = controller;
  }

  void _pasangCadangan(void Function(LatLng titik, double zoom)? pendengar) {
    _pendengarCadangan = pendengar;
  }

  Future<void> pindahKe(LatLng titik, {double zoom = 16}) async {
    final google = _googleController;
    if (google != null) {
      await google.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(titik.latitude, titik.longitude),
          zoom,
        ),
      );
      return;
    }
    _pendengarCadangan?.call(titik, zoom);
  }

  void dispose() {
    // Pada Flutter Web, widget GoogleMap membersihkan platform view controller-nya
    // sendiri saat unmount; memanggil dispose ganda dari induk dapat memicu error.
    _googleController = null;
    _pendengarCadangan = null;
  }
}

class PilihLokasiLaporan extends StatefulWidget {
  const PilihLokasiLaporan({
    super.key,
    this.lokasiAwal,
  });

  final TitikLaporan? lokasiAwal;

  @override
  State<PilihLokasiLaporan> createState() => _PilihLokasiLaporanState();
}

class _PilihLokasiLaporanState extends State<PilihLokasiLaporan> {
  final _peta = PengendaliPetaLaporan();
  final _pencariPosisi = LayananPosisi();

  LatLng? _pilihan;
  DetailLokasi? _detail;

  bool _diWilayahLayanan = false;
  double? _akurasiMeter;

  Timer? _jedaDetail;
  int _permintaanDetail = 0;
  bool _mencariDetail = false;
  String? _pesanDetail;

  MetodeLokasi _metode = MetodeLokasi.peta;

  bool _petaSiap = false;
  bool _mencariLokasi = false;
  int _permintaanLokasi = 0;
  String? _pesan;

  @override
  void initState() {
    super.initState();

    final awal = widget.lokasiAwal;
    if (awal != null) {
      _pilihan = LatLng(awal.latitude, awal.longitude);
      _jadwalkanDetail(_pilihan!);
      _metode = awal.metodeLokasi;
    }
  }

  @override
  void dispose() {
    _permintaanLokasi++;
    _permintaanDetail++;

    _jedaDetail?.cancel();
    _pencariPosisi.batal();
    _peta.dispose();

    super.dispose();
  }

  void _pilihManual(LatLng titik) {
    // Hasil GPS yang terlambat tidak boleh menimpa pin yang dipilih manual.
    _permintaanLokasi++;
    _pencariPosisi.batal();

    final bujur = ((titik.longitude + 180) % 360 + 360) % 360 - 180;

    setState(() {
      _pilihan = LatLng(
        double.parse(titik.latitude.toStringAsFixed(6)),
        double.parse(bujur.toStringAsFixed(6)),
      );

      _jadwalkanDetail(_pilihan!);

      _metode = MetodeLokasi.peta;
      _akurasiMeter = null;
      _mencariLokasi = false;
      _pesan = null;
    });
  }

  void _jadwalkanDetail(LatLng titik) {
    final nomor = ++_permintaanDetail;

    _jedaDetail?.cancel();

    _detail = null;
    _diWilayahLayanan = false;
    _pesanDetail = null;
    _mencariDetail = true;

    _jedaDetail = Timer(
      const Duration(milliseconds: 350),
      () async {
        final layanan = LayananLokasi.instance;

        try {
          final lokal = await layanan.cari(titik);

          if (!mounted || nomor != _permintaanDetail) {
            return;
          }

          setState(() {
            _diWilayahLayanan = lokal != null;
            _detail = lokal;
          });

          final alamat = await layanan.cariAlamatPeta(titik, lokal);

          if (!mounted || nomor != _permintaanDetail) {
            return;
          }

          setState(() {
            _detail = alamat;
            _mencariDetail = false;

            if (lokal == null) {
              _pesanDetail = alamat == null
                  ? 'Wilayah pin belum dikenali. '
                        'Pilih titik di Kota Bandung, '
                        'Kabupaten Bandung, atau '
                        'Kabupaten Bandung Barat.'
                  : 'Pin berada di luar wilayah layanan. '
                        'Pilih titik di Kota Bandung, '
                        'Kabupaten Bandung, atau '
                        'Kabupaten Bandung Barat.';
            }
          });
        } catch (_) {
          if (!mounted || nomor != _permintaanDetail) {
            return;
          }

          setState(() {
            _mencariDetail = false;
            _pesanDetail = 'Data wilayah belum dapat dibaca. Coba lagi.';
          });
        }
      },
    );
  }

  Future<void> _gunakanLokasiPerangkat() async {
    final nomor = ++_permintaanLokasi;

    setState(() {
      _mencariLokasi = true;
      _akurasiMeter = null;
      _pesan = null;
    });

    try {
      if (!kIsWeb) {
        final layananAktif = await Geolocator.isLocationServiceEnabled();
        if (!mounted || nomor != _permintaanLokasi) return;

        if (!layananAktif) {
          throw const LocationServiceDisabledException();
        }

        var izin = await Geolocator.checkPermission();
        if (!mounted || nomor != _permintaanLokasi) return;

        if (izin == LocationPermission.denied) {
          izin = await Geolocator.requestPermission();
        }
        if (!mounted || nomor != _permintaanLokasi) return;

        if (izin == LocationPermission.denied ||
            izin == LocationPermission.deniedForever) {
          throw const PermissionDeniedException(
            'Izin lokasi tidak diberikan.',
          );
        }
      }

      final posisi = await _pencariPosisi.cari(
        onPembaruan: (posisi) {
          if (!mounted || nomor != _permintaanLokasi) return;
          setState(() {
            _akurasiMeter = posisi.accuracy;
          });
        },
      );

      if (!mounted || nomor != _permintaanLokasi) return;

      final titik = LatLng(
        double.parse(posisi.latitude.toStringAsFixed(6)),
        double.parse(posisi.longitude.toStringAsFixed(6)),
      );

      setState(() {
        _pilihan = titik;
        _jadwalkanDetail(titik);

        _metode = MetodeLokasi.perangkat;
        _akurasiMeter = posisi.accuracy;
        _mencariLokasi = false;
      });

      if (_petaSiap) {
        unawaited(_peta.pindahKe(titik, zoom: 16));
      }
    } catch (galat) {
      if (!mounted || nomor != _permintaanLokasi) return;

      setState(() {
        _mencariLokasi = false;

        _pesan = switch (galat) {
          LocationServiceDisabledException() =>
            'Layanan lokasi belum aktif. '
                'Aktifkan GPS atau ketuk peta untuk memilih titik manual.',
          PermissionDeniedException() =>
            'Izin lokasi tidak diberikan. '
                'Aktifkan izin lokasi presisi atau ketuk peta untuk memilih '
                'titik manual.',
          TimeoutException() =>
            'Pencarian GPS terlalu lama. '
                'Ketuk peta untuk memilih titik manual.',
          _ =>
            'Lokasi perangkat belum tersedia. '
                'Ketuk peta untuk memilih titik manual.',
        };
      });
    }
  }

  void _konfirmasi() {
    final titik = _pilihan;
    final detail = _detail;

    if (_mencariLokasi || !_diWilayahLayanan || titik == null || detail == null) {
      return;
    }

    Navigator.pop(
      context,
      TitikLaporan.konfirmasi(
        latitude: titik.latitude,
        longitude: titik.longitude,
        kecamatan: detail.kecamatan,
        alamatPeta: detail.alamat,
        kabupatenKota: detail.kabupatenKota,
        metodeLokasi: _metode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titik = _pilihan;

    return KerangkaWarga(
      menuAktif: MenuWarga.buatLaporan,
      navigasiAktif: !_mencariLokasi,
      child: KontenWarga(
        children: [
          const JudulHalamanWarga(
            judul: 'Tentukan Lokasi',
            deskripsi:
                'Layanan mencakup Kota Bandung, Kabupaten Bandung, dan '
                'Kabupaten Bandung Barat. Ketuk peta, seret pin, atau gunakan '
                'lokasi perangkat, lalu konfirmasi titik kejadian.',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _mencariLokasi ? null : _gunakanLokasiPerangkat,
                icon: const Icon(Icons.my_location),
                label: Text(
                  _mencariLokasi
                      ? 'Mencari lokasi presisi…'
                      : 'Gunakan lokasi perangkat',
                ),
              ),
              OutlinedButton.icon(
                onPressed: titik == null || !_petaSiap
                    ? null
                    : () => _peta.pindahKe(titik, zoom: 16),
                icon: const Icon(Icons.location_searching),
                label: const Text('Lihat pin'),
              ),
              OutlinedButton.icon(
                onPressed: !_petaSiap
                    ? null
                    : () => _peta.pindahKe(_pusatBandung, zoom: 14),
                icon: const Icon(Icons.location_city_outlined),
                label: const Text('Pusat Kota Bandung'),
              ),
            ],
          ),
          if (_mencariLokasi) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const Text(
              'Mencari pembacaan terbaik, maksimal 20 detik. '
              'Ketuk peta untuk memilih titik manual.',
            ),
          ],
          if (_akurasiMeter case final akurasi?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Perkiraan akurasi perangkat: ±${akurasi.ceil()} meter. '
                '${akurasi > 25 ? 'Periksa atau geser pin ke titik kejadian.' : 'Tetap cocokkan pin dengan titik kejadian.'}',
              ),
            ),
          if (_pesan != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_pesan!),
            ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).width < 760 ? 285 : 430,
              child: PetaLaporan(
                controller: _peta,
                pusatAwal: _pilihan ?? _pusatBandung,
                titik: titik,
                onTap: _pilihManual,
                onGeserTitik: _pilihManual,
                onMapReady: () {
                  if (mounted) {
                    setState(() => _petaSiap = true);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
          PanelGlow(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  titik == null
                      ? 'Belum ada titik yang dipilih.'
                      : 'Latitude: ${titik.latitude.toStringAsFixed(6)}\n'
                            'Longitude: ${titik.longitude.toStringAsFixed(6)}\n'
                            'Sumber: ${_metode == MetodeLokasi.perangkat ? 'Lokasi perangkat' : 'Pilihan pada peta'}',
                ),
                if (_mencariDetail)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Mencari detail lokasi',
                  ),
                if (_detail case final detail?) ...[
                  Text(
                    detail.alamat,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (_diWilayahLayanan)
                    const Text(
                      'Tambahkan nama jalan atau patokan di formulir bila diperlukan.',
                    ),
                ],
                if (_pesanDetail case final pesan?) ...[
                  Text(pesan),
                  if (titik != null && _detail == null)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _jadwalkanDetail(titik);
                        });
                      },
                      child: const Text('Coba lagi'),
                    ),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          !_mencariLokasi &&
                              _diWilayahLayanan &&
                              titik != null &&
                              _detail != null
                          ? _konfirmasi
                          : null,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Konfirmasi Titik Lokasi'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.maybePop(context);
                      },
                      child: const Text('Kembali ke Formulir'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Peta bersama berbasis Google Maps for Flutter (Maps JavaScript API di Web)
/// untuk pemilihan titik oleh Warga, detail/usulan Admin, riwayat Warga, dan
/// lokasi penugasan Petugas.
class PetaLaporan extends StatefulWidget {
  const PetaLaporan({
    super.key,
    this.controller,
    required this.pusatAwal,
    this.titik,
    this.labelTitik = 'Titik lokasi sampah',
    this.titikSekunder,
    this.labelTitikSekunder = 'Titik pembanding',
    this.onTap,
    this.onGeserTitik,
    this.onMapReady,
    this.onKesiapanBerubah,
  });

  final PengendaliPetaLaporan? controller;
  final LatLng pusatAwal;
  final LatLng? titik;
  final String labelTitik;
  final LatLng? titikSekunder;
  final String labelTitikSekunder;

  final ValueChanged<LatLng>? onTap;
  final ValueChanged<LatLng>? onGeserTitik;
  final VoidCallback? onMapReady;
  final ValueChanged<bool>? onKesiapanBerubah;

  @override
  State<PetaLaporan> createState() => _PetaLaporanState();
}

class _PetaLaporanState extends State<PetaLaporan> {
  late final PengendaliPetaLaporan _controller =
      widget.controller ?? PengendaliPetaLaporan();

  HasilPemuatanPeta? _statusPemuatan;
  bool _sedangMemuat = true;
  bool _siap = false;
  late LatLng _pusatCadangan = widget.pusatAwal;

  @override
  void initState() {
    super.initState();
    PemuatGoogleMaps.galatOtentikasi.addListener(_onAuthFailure);
    _controller._pasangCadangan((titik, _) {
      if (mounted) {
        setState(() => _pusatCadangan = titik);
      }
    });
    _siapkanPeta();
  }

  @override
  void dispose() {
    PemuatGoogleMaps.galatOtentikasi.removeListener(_onAuthFailure);
    _controller._pasangCadangan(null);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onAuthFailure() {
    final pesan = PemuatGoogleMaps.galatOtentikasi.value;
    if (!mounted || pesan == null) return;
    setState(() {
      _statusPemuatan = HasilPemuatanPeta(
        status: StatusPemuatanPeta.gagalMuat,
        pesan: pesan,
        refererSaatIni: _statusPemuatan?.refererSaatIni,
      );
      _sedangMemuat = false;
      _siap = false;
    });
    widget.onKesiapanBerubah?.call(false);
  }

  Future<void> _siapkanPeta({bool paksaUlang = false}) async {
    setState(() {
      _sedangMemuat = true;
    });
    final hasil = await PemuatGoogleMaps.siapkan(paksaUlang: paksaUlang);
    if (!mounted) return;
    setState(() {
      _statusPemuatan = hasil;
      _sedangMemuat = false;
    });

    if (hasil.status == StatusPemuatanPeta.modeUjiDesktop) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _tandaiSiap();
      });
    } else if (!hasil.bisaRenderGoogleMap) {
      widget.onKesiapanBerubah?.call(false);
    }
  }

  void _tandaiSiap() {
    if (_siap) return;
    _siap = true;
    widget.onMapReady?.call();
    widget.onKesiapanBerubah?.call(true);
  }

  Set<gmaps.Marker> _bangunMarkers() {
    final markers = <gmaps.Marker>{};
    final utama = widget.titik;
    if (utama != null) {
      markers.add(
        gmaps.Marker(
          markerId: const gmaps.MarkerId('pin-utama'),
          position: gmaps.LatLng(utama.latitude, utama.longitude),
          draggable: widget.onGeserTitik != null,
          infoWindow: gmaps.InfoWindow(
            title: widget.labelTitik,
            snippet:
                '${utama.latitude.toStringAsFixed(6)}, ${utama.longitude.toStringAsFixed(6)}',
          ),
          onDragEnd: widget.onGeserTitik == null
              ? null
              : (pos) => widget.onGeserTitik!(LatLng(pos.latitude, pos.longitude)),
        ),
      );
    }
    final sekunder = widget.titikSekunder;
    if (sekunder != null) {
      markers.add(
        gmaps.Marker(
          markerId: const gmaps.MarkerId('pin-sekunder'),
          position: gmaps.LatLng(sekunder.latitude, sekunder.longitude),
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueAzure,
          ),
          infoWindow: gmaps.InfoWindow(
            title: widget.labelTitikSekunder,
            snippet:
                '${sekunder.latitude.toStringAsFixed(6)}, ${sekunder.longitude.toStringAsFixed(6)}',
          ),
        ),
      );
    }
    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final hasil = _statusPemuatan;

    if (_sedangMemuat) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: skema.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: skema.outlineVariant),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              CircularProgressIndicator(),
              Text('Memuat Google Maps…'),
            ],
          ),
        ),
      );
    }

    if (hasil != null && hasil.status == StatusPemuatanPeta.modeUjiDesktop) {
      return _PetaCadanganDesktop(
        pusat: _pusatCadangan,
        titik: widget.titik,
        labelTitik: widget.labelTitik,
        titikSekunder: widget.titikSekunder,
        labelTitikSekunder: widget.labelTitikSekunder,
        onTap: widget.onTap,
      );
    }

    if (hasil == null || !hasil.bisaRenderGoogleMap) {
      final belumKonfig =
          hasil?.status == StatusPemuatanPeta.belumDikonfigurasi;
      final titikAktif = widget.titik ?? widget.pusatAwal;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: skema.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: belumKonfig ? skema.outlineVariant : skema.error,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(
                    belumKonfig ? Icons.map_outlined : Icons.warning_amber_rounded,
                    size: 30,
                    color: belumKonfig ? skema.primary : skema.error,
                  ),
                  Text(
                    belumKonfig
                        ? 'Google Maps belum dikonfigurasi'
                        : 'Google Maps gagal dimuat',
                    style: tema.textTheme.titleSmall,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    hasil?.pesan ??
                        'Peta tidak dapat dimuat saat ini. Koordinat dan detail '
                            'laporan tetap tersedia.',
                    style: tema.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    'Koordinat tersimpan: '
                    '${titikAktif.latitude.toStringAsFixed(6)}, '
                    '${titikAktif.longitude.toStringAsFixed(6)}',
                    style: tema.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (widget.onTap != null) ...[
                        FilledButton.tonalIcon(
                          key: const ValueKey('pilih-titik-fallback-bandung'),
                          onPressed: () => widget.onTap!(_pusatBandung),
                          icon: const Icon(Icons.place_outlined, size: 18),
                          label: const Text('Gunakan titik Kota Bandung'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('pilih-titik-fallback-coblong'),
                          onPressed: () =>
                              widget.onTap!(_titikAlternatifCoblong),
                          icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                          label: const Text('Gunakan titik Coblong'),
                        ),
                      ],
                      OutlinedButton.icon(
                        key: const ValueKey('muat-ulang-peta'),
                        onPressed: () => _siapkanPeta(paksaUlang: true),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Coba muat peta'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final interaktif = widget.onTap != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: gmaps.GoogleMap(
              initialCameraPosition: gmaps.CameraPosition(
                target: gmaps.LatLng(
                  widget.pusatAwal.latitude,
                  widget.pusatAwal.longitude,
                ),
                zoom: widget.titik == null ? 13 : 16,
              ),
              markers: _bangunMarkers(),
              mapType: gmaps.MapType.normal,
              zoomControlsEnabled: true,
              myLocationEnabled: false,
              myLocationButtonEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              mapToolbarEnabled: false,
              onMapCreated: (controller) {
                _controller._pasangGoogle(controller);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _tandaiSiap();
                });
              },
              onTap: !interaktif
                  ? null
                  : (pos) => widget.onTap!(LatLng(pos.latitude, pos.longitude)),
            ),
          ),
        ),
        ValueListenableBuilder<String?>(
          valueListenable: PemuatGoogleMaps.peringatanMaps,
          builder: (context, peringatan, _) {
            if (peringatan == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: skema.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: skema.onErrorContainer,
                      ),
                      Expanded(
                        child: Text(
                          peringatan,
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Permukaan peta interaktif cadangan untuk pengujian widget pada Dart VM /
/// desktop non-web (ketika platform view Google Maps tidak tersedia).
class _PetaCadanganDesktop extends StatelessWidget {
  const _PetaCadanganDesktop({
    required this.pusat,
    required this.titik,
    required this.labelTitik,
    required this.titikSekunder,
    required this.labelTitikSekunder,
    required this.onTap,
  });

  final LatLng pusat;
  final LatLng? titik;
  final String labelTitik;
  final LatLng? titikSekunder;
  final String labelTitikSekunder;
  final ValueChanged<LatLng>? onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final aktif = titik ?? pusat;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null ? null : () => onTap!(pusat),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: skema.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: skema.outlineVariant),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(Icons.location_on, size: 32, color: skema.primary),
                Text(
                  'Google Maps · ${titik == null ? 'Ketuk untuk pilih titik' : labelTitik}',
                  style: tema.textTheme.titleSmall,
                  textAlign: TextAlign.center,
                ),
                Text(
                  '${aktif.latitude.toStringAsFixed(6)}, ${aktif.longitude.toStringAsFixed(6)}',
                  style: tema.textTheme.bodySmall,
                ),
                if (titikSekunder case final pembanding?)
                  Text(
                    '$labelTitikSekunder: '
                    '${pembanding.latitude.toStringAsFixed(6)}, '
                    '${pembanding.longitude.toStringAsFixed(6)}',
                    style: tema.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
