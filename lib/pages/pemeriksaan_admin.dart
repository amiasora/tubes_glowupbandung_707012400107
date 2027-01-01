import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import '../cubit/admin_laporan_cubit.dart';
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_admin_api.dart';
import '../models/klarifikasi_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/pemeriksaan_lokasi_foto.dart';
import '../models/verifikasi_laporan.dart';
import '../services/analisis_lokasi_foto.dart';
import '../services/gub_api_service.dart';
import '../services/layanan_pemeriksaan_lokasi_foto.dart';
import '../services/sesi_akun.dart';
import '../services/pemeriksaan_foto.dart';
import '../widgets/bagian_klarifikasi_inline.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/panel_bukti_after_api.dart';
import '../widgets/stempel_foto.dart';
import 'jadwal_operasional.dart';
import 'klarifikasi_warga.dart';
import 'penjadwalan_admin_api.dart';
import 'pilih_lokasi_laporan.dart';

class PemeriksaanAdmin extends StatefulWidget {
  const PemeriksaanAdmin({
    super.key,
    required this.akun,
    required this.idLaporan,
    required this.onBerubah,
    this.kodeLaporan,
    this.pemeriksaLokasiFoto,
    this.pembandingFoto,
  });

  final AkunAktif akun;
  final int idLaporan;
  final String? kodeLaporan;
  final VoidCallback onBerubah;
  final PemeriksaLokasiFoto? pemeriksaLokasiFoto;
  final Future<List<PasanganFoto>> Function(List<FotoLaporan>)? pembandingFoto;

  @override
  State<PemeriksaanAdmin> createState() => _PemeriksaanAdminState();
}

class _PemeriksaanAdminState extends State<PemeriksaanAdmin> {
  final _db = DatabaseHelper.instance;
  final _form = GlobalKey<FormState>();
  final _kebutuhan = TextEditingController();
  final _catatanApi = TextEditingController();
  final _catatanFotoAfterCtrl = TextEditingController();
  String? _galatCatatanFotoAfter;
  Future<({List<PasanganFoto>? data, String? galat})>? _pasangan;
  String? _kodePasanganDimulai;
  Future<BahanPemeriksaan?>? _bahan;
  AdminLaporanCubit? _cubitLokal;
  HasilVerifikasi? _hasil;
  int? _idLokasiPilihan;
  bool _terapkanUsulanLokasi = false;
  bool _terapkanPerbaikanAlamat = false;
  final Set<String> _bagianDiminta = <String>{};
  String? _galatBagianDiminta;
  bool _menyimpan = false;
  bool _perluMuatUlang = false;
  String? _galat;

  HasilPemeriksaanLokasiFoto? _hasilLokasiFoto;
  bool _memeriksaLokasiFoto = false;
  int _urutanPeriksaLokasi = 0;

  bool get _modeApi => widget.akun.modeApi;

  AdminLaporanCubit _dapatkanCubit() {
    try {
      return context.read<AdminLaporanCubit>();
    } catch (_) {
      return _cubitLokal ??= AdminLaporanCubit();
    }
  }

  PemeriksaLokasiFoto get _pemeriksaLokasi =>
      widget.pemeriksaLokasiFoto ?? LayananPemeriksaanLokasiFotoVision.instance;

  Future<({List<PasanganFoto>? data, String? galat})> _mulaiBandingFoto(
    BahanPemeriksaan bahan,
  ) async {
    try {
      final fungsi = widget.pembandingFoto ?? PemeriksaanFoto.bandingkan;
      final data = await fungsi(bahan.foto.map((bukti) => bukti.foto).toList());
      return (data: data, galat: null);
    } catch (galat) {
      return (data: null, galat: _pesanGalatBandingFoto(galat));
    }
  }

  @override
  void initState() {
    super.initState();
    _hasilLokasiFoto = RiwayatSesiPemeriksaanLokasiFoto.ambil(widget.idLaporan);
    if (_modeApi) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _muatApi();
      });
    } else {
      _bahan = _ambil();
    }
  }

  @override
  void didUpdateWidget(covariant PemeriksaanAdmin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.idLaporan != widget.idLaporan ||
        oldWidget.kodeLaporan != widget.kodeLaporan) {
      _urutanPeriksaLokasi++;
      _memeriksaLokasiFoto = false;
      _pasangan = null;
      _kodePasanganDimulai = null;
      _hasilLokasiFoto = RiwayatSesiPemeriksaanLokasiFoto.ambil(
        widget.idLaporan,
      );
      _hasil = null;
      _terapkanUsulanLokasi = false;
      _terapkanPerbaikanAlamat = false;
      _bagianDiminta.clear();
      _galatBagianDiminta = null;
      _catatanApi.clear();
      _kebutuhan.clear();
      _catatanFotoAfterCtrl.clear();
      _galatCatatanFotoAfter = null;
      if (_modeApi) {
        _muatApi();
      } else {
        _bahan = _ambil();
      }
    }
  }

  Future<void> _muatApi() async {
    final token = widget.akun.token;
    final kode = widget.kodeLaporan?.trim();
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    if (kode == null || kode.isEmpty) return;
    await _dapatkanCubit().muatDetail(token: token, kodeLaporan: kode);
  }

  Future<BahanPemeriksaan?> _ambil() async {
    final bahan = await _db.ambilBahanPemeriksaan(
      idAdmin: widget.akun.id,
      idLaporan: widget.idLaporan,
    );
    if (bahan != null && mounted) {
      _pasangan = bahan.foto.length >= 2 ? _mulaiBandingFoto(bahan) : null;
    }
    return bahan;
  }

  @override
  void dispose() {
    _kebutuhan.dispose();
    _catatanApi.dispose();
    _catatanFotoAfterCtrl.dispose();
    _cubitLokal?.close();
    super.dispose();
  }

  void _muatUlang() {
    if (_modeApi) {
      setState(() {
        _pasangan = null;
        _kodePasanganDimulai = null;
        _perluMuatUlang = false;
        _idLokasiPilihan = null;
        _galat = null;
      });
      _muatApi();
      return;
    }
    setState(() {
      _pasangan = null;
      _bahan = _ambil();
      _perluMuatUlang = false;
      _idLokasiPilihan = null;
      _galat = null;
    });
  }

  void _ulangBandingFoto(BahanPemeriksaan bahan) {
    if (bahan.foto.length < 2) return;
    setState(() {
      _pasangan = _mulaiBandingFoto(bahan);
    });
  }

  static String _pesanGalatBandingFoto(Object? galat) {
    if (galat is FormatException && galat.message.trim().isNotEmpty) {
      return galat.message.trim();
    }
    return 'Terjadi kendala saat memproses perbandingan sidik piksel dan pola foto.';
  }

  Future<void> _simpan(BahanPemeriksaan bahan) async {
    if (_menyimpan ||
        _perluMuatUlang ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final hasil = _hasil;
    if (hasil == null || !identical(SesiAkun.aktif, widget.akun)) return;

    setState(() {
      _menyimpan = true;
      _galat = null;
    });
    try {
      await _db.simpanVerifikasi(
        idAdmin: widget.akun.id,
        idLaporan: widget.idLaporan,
        versi: bahan.versi,
        hasil: hasil,
        kebutuhanKlarifikasi: _kebutuhan.text,
        idUsulanLokasi: hasil == HasilVerifikasi.sesuai && _idLokasiPilihan != 0
            ? _idLokasiPilihan
            : null,
      );
      if (!mounted) return;
      _muatUlang();
      widget.onBerubah();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Keputusan tersimpan · ${hasil.statusBaru}')),
      );
    } on GalatVerifikasi catch (galat) {
      if (!mounted) return;
      setState(() {
        _galat = galat.pesan;
        _perluMuatUlang = galat.muatUlang;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Keputusan belum tersimpan. Coba simpan kembali.';
      });
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      final cubit = _dapatkanCubit();
      return BlocConsumer<AdminLaporanCubit, AdminLaporanState>(
        bloc: cubit,
        listenWhen: (sebelum, sesudah) =>
            !sebelum.sesiDitolak && sesudah.sesiDitolak,
        listener: (context, state) {
          tanganiSesiBerakhir(context, pesan: state.pesanErrorDetail);
        },
        builder: (context, apiState) {
          final kodeTarget = widget.kodeLaporan?.trim();
          final cocokKode =
              kodeTarget == null ||
              kodeTarget.isEmpty ||
              apiState.kodeDetailAktif == kodeTarget;
          if (apiState.memuatDetail || (!cocokKode && apiState.detail == null)) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Memuat detail laporan',
            );
          }
          final detail = cocokKode ? apiState.detail : null;
          if (apiState.pesanErrorDetail != null || detail == null) {
            return KeadaanGlow(
              judul: 'Detail laporan belum dapat dibuka',
              pesan:
                  apiState.pesanErrorDetail ??
                  'Muat ulang untuk memeriksa laporan.',
              icon: Icons.error_outline,
              aksi: OutlinedButton(
                onPressed: _muatUlang,
                child: const Text('Muat ulang'),
              ),
            );
          }
          final bahan = detail.toBahanPemeriksaan();
          final kodeDetail = bahan.laporan.kodeLaporan ?? kodeTarget ?? '';
          if (bahan.foto.length >= 2 && _kodePasanganDimulai != kodeDetail) {
            _kodePasanganDimulai = kodeDetail;
            _pasangan = _mulaiBandingFoto(bahan);
          }
          return _bangunKonten(
            bahan,
            detailApi: detail,
            apiState: apiState,
          );
        },
      );
    }

    return FutureBuilder<BahanPemeriksaan?>(
      future: _bahan,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Memuat detail laporan',
          );
        }
        final bahan = snapshot.data;
        if (snapshot.hasError || bahan == null) {
          return KeadaanGlow(
            judul: 'Detail laporan belum dapat dibuka',
            pesan: 'Muat ulang untuk memeriksa laporan.',
            icon: Icons.error_outline,
            aksi: OutlinedButton(
              onPressed: _muatUlang,
              child: const Text('Muat ulang'),
            ),
          );
        }
        return _bangunKonten(bahan);
      },
    );
  }

  Widget _bangunKonten(
    BahanPemeriksaan bahan, {
    DetailLaporanApi? detailApi,
    AdminLaporanState? apiState,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      JudulHalamanWarga(
        judul: 'Detail laporan',
        deskripsi: bahan.laporan.kodeLaporan,
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          LabelGlow(bahan.laporan.statusPenanganan.nilaiDatabase),
          if (detailApi != null && detailApi.fotoAfterPerluVerifikasi)
            const LabelGlow('Foto After perlu ditinjau'),
          if (bahan.keputusan.isNotEmpty)
            LabelGlow('${bahan.keputusan.first['hasil_tampil']}'),
          if (detailApi != null && detailApi.adaBalasanBelumDitinjau)
            const LabelGlow('Klarifikasi masuk'),
        ],
      ),
      ..._bukti(bahan, detailApi: detailApi, apiState: apiState),
    ],
  );

  Future<void> _simpanApi(DetailLaporanApi detail) async {
    final cubit = _dapatkanCubit();
    if (cubit.state.menyimpanKeputusan ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final hasil = _hasil;
    final token = widget.akun.token;
    final kode = detail.laporan.kodeLaporan ?? widget.kodeLaporan;
    if (hasil == null || token == null || token.isEmpty || kode == null) {
      return;
    }
    if (hasil == HasilVerifikasi.belumDapatDipastikan &&
        _bagianDiminta.isEmpty) {
      setState(() {
        _galatBagianDiminta =
            'Pilih minimal satu bagian yang perlu diklarifikasi (Alamat/patokan atau Foto).';
      });
      return;
    }
    if (_galatBagianDiminta != null) {
      setState(() => _galatBagianDiminta = null);
    }
    final balasanAktif = detail.balasanAktifUntukDitinjau;
    final usulanAktif = balasanAktif?.lokasiUsulan;
    final adaPerbaikanAlamat = balasanAktif?.adaPerbaikanAlamat == true;
    final terapkanPin =
        hasil == HasilVerifikasi.sesuai && usulanAktif != null
        ? _terapkanUsulanLokasi
        : false;
    final terapkanAlamat =
        hasil == HasilVerifikasi.sesuai && adaPerbaikanAlamat
        ? _terapkanPerbaikanAlamat
        : false;
    final urutanBagian = <String>[
      for (final kodeBagian in BagianKlarifikasi.semua)
        if (_bagianDiminta.contains(kodeBagian)) kodeBagian,
    ];

    final berhasil = await cubit.simpanVerifikasi(
      token: token,
      kodeLaporan: kode,
      versi: detail.versi,
      hasil: hasil,
      catatan: _catatanApi.text,
      kebutuhanKlarifikasi: hasil == HasilVerifikasi.belumDapatDipastikan
          ? _kebutuhan.text
          : null,
      bagianDiminta: hasil == HasilVerifikasi.belumDapatDipastikan
          ? urutanBagian
          : const <String>[],
      terapkanUsulanLokasi: terapkanPin,
      terapkanPerbaikanAlamat: terapkanAlamat,
    );
    if (!mounted) return;
    if (berhasil) {
      setState(() {
        _hasil = null;
        _terapkanUsulanLokasi = false;
        _terapkanPerbaikanAlamat = false;
        _bagianDiminta.clear();
        _galatBagianDiminta = null;
        _catatanApi.clear();
        _kebutuhan.clear();
      });
      widget.onBerubah();
      final statusBaru =
          cubit.state.detail?.laporan.statusPenanganan.nilaiDatabase ??
          hasil.statusBaru;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Keputusan tersimpan · $statusBaru')),
      );
    }
  }

  Future<void> _kirimVerifikasiFotoAfter(
    DetailLaporanApi detailApi,
    String keputusan,
  ) async {
    final cubit = _dapatkanCubit();
    if (cubit.state.menyimpanVerifikasiFotoAfter) return;
    final token = widget.akun.token;
    final jadwalId = detailApi.jadwalAktif?.id;
    final fotoId = detailApi.buktiAfter?.id;
    final kode = detailApi.laporan.kodeLaporan ?? widget.kodeLaporan;
    if (token == null ||
        token.isEmpty ||
        jadwalId == null ||
        jadwalId <= 0 ||
        fotoId == null ||
        fotoId <= 0 ||
        kode == null ||
        kode.isEmpty) {
      return;
    }

    final catatanTrim = _catatanFotoAfterCtrl.text.trim();
    if (keputusan == 'minta_foto_ulang') {
      if (catatanTrim.runes.length < 5 || catatanTrim.runes.length > 2000) {
        setState(() {
          _galatCatatanFotoAfter =
              'Catatan permintaan foto ulang wajib diisi 5–2.000 karakter.';
        });
        return;
      }
    } else if (catatanTrim.runes.length > 2000) {
      setState(() {
        _galatCatatanFotoAfter = 'Catatan persetujuan maksimal 2.000 karakter.';
      });
      return;
    }

    setState(() => _galatCatatanFotoAfter = null);
    final berhasil = await cubit.verifikasiFotoAfter(
      token: token,
      kodeLaporan: kode,
      jadwalId: jadwalId,
      fotoId: fotoId,
      keputusan: keputusan,
      catatan: catatanTrim,
    );
    if (!mounted) return;
    if (berhasil) {
      setState(() {
        _catatanFotoAfterCtrl.clear();
        _galatCatatanFotoAfter = null;
      });
      widget.onBerubah();
      final pesan =
          cubit.state.pesanVerifikasiFotoAfterSukses ??
          (keputusan == 'setujui_bukti'
              ? 'Bukti foto after disetujui.'
              : 'Permintaan foto ulang dikirim ke Koordinator.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pesan)),
      );
    }
  }

  void _pratinjauFotoAfterAdmin(String judul, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      judul,
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _panelTinjauanFotoAfterApi(
    DetailLaporanApi detailApi,
    AdminLaporanState apiState,
  ) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = detailApi.laporan.kodeLaporan ?? widget.kodeLaporan ?? 'Laporan';
    final jadwal = detailApi.jadwalAktif;
    final after = detailApi.buktiAfter;
    final riwayat = detailApi.riwayatFotoAfter;
    final sedangSimpan = apiState.menyimpanVerifikasiFotoAfter;
    final konflikKode = apiState.conflictCodeVerifikasiFotoAfter;
    final adaFotoPengganti =
        konflikKode == 'stale_foto_after' &&
        after?.id != null &&
        apiState.fotoIdGagalStale != null &&
        after!.id != apiState.fotoIdGagalStale;
    final daftarErrorField = <String>[
      for (final entry in apiState.fieldErrorsVerifikasiFotoAfter.entries)
        for (final msg in entry.value) msg,
    ];

    return KeyedSubtree(
      key: const ValueKey('panel-tinjauan-foto-after-admin'),
      child: _Panel(
        judul: 'Tinjauan & Bukti Foto After',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (jadwal != null) LabelGlow('Jadwal #${jadwal.id} · ${jadwal.status}'),
              if (after?.id case final fotoId?) LabelGlow('Foto #$fotoId'),
              if (after != null && after.labelStatusValidasi.isNotEmpty)
                LabelGlow(after.labelStatusValidasi),
            ],
          ),
          if (after != null)
            PanelBuktiAfterApi(
              key: ValueKey('panel-bukti-after-admin-${after.id ?? 0}'),
              kodeLaporan: kode,
              buktiAfter: after,
              selesaiPadaUtc:
                  after.selesaiPadaUtc ??
                  jadwal?.selesaiPadaUtc ??
                  detailApi.laporan.selesaiAtUtc,
              sedangMemuat: apiState.memuatDetail,
              tampilkanStatusSelesai:
                  detailApi.laporan.statusPenanganan == StatusPenanganan.selesai,
              tampilkanMetrikLokasi: true,
              judul: after.id != null
                  ? 'Bukti Foto After #${after.id}'
                  : 'Bukti Foto After Terbaru',
              onMuatUlang: _muatUlang,
            ),
          if (apiState.pesanVerifikasiFotoAfterError case final pesanErr?)
            DecoratedBox(
              key: const ValueKey('galat-verifikasi-foto-after-admin'),
              decoration: BoxDecoration(
                color: skema.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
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
                            konflikKode != null
                                ? 'Konflik ($konflikKode): $pesanErr'
                                : pesanErr,
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final err in daftarErrorField)
                      Text(
                        '• $err',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onErrorContainer,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (adaFotoPengganti)
            DecoratedBox(
              key: const ValueKey('info-foto-pengganti-admin'),
              decoration: BoxDecoration(
                color: skema.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Foto pengganti (#${after.id}) telah dimuat dari server. '
                  'Tinjau foto terbaru di atas terlebih dahulu sebelum mengambil keputusan baru.',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: skema.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (detailApi.bolehVerifikasiFotoAfter && after != null) ...[
            const Divider(height: 12),
            Text(
              'Keputusan Admin untuk Foto After #${after.id}',
              style: tema.textTheme.titleSmall,
            ),
            Text(
              'Bandingkan alamat/patokan, foto awal, dan foto after di atas. '
              'Catatan opsional untuk Setujui Bukti, dan wajib 5–2.000 karakter untuk Minta Foto Ulang.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            TextField(
              key: const ValueKey('input-catatan-foto-after-admin'),
              controller: _catatanFotoAfterCtrl,
              enabled: !sedangSimpan,
              maxLines: 3,
              maxLength: 2000,
              onChanged: (_) {
                if (_galatCatatanFotoAfter != null) {
                  setState(() => _galatCatatanFotoAfter = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Catatan Admin (wajib 5–2.000 karakter jika Minta Foto Ulang)',
                hintText:
                    'Contoh: Area sudah sesuai lokasi atau mohon foto ulang agar titik tumpukan terlihat jelas.',
                errorText: _galatCatatanFotoAfter,
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('tombol-setujui-foto-after-admin'),
                  onPressed: sedangSimpan
                      ? null
                      : () => _kirimVerifikasiFotoAfter(
                          detailApi,
                          'setujui_bukti',
                        ),
                  icon: sedangSimpan
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_user_outlined, size: 18),
                  label: const Text('Setujui Bukti'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('tombol-minta-foto-ulang-admin'),
                  onPressed: sedangSimpan
                      ? null
                      : () => _kirimVerifikasiFotoAfter(
                          detailApi,
                          'minta_foto_ulang',
                        ),
                  icon: const Icon(Icons.replay_outlined, size: 18),
                  label: const Text('Minta Foto Ulang'),
                ),
              ],
            ),
          ],
          if (riwayat.isNotEmpty) ...[
            const Divider(height: 16),
            Text(
              'Riwayat Foto After (${riwayat.length})',
              key: const ValueKey('riwayat-foto-after-admin'),
              style: tema.textTheme.titleSmall,
            ),
            for (var idx = 0; idx < riwayat.length; idx++)
              _kartuItemRiwayatFotoAfter(
                context,
                kode: kode,
                item: riwayat[idx],
                indeks: idx,
              ),
          ],
        ],
      ),
    );
  }

  Widget _kartuItemRiwayatFotoAfter(
    BuildContext context, {
    required String kode,
    required BuktiAfterPenugasanApi item,
    required int indeks,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final labelId = item.id != null ? 'Foto #${item.id}' : 'Riwayat #${indeks + 1}';

    return DecoratedBox(
      key: ValueKey('item-riwayat-foto-after-${item.id ?? indeks}'),
      decoration: BoxDecoration(
        color: skema.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: skema.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            if (item.bytes case final bytes?)
              InkWell(
                key: ValueKey('thumb-riwayat-foto-after-${item.id ?? indeks}'),
                onTap: () => _pratinjauFotoAfterAdmin(
                  '$labelId · $kode',
                  bytes,
                ),
                borderRadius: BorderRadius.circular(8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    bytes,
                    width: 84,
                    height: 68,
                    fit: BoxFit.cover,
                  ),
                ),
              )
            else
              Container(
                width: 84,
                height: 68,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: skema.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.photo_outlined, size: 22),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        labelId,
                        style: tema.textTheme.labelLarge,
                      ),
                      if (item.labelStatusValidasi.isNotEmpty)
                        LabelGlow(item.labelStatusValidasi),
                    ],
                  ),
                  if (item.waktuPengambilanUtc case final waktu?)
                    Text(
                      KonversiWaktuJadwal.formatWaktuWib(waktu),
                      style: tema.textTheme.bodySmall,
                    ),
                  if (item.jarakMeter != null || item.akurasiMeter != null)
                    Text(
                      [
                        if (item.jarakMeter != null)
                          'Jarak ${item.jarakMeter!.toStringAsFixed(1)} m',
                        if (item.akurasiMeter != null)
                          'Akurasi ±${item.akurasiMeter!.toStringAsFixed(1)} m',
                      ].join(' · '),
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                  if (item.catatanPenyelesaian case final cat?
                      when cat.trim().isNotEmpty)
                    Text(
                      'Petugas: ${cat.trim()}',
                      style: tema.textTheme.bodySmall,
                    ),
                  if (item.catatanAdmin case final catAdm?
                      when catAdm.trim().isNotEmpty)
                    Text(
                      'Admin: ${catAdm.trim()}',
                      style: tema.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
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

  Future<void> _bukaJadwal(BahanPemeriksaan bahan) async {
    final disimpan = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => JadwalAdmin(
          akun: widget.akun,
          idLaporan: widget.idLaporan,
          kodeLaporan: bahan.laporan.kodeLaporan ?? 'Laporan',
          versiLaporan: bahan.versi,
        ),
      ),
    );
    if (!mounted) return;
    _muatUlang();
    if (disimpan == true) {
      widget.onBerubah();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jadwal dan penugasan tersimpan.')),
      );
    }
  }

  ({FotoLaporan foto, DateTime diunggah})? _fotoJarakJauh(
    BahanPemeriksaan bahan,
  ) {
    for (final bukti in bahan.foto) {
      if (bukti.foto.metadata?.slot == 1) {
        return bukti;
      }
    }
    // Pada mode API, daftar foto awal sudah diurutkan slot 1..3 oleh server;
    // laporan tanpa metadata asal tetap memiliki foto slot 1 pada indeks awal.
    if (_modeApi && bahan.foto.isNotEmpty) {
      return bahan.foto.first;
    }
    return null;
  }

  SidikPemeriksaanLokasiFoto _sidikLokasiFoto(
    BahanPemeriksaan bahan,
    FotoLaporan fotoSlot1,
  ) => SidikPemeriksaanLokasiFoto(
    idLaporan: bahan.laporan.idLaporan ?? widget.idLaporan,
    hashFotoJarakJauh: fotoSlot1.hash,
    latitudePin: bahan.laporan.latitude,
    longitudePin: bahan.laporan.longitude,
    kecamatanPin: bahan.laporan.kecamatan,
    alamatPetaPin: bahan.laporan.alamatPeta,
  );

  Future<void> _periksaLokasiFoto(
    BahanPemeriksaan bahan,
    FotoLaporan fotoSlot1,
  ) async {
    if (_memeriksaLokasiFoto || !identical(SesiAkun.aktif, widget.akun)) return;
    final urutan = ++_urutanPeriksaLokasi;
    final sidik = _sidikLokasiFoto(bahan, fotoSlot1);
    setState(() {
      _memeriksaLokasiFoto = true;
    });
    try {
      HasilPemeriksaanLokasiFoto? hasil;
      if (_modeApi && widget.pemeriksaLokasiFoto == null) {
        final token = widget.akun.token;
        if (token == null || token.isEmpty) {
          if (mounted) {
            setState(() => _memeriksaLokasiFoto = false);
            tanganiSesiBerakhir(context);
          }
          return;
        }
        final kode = (bahan.laporan.kodeLaporan ?? widget.kodeLaporan ?? '')
            .trim();
        if (kode.isEmpty) {
          hasil = HasilPemeriksaanLokasiFoto(
            status: StatusKecocokanLokasiFoto.gagalMemeriksa,
            ringkasan: 'Kode laporan tidak tersedia untuk analisis server.',
            alasan: 'Muat ulang detail laporan lalu coba kembali.',
            sidik: sidik,
            diperiksaAtUtc: DateTime.now().toUtc(),
            sumberAnalisis: 'Google Cloud Vision API',
          );
        } else {
          hasil = await _dapatkanCubit().analisisLokasiFoto(
            token: token,
            kodeLaporan: kode,
            sidik: sidik,
          );
        }
      } else {
        // Jalur lokal SQLite atau injeksi pemeriksa khusus:
        // gunakan citra asli slot 1 tanpa stempel melalui proxy lokal.
        hasil = await _pemeriksaLokasi.periksa(
          bytesFotoTanpaStempel: Uint8List.fromList(fotoSlot1.dataFoto),
          mimeType: fotoSlot1.mimeType,
          sidik: sidik,
        );
      }
      if (!mounted || urutan != _urutanPeriksaLokasi) return;
      if (hasil == null) {
        setState(() => _memeriksaLokasiFoto = false);
        return;
      }
      RiwayatSesiPemeriksaanLokasiFoto.simpan(hasil);
      setState(() {
        _hasilLokasiFoto = hasil;
        _memeriksaLokasiFoto = false;
      });
    } catch (_) {
      if (!mounted || urutan != _urutanPeriksaLokasi) return;
      final gagal = HasilPemeriksaanLokasiFoto(
        status: StatusKecocokanLokasiFoto.gagalMemeriksa,
        ringkasan: 'Pemeriksaan lokasi foto gagal dijalankan.',
        alasan:
            'Terjadi kesalahan saat memanggil layanan pemeriksaan foto. '
            'Coba lagi atau periksa foto secara manual.',
        sidik: sidik,
        diperiksaAtUtc: DateTime.now().toUtc(),
      );
      RiwayatSesiPemeriksaanLokasiFoto.simpan(gagal);
      setState(() {
        _hasilLokasiFoto = gagal;
        _memeriksaLokasiFoto = false;
      });
    }
  }

  Widget _panelPemeriksaanLokasiFoto(BahanPemeriksaan bahan) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final laporan = bahan.laporan;
    final buktiSlot1 = _fotoJarakJauh(bahan);
    final fotoSlot1 = buktiSlot1?.foto;
    final metaSlot1 = fotoSlot1?.metadata;

    final sidikSaatIni = fotoSlot1 == null
        ? null
        : _sidikLokasiFoto(bahan, fotoSlot1);
    final hasilTersimpan =
        _hasilLokasiFoto ??
        RiwayatSesiPemeriksaanLokasiFoto.ambil(
          laporan.idLaporan ?? widget.idLaporan,
        );
    final alasanUlang = (hasilTersimpan != null && sidikSaatIni != null)
        ? hasilTersimpan.sidik.alasanPerluPeriksaUlang(sidikSaatIni)
        : null;
    final perluPeriksaUlang = alasanUlang != null;

    final jarakGpsKePin =
        (metaSlot1 != null &&
            metaSlot1.asal == AsalFoto.kamera &&
            metaSlot1.lokasiTersedia)
        ? AnalisisLokasiFoto.hitungJarakMeter(
            laporan.latitude,
            laporan.longitude,
            metaSlot1.latitude!,
            metaSlot1.longitude!,
          )
        : null;

    final labelTombolUtama = _memeriksaLokasiFoto
        ? 'Memeriksa foto…'
        : perluPeriksaUlang
        ? 'Periksa Ulang Kecocokan Foto'
        : (hasilTersimpan?.perluCobaLagi ?? false)
        ? 'Coba lagi'
        : 'Periksa Kecocokan Foto';

    return _Panel(
      judul: 'Pemeriksaan Lokasi Foto',
      children: [
        Text(
          'Alat bantu ini memeriksa foto slot 1 jarak jauh (citra asli tanpa '
          'stempel) melalui Google Cloud Vision API (deteksi landmark & OCR) '
          'untuk membandingkan petunjuk lokasi visual dengan pin laporan. '
          'Keputusan akhir tetap berada di tangan Admin.',
          style: tema.textTheme.bodySmall?.copyWith(
            color: skema.onSurfaceVariant,
          ),
        ),
        if (fotoSlot1 == null)
          _KotakInfoLokasiFoto(
            ikon: Icons.photo_library_outlined,
            warnaLatar: skema.surfaceContainerHigh,
            warnaTeks: skema.onSurfaceVariant,
            judul: 'Foto jarak jauh (slot 1) tidak tersedia',
            pesan:
                'Laporan lama ini tidak memiliki penanda slot atau foto jarak '
                'jauh (slot 1), sehingga pemeriksaan lokasi foto jarak jauh '
                'tidak dapat dijalankan.',
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: skema.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: skema.outlineVariant),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 112,
                    height: 80,
                    child: Image.memory(
                      Uint8List.fromList(fotoSlot1.dataFoto),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Foto slot 1 · Area dari jarak jauh (tanpa stempel)',
                        style: tema.textTheme.titleSmall,
                      ),
                      Text(
                        'Berkas · ${fotoSlot1.namaBerkas} · Sumber · ${metaSlot1?.asal.nilaiDatabase ?? 'Tidak tercatat'}',
                        style: tema.textTheme.bodySmall,
                      ),
                      if (metaSlot1?.diambilAtUtc case final waktuAmbil?)
                        Text(
                          'Waktu jepretan · ${waktuWibWarga(waktuAmbil)}',
                          style: tema.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        // Konteks lokasi: dipisahkan tegas dari petunjuk hasil analisis visual
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: skema.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: skema.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                'Data lokasi referensi (konteks, bukan hasil analisis visual)',
                style: tema.textTheme.titleSmall,
              ),
              _BarisKonteksLokasi(
                ikon: Icons.place_outlined,
                judul: 'Pin lokasi sampah',
                isi:
                    '${laporan.latitude.toStringAsFixed(6)}, '
                    '${laporan.longitude.toStringAsFixed(6)} · '
                    'Kecamatan ${laporan.kecamatan}'
                    '${laporan.alamatPeta == null ? '' : '\n${laporan.alamatPeta}'}',
              ),
              _BarisKonteksLokasi(
                ikon: Icons.my_location,
                judul: 'Koordinat pengambilan foto (GPS kamera)',
                isi: metaSlot1 == null
                    ? 'Tidak tersedia pada laporan lama.'
                    : metaSlot1.asal == AsalFoto.galeri
                    ? 'Tidak berlaku (foto berasal dari galeri).'
                    : metaSlot1.lokasiTersedia
                    ? '${metaSlot1.latitude!.toStringAsFixed(6)}, '
                          '${metaSlot1.longitude!.toStringAsFixed(6)}'
                          '${metaSlot1.akurasiMeter == null ? '' : ' (±${metaSlot1.akurasiMeter!.round()} m)'}'
                          '${metaSlot1.keteranganLokasi == null ? '' : '\n${metaSlot1.keteranganLokasi}'}'
                          '${jarakGpsKePin == null ? '' : '\nJarak GPS kamera ke pin: ${AnalisisLokasiFoto.formatJarak(jarakGpsKePin)}'}'
                    : 'Koordinat pengambilan foto belum tersedia saat jepretan.',
              ),
              Text(
                'Catatan: GPS kamera hanya ditampilkan sebagai konteks dan '
                'tidak dipakai sebagai pengganti hasil analisis visual.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              key: const ValueKey('tombol-periksa-lokasi-foto'),
              onPressed: fotoSlot1 == null || _memeriksaLokasiFoto
                  ? null
                  : () => _periksaLokasiFoto(bahan, fotoSlot1),
              icon: _memeriksaLokasiFoto
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      perluPeriksaUlang ||
                              (hasilTersimpan?.perluCobaLagi ?? false)
                          ? Icons.refresh
                          : Icons.document_scanner_outlined,
                    ),
              label: Text(labelTombolUtama),
            ),
            if (hasilTersimpan != null &&
                fotoSlot1 != null &&
                !_memeriksaLokasiFoto &&
                !perluPeriksaUlang &&
                !hasilTersimpan.perluCobaLagi)
              OutlinedButton.icon(
                key: const ValueKey('coba-lagi-lokasi-foto'),
                onPressed: () => _periksaLokasiFoto(bahan, fotoSlot1),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Coba lagi'),
              ),
          ],
        ),
        if (_memeriksaLokasiFoto)
          const LinearProgressIndicator(
            semanticsLabel: 'Memeriksa kecocokan lokasi foto jarak jauh',
          ),
        if (perluPeriksaUlang)
          _KotakInfoLokasiFoto(
            ikon: Icons.update_outlined,
            warnaLatar: skema.errorContainer,
            warnaTeks: skema.onErrorContainer,
            judul: 'Perlu diperiksa ulang',
            pesan: alasanUlang,
          ),
        if (hasilTersimpan != null)
          _KartuHasilAnalisisVisual(
            hasil: hasilTersimpan,
            usang: perluPeriksaUlang,
            onCobaLagi: fotoSlot1 == null || _memeriksaLokasiFoto
                ? null
                : () => _periksaLokasiFoto(bahan, fotoSlot1),
          ),
      ],
    );
  }

  KlarifikasiLaporan? _usulanLokasi(BahanPemeriksaan bahan) {
    for (final data in bahan.klarifikasi) {
      if (data.idPermintaan == bahan.laporan.idVerifikasiTerakhir &&
          data.idTindakLanjut == null &&
          data.lokasiUsulan != null) {
        return data;
      }
    }
    return null;
  }

  List<Widget> _bukti(
    BahanPemeriksaan bahan, {
    DetailLaporanApi? detailApi,
    AdminLaporanState? apiState,
  }) {
    final laporan = bahan.laporan;
    final titik = LatLng(laporan.latitude, laporan.longitude);
    final status = laporan.statusPenanganan.nilaiDatabase;
    final bisaTinjau = _modeApi
        ? (detailApi?.adaBalasanBelumDitinjau == true &&
              detailApi?.menungguBalasanWarga != true)
        : (status == HasilVerifikasi.belumDapatDipastikan.statusBaru &&
              bahan.klarifikasi.any(
                (data) =>
                    data.idPermintaan == laporan.idVerifikasiTerakhir &&
                    data.idTindakLanjut == null,
              ));
    final usulan = _modeApi
        ? detailApi?.balasanAktifUntukDitinjau?.lokasiUsulan
        : _usulanLokasi(bahan)?.lokasiUsulan;
    final valid =
        bahan.keputusan.isNotEmpty &&
        HasilVerifikasi.sesuai.cocok(bahan.keputusan.first['hasil_tampil']);

    final kolomBukti = <Widget>[
      _Panel(
        judul: 'Foto asli',
        children: [
          if (bahan.foto.isEmpty) const Text('Foto tidak tersedia.'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final bukti in bahan.foto)
                _FotoPemeriksaan(
                  foto: bukti.foto,
                  kodeLaporan: laporan.kodeLaporan ?? 'Laporan',
                  diunggah: bukti.diunggah,
                ),
            ],
          ),
        ],
      ),
      _Panel(
        judul: 'Deskripsi, kategori, dan jenis sampah',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              LabelGlow(bahan.kategori, icon: Icons.category_outlined),
              for (final item in bahan.jenis) LabelGlow(item.namaJenis),
            ],
          ),
          SelectableText(laporan.deskripsiLaporan),
        ],
      ),
      _Panel(
        judul: 'Lokasi kejadian dan waktu pengiriman',
        children: [
          if (laporan.alamatPeta case final alamat?) SelectableText(alamat),
          SelectableText('${laporan.kecamatan} · ${laporan.deskripsiLokasi}'),
          SelectableText(
            '${laporan.latitude.toStringAsFixed(6)}, '
            '${laporan.longitude.toStringAsFixed(6)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            laporan.metodeLokasi == MetodeLokasi.perangkat
                ? 'Sumber pin · Lokasi perangkat'
                : 'Sumber pin · Titik pada peta',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            'Lokasi dikonfirmasi · ${waktuWibWarga(laporan.lokasiDikonfirmasiAtUtc)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            'Laporan tersimpan · ${waktuWibWarga(laporan.dibuatAtUtc)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          SizedBox(
            height: 280,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: PetaLaporan(pusatAwal: titik, titik: titik),
            ),
          ),
        ],
      ),
      if (bahan.klarifikasi.isNotEmpty) ...[
        for (final data in bahan.klarifikasi)
          KartuRiwayatKlarifikasi(klarifikasi: data),
        if (bisaTinjau && usulan != null)
          _Panel(
            judul: 'Peta usulan lokasi terbaru',
            children: [
              if (usulan.alamatPeta case final alamat?) Text(alamat),
              Text('${usulan.kecamatan} · ${usulan.patokan}'),
              Text(
                'Usulan: ${usulan.latitude.toStringAsFixed(6)}, '
                '${usulan.longitude.toStringAsFixed(6)} · '
                'Pin awal: ${titik.latitude.toStringAsFixed(6)}, '
                '${titik.longitude.toStringAsFixed(6)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              SizedBox(
                height: 240,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: PetaLaporan(
                    pusatAwal: LatLng(usulan.latitude, usulan.longitude),
                    titik: LatLng(usulan.latitude, usulan.longitude),
                    labelTitik: 'Usulan lokasi Warga',
                    titikSekunder: titik,
                    labelTitikSekunder: 'Pin laporan awal',
                  ),
                ),
              ),
            ],
          ),
      ],
      _Panel(
        judul: 'Hasil pemeriksaan foto',
        children: [
          if (bahan.foto.length != 3)
            Text('Laporan ini memiliki ${bahan.foto.length} foto.'),
          if (bahan.foto.length < 2)
            const Text(
              'Minimal 2 foto diperlukan untuk perbandingan kemiripan.',
            )
          else
            FutureBuilder<({List<PasanganFoto>? data, String? galat})>(
              future: _pasangan,
              builder: (context, snapshot) {
                final tema = Theme.of(context);
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      const LinearProgressIndicator(),
                      Text(
                        'Membandingkan sidik piksel (SHA-256) dan pola (dHash) foto…',
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  );
                }
                final pesanGalat = snapshot.hasError
                    ? _pesanGalatBandingFoto(snapshot.error)
                    : snapshot.data?.galat;
                if (pesanGalat != null) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      _KotakInfoLokasiFoto(
                        ikon: Icons.error_outline,
                        warnaLatar: tema.colorScheme.errorContainer,
                        warnaTeks: tema.colorScheme.onErrorContainer,
                        judul: 'Perbandingan foto gagal diproses',
                        pesan:
                            '$pesanGalat '
                            'Admin tetap dapat menilai foto secara visual dan menyimpan keputusan.',
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const ValueKey('coba-lagi-banding-foto'),
                          onPressed: () => _ulangBandingFoto(bahan),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Coba bandingkan lagi'),
                        ),
                      ),
                    ],
                  );
                }
                final hasil = snapshot.data?.data;
                if (hasil == null || hasil.isEmpty) {
                  return const Text('Perbandingan foto belum tersedia.');
                }
                final adaMirip = hasil.any(PemeriksaanFoto.terlaluMirip);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    if (adaMirip)
                      _KotakInfoLokasiFoto(
                        ikon: Icons.warning_amber_rounded,
                        warnaLatar: tema.colorScheme.errorContainer,
                        warnaTeks: tema.colorScheme.onErrorContainer,
                        judul: 'Ada pasangan foto identik atau terlalu mirip',
                        pesan:
                            'Selisih pola ≤ ${PemeriksaanFoto.ambangMiripBit}/64 atau piksel identik. '
                            'Periksa kembali apakah foto diambil dari sudut berbeda.',
                      ),
                    for (final item in hasil)
                      Text(
                        'Foto ${item.pertama} dan ${item.kedua} · '
                        '${item.identik ? 'Identik' : 'Berbeda secara piksel'}'
                        ' · Selisih pola ${item.jarakPola}/64'
                        '${PemeriksaanFoto.terlaluMirip(item) ? ' · Perlu perhatian' : ''}',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: PemeriksaanFoto.terlaluMirip(item)
                              ? tema.colorScheme.error
                              : null,
                          fontWeight: PemeriksaanFoto.terlaluMirip(item)
                              ? FontWeight.w600
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    ];

    final kolomTindakan = <Widget>[
      if (_modeApi &&
          detailApi != null &&
          apiState != null &&
          (detailApi.buktiAfter != null ||
              detailApi.riwayatFotoAfter.isNotEmpty ||
              detailApi.fotoAfterPerluVerifikasi ||
              detailApi.jadwalAktif?.statusSelesai == true))
        _panelTinjauanFotoAfterApi(detailApi, apiState),
      _panelPemeriksaanLokasiFoto(bahan),
      if (_modeApi && detailApi != null && apiState != null) ...[
        if (detailApi.bolehSimpanKeputusan)
          ..._keputusanApi(detailApi, apiState)
        else if (detailApi.menungguBalasanWarga)
          _Panel(
            judul: 'Menunggu jawaban Warga',
            children: [
              const Text(
                'Laporan sedang menunggu balasan klarifikasi dari Warga. '
                'Keputusan lanjutan tersedia setelah Warga mengirim balasan.',
              ),
              if (detailApi.permintaanKlarifikasiAktif?.kebutuhanKlarifikasi
                  case final kebutuhan?
                  when kebutuhan.isNotEmpty)
                SelectableText('Permintaan aktif · $kebutuhan'),
            ],
          )
        else
          _Panel(
            judul: 'Status Keputusan & Penjadwalan',
            children: [
              Text(
                'Status saat ini: ${laporan.statusPenanganan.nilaiDatabase} '
                '(versi ${detailApi.versi}).',
              ),
              if (detailApi.bolehBuatJadwal)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const ValueKey('tombol-buat-jadwal-api'),
                    onPressed: () async {
                      final tersimpan = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HalamanBuatJadwalAdminApi(
                            akun: widget.akun,
                            detailLaporan: detailApi,
                          ),
                        ),
                      );
                      if (!mounted) return;
                      await _muatApi();
                      if (tersimpan == true) {
                        widget.onBerubah();
                      }
                    },
                    icon: const Icon(Icons.event_available_outlined),
                    label: const Text('Buat Jadwal'),
                  ),
                )
              else if (detailApi.jadwalAktif case final jadwalAktif?) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LabelGlow(jadwalAktif.status),
                    LabelGlow('Jadwal #${jadwalAktif.id}'),
                  ],
                ),
                Text(
                  jadwalAktif.rentangWaktuWib,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  jadwalAktif.ringkasanTim,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('tombol-lihat-jadwal-api'),
                    onPressed: () {
                      Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HalamanDetailJadwalAdminApi(
                            akun: widget.akun,
                            jadwalId: jadwalAktif.id,
                            ringkasanAwal: jadwalAktif,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: const Text('Lihat Detail Jadwal'),
                  ),
                ),
              ],
            ],
          ),
      ] else ...[
        if (laporan.statusPenanganan == StatusPenanganan.baru || bisaTinjau)
          ..._keputusan(bahan)
        else if (status == HasilVerifikasi.belumDapatDipastikan.statusBaru)
          const _Panel(
            judul: 'Menunggu jawaban Warga',
            children: [
              Text('Klarifikasi akan muncul pada laporan ini setelah dikirim.'),
            ],
          ),
        if (valid && status == 'Diterima')
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: FilledButton.icon(
              onPressed: () => _bukaJadwal(bahan),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Jadwalkan Pengangkutan'),
            ),
          ),
        if (valid && status == 'Diproses')
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: OutlinedButton.icon(
              onPressed: () => _bukaJadwal(bahan),
              icon: const Icon(Icons.calendar_today_outlined),
              label: const Text('Lihat Jadwal Pengangkutan'),
            ),
          ),
      ],
      if (bahan.keputusan.isNotEmpty) ...[
        for (final item in bahan.keputusan)
          _Panel(
            judul: 'Riwayat keputusan · ${item['hasil_tampil']}',
            children: [
              Text(
                '${item['nama_admin']} · '
                '${waktuWibWarga(DateTime.parse(item['diperiksa_at_utc'] as String))}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (((item['alasan'] as String?) ?? '').isNotEmpty)
                Text('Alasan · ${item['alasan']}'),
              if (((item['catatan'] as String?) ?? '').isNotEmpty &&
                  item['catatan'] != item['alasan'])
                Text('Catatan · ${item['catatan']}'),
              if (item['kebutuhan_klarifikasi'] != null &&
                  '${item['kebutuhan_klarifikasi']}'.trim().isNotEmpty)
                Text(
                  'Kebutuhan klarifikasi · ${item['kebutuhan_klarifikasi']}',
                ),
              if (item['terapkan_usulan_lokasi'] == true)
                const LabelGlow(
                  'Usulan lokasi diterapkan',
                  icon: Icons.where_to_vote_outlined,
                ),
              if (item['kode_utama'] != null)
                Text('Laporan utama · ${item['kode_utama']}'),
              for (final baris in bahan.checklist)
                if (baris['id_verifikasi'] == item['id_verifikasi'])
                  Text(
                    '${IndikatorVerifikasi.values.byName(baris['indikator'] as String).label}'
                    ' · ${baris['hasil']}'
                    '${(baris['temuan'] as String).isEmpty ? '' : '\n${baris['temuan']}'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
            ],
          ),
      ],
      for (final aktivitas in bahan.aktivitas)
        KartuAktivitasPengangkutan(aktivitas: aktivitas),
      _Panel(
        judul: 'Perkembangan laporan',
        children: [
          for (final item in bahan.riwayatStatus)
            Text(
              '${item['status_lama'] ?? 'Laporan dikirim'} → ${item['status_baru']}\n'
              '${waktuWibWarga(DateTime.parse(item['diubah_at_utc'] as String))}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    ];

    return [
      LayoutBuilder(
        builder: (context, batas) {
          if (batas.maxWidth >= 960) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 18,
              children: [
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: kolomBukti,
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: kolomTindakan,
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...kolomBukti, ...kolomTindakan],
          );
        },
      ),
    ];
  }

  List<Widget> _keputusanApi(
    DetailLaporanApi detail,
    AdminLaporanState apiState,
  ) {
    final laporan = detail.laporan;
    final balasanAktif = detail.balasanAktifUntukDitinjau;
    final usulan = balasanAktif?.lokasiUsulan;
    final perbaikanAlamat = balasanAktif?.perbaikanAlamat;
    final adaPerbaikanAlamat = balasanAktif?.adaPerbaikanAlamat == true;
    final sedangSimpan = apiState.menyimpanKeputusan;
    final skema = Theme.of(context).colorScheme;
    final tema = Theme.of(context);

    return [
      Form(
        key: _form,
        child: _Panel(
          judul: 'Keputusan Admin',
          children: [
            Text('Pemeriksa · ${widget.akun.nama} · Versi ${detail.versi}'),
            DropdownButtonFormField<HasilVerifikasi>(
              key: ValueKey('hasil-verifikasi-api-${detail.versi}'),
              initialValue: _hasil,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hasil verifikasi'),
              items: [
                for (final hasil in HasilVerifikasi.values)
                  DropdownMenuItem(
                    value: hasil,
                    child: Text('${hasil.label} → ${hasil.statusBaru}'),
                  ),
              ],
              onChanged: sedangSimpan
                  ? null
                  : (hasil) {
                      setState(() {
                        _hasil = hasil;
                        if (hasil != HasilVerifikasi.sesuai) {
                          _terapkanUsulanLokasi = false;
                          _terapkanPerbaikanAlamat = false;
                        }
                        if (hasil != HasilVerifikasi.belumDapatDipastikan) {
                          _galatBagianDiminta = null;
                        }
                      });
                      _dapatkanCubit().bersihkanStatusSimpan();
                    },
              validator: (hasil) =>
                  hasil == null ? 'Pilih hasil verifikasi.' : null,
            ),
            if (_hasil case final hasil?)
              Text(
                'Status setelah simpan · ${hasil.statusBaru}',
                style: tema.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            TextFormField(
              key: const ValueKey('catatan-verifikasi-api'),
              controller: _catatanApi,
              enabled: !sedangSimpan,
              maxLines: 3,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Catatan verifikasi (opsional)',
                hintText: 'Catatan singkat alasan keputusan (maksimal 2.000 karakter)',
              ),
              validator: (teks) {
                final bersih = teks?.trim() ?? '';
                if (bersih.runes.length > 2000) {
                  return 'Catatan maksimal 2.000 karakter.';
                }
                return null;
              },
            ),
            if (_hasil == HasilVerifikasi.belumDapatDipastikan) ...[
              Material(
                color: skema.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: _galatBagianDiminta != null
                        ? skema.error
                        : skema.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Bagian yang perlu diperbaiki Warga (wajib minimal satu)',
                        style: tema.textTheme.titleSmall,
                      ),
                      for (final kodeBagian in BagianKlarifikasi.semua)
                        CheckboxListTile(
                          key: ValueKey('checkbox-bagian-$kodeBagian'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _bagianDiminta.contains(kodeBagian),
                          onChanged: sedangSimpan
                              ? null
                              : (dipilih) => setState(() {
                                  if (dipilih == true) {
                                    _bagianDiminta.add(kodeBagian);
                                  } else {
                                    _bagianDiminta.remove(kodeBagian);
                                  }
                                  if (_bagianDiminta.isNotEmpty) {
                                    _galatBagianDiminta = null;
                                  }
                                }),
                          title: Text(BagianKlarifikasi.label(kodeBagian)),
                          subtitle: Text(
                            kodeBagian == BagianKlarifikasi.isianAlamat
                                ? 'Buka tombol Edit Alamat/patokan di Detail Laporan Warga.'
                                : 'Buka tombol Edit Foto untuk mengunggah 1–3 foto koreksi.',
                          ),
                        ),
                      if (_galatBagianDiminta case final pesan?)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            pesan,
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              TextFormField(
                key: const ValueKey('kebutuhan-klarifikasi-api'),
                controller: _kebutuhan,
                enabled: !sedangSimpan,
                maxLines: 3,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Informasi yang perlu dilengkapi warga',
                  hintText: 'Jelaskan bukti/foto atau perbaikan alamat yang dibutuhkan.',
                ),
                validator: (teks) {
                  final bersih = teks?.trim() ?? '';
                  if (bersih.isEmpty) {
                    return 'Kebutuhan klarifikasi wajib diisi.';
                  }
                  if (bersih.runes.length > 2000) {
                    return 'Kebutuhan klarifikasi maksimal 2.000 karakter.';
                  }
                  return null;
                },
              ),
            ],
            if (_hasil == HasilVerifikasi.sesuai && adaPerbaikanAlamat)
              Material(
                color: skema.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: skema.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      if (perbaikanAlamat != null)
                        PanelPerbandinganAlamatKlarifikasi(
                          perbaikan: perbaikanAlamat,
                          fallbackAlamatSebelumnya: laporan.alamatPeta,
                          fallbackPatokanSebelumnya: laporan.deskripsiLokasi,
                          tampilkanBadgeDiterapkan: false,
                        ),
                      CheckboxListTile(
                        key: const ValueKey(
                          'checkbox-terapkan-perbaikan-alamat',
                        ),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _terapkanPerbaikanAlamat,
                        onChanged: sedangSimpan
                            ? null
                            : (val) => setState(
                                () => _terapkanPerbaikanAlamat = val ?? false,
                              ),
                        title: const Text('Terapkan perbaikan alamat'),
                        subtitle: Text(
                          _terapkanPerbaikanAlamat
                              ? 'Alamat/patokan laporan akan diperbarui sesuai usulan Warga (koordinat tetap sama).'
                              : 'Alamat/patokan laporan saat ini tetap dipertahankan (default).',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_hasil == HasilVerifikasi.sesuai && usulan != null)
              Material(
                color: skema.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: skema.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Text(
                        'Perbandingan pin lokasi laporan',
                        style: tema.textTheme.titleSmall,
                      ),
                      _BarisKonteksLokasi(
                        ikon: Icons.place_outlined,
                        judul: 'Lokasi laporan saat ini',
                        isi:
                            '${laporan.kecamatan} · ${laporan.deskripsiLokasi}\n'
                            '${laporan.latitude.toStringAsFixed(6)}, '
                            '${laporan.longitude.toStringAsFixed(6)}'
                            '${laporan.alamatPeta == null ? '' : '\n${laporan.alamatPeta}'}',
                      ),
                      _BarisKonteksLokasi(
                        ikon: Icons.edit_location_alt_outlined,
                        judul: 'Usulan lokasi dari balasan Warga',
                        isi:
                            '${usulan.kecamatan} · ${usulan.patokan}\n'
                            '${usulan.latitude.toStringAsFixed(6)}, '
                            '${usulan.longitude.toStringAsFixed(6)}'
                            '${usulan.alamatPeta == null ? '' : '\n${usulan.alamatPeta}'}',
                      ),
                      CheckboxListTile(
                        key: const ValueKey('checkbox-terapkan-usulan-lokasi'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _terapkanUsulanLokasi,
                        onChanged: sedangSimpan
                            ? null
                            : (val) => setState(
                                () => _terapkanUsulanLokasi = val ?? false,
                              ),
                        title: const Text(
                          'Terapkan usulan lokasi Warga sebagai lokasi laporan',
                        ),
                        subtitle: Text(
                          _terapkanUsulanLokasi
                              ? 'Pin laporan akan diperbarui ke usulan Warga saat disimpan.'
                              : 'Pin laporan saat ini tetap dipertahankan (default).',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      if (apiState.pesanSimpanError case final pesan?)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DecoratedBox(
            key: const ValueKey('galat-simpan-verifikasi-api'),
            decoration: BoxDecoration(
              color: skema.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Icon(Icons.error_outline, color: skema.onErrorContainer),
                      Expanded(
                        child: Text(
                          apiState.conflictCodeSimpan != null
                              ? 'Konflik (${apiState.conflictCodeSimpan}): $pesan '
                                    'Detail terbaru sudah dimuat ulang; tinjau ulang sebelum menyimpan.'
                              : pesan,
                          style: TextStyle(color: skema.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                  for (final entry in apiState.fieldErrorsSimpan.entries)
                    for (final err in entry.value)
                      Text(
                        '• $err',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onErrorContainer,
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      FilledButton.icon(
        key: const ValueKey('tombol-simpan-keputusan-api'),
        onPressed: sedangSimpan ? null : () => _simpanApi(detail),
        icon: sedangSimpan
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check_circle_outline),
        label: Text(sedangSimpan ? 'Menyimpan…' : 'Simpan Keputusan'),
      ),
    ];
  }

  List<Widget> _keputusan(BahanPemeriksaan bahan) {
    final usulan = _usulanLokasi(bahan);
    return [
      Form(
        key: _form,
        child: _Panel(
          judul: 'Keputusan Admin',
          children: [
            Text('Pemeriksa · ${widget.akun.nama}'),
            DropdownButtonFormField<HasilVerifikasi>(
              initialValue: _hasil,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hasil verifikasi'),
              items: [
                for (final hasil in HasilVerifikasi.values)
                  DropdownMenuItem(value: hasil, child: Text(hasil.label)),
              ],
              onChanged: _menyimpan
                  ? null
                  : (hasil) => setState(() => _hasil = hasil),
              validator: (hasil) =>
                  hasil == null ? 'Pilih hasil verifikasi.' : null,
            ),
            if (_hasil case final hasil?)
              Text('Status setelah simpan · ${hasil.statusBaru}'),
            if (_hasil == HasilVerifikasi.sesuai && usulan != null)
              DropdownButtonFormField<int>(
                initialValue: _idLokasiPilihan,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Titik yang disetujui',
                ),
                items: [
                  const DropdownMenuItem(
                    value: 0,
                    child: Text('Titik laporan saat ini'),
                  ),
                  DropdownMenuItem(
                    value: usulan.id,
                    child: const Text('Usulan terbaru dari Warga'),
                  ),
                ],
                onChanged: _menyimpan
                    ? null
                    : (id) => setState(() => _idLokasiPilihan = id),
                validator: (id) => id == null
                    ? 'Pilih titik yang akan dipakai Petugas.'
                    : null,
              ),
            if (_hasil == HasilVerifikasi.belumDapatDipastikan)
              _kolom(
                _kebutuhan,
                'Informasi yang perlu dilengkapi warga',
                wajib: true,
              ),
          ],
        ),
      ),
      if (_galat != null) _pesanGalat(),
      if (_perluMuatUlang)
        OutlinedButton(
          onPressed: _muatUlang,
          child: const Text('Muat laporan terbaru'),
        )
      else
        FilledButton(
          onPressed: _menyimpan ? null : () => _simpan(bahan),
          child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan Keputusan'),
        ),
    ];
  }

  Widget _kolom(
    TextEditingController controller,
    String label, {
    bool wajib = false,
  }) => TextFormField(
    controller: controller,
    enabled: !_menyimpan,
    maxLines: 3,
    maxLength: 2000,
    decoration: InputDecoration(labelText: label),
    validator: (teks) => wajib && (teks?.trim().isEmpty ?? true)
        ? 'Bagian ini wajib diisi.'
        : null,
  );

  Widget _pesanGalat() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      _galat!,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.judul, required this.children});

  final String judul;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(judul, style: Theme.of(context).textTheme.titleMedium),
          ...children,
        ],
      ),
    ),
  );
}

class _BarisKonteksLokasi extends StatelessWidget {
  const _BarisKonteksLokasi({
    required this.ikon,
    required this.judul,
    required this.isi,
  });

  final IconData ikon;
  final String judul;
  final String isi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(ikon, size: 18, color: tema.colorScheme.primary),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                judul,
                style: tema.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(isi, style: tema.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _KotakInfoLokasiFoto extends StatelessWidget {
  const _KotakInfoLokasiFoto({
    required this.ikon,
    required this.warnaLatar,
    required this.warnaTeks,
    required this.judul,
    required this.pesan,
  });

  final IconData ikon;
  final Color warnaLatar;
  final Color warnaTeks;
  final String judul;
  final String pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: warnaLatar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(ikon, size: 19, color: warnaTeks),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    judul,
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: warnaTeks,
                    ),
                  ),
                  Text(
                    pesan,
                    style: tema.textTheme.bodySmall?.copyWith(color: warnaTeks),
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

class _KartuHasilAnalisisVisual extends StatelessWidget {
  const _KartuHasilAnalisisVisual({
    required this.hasil,
    required this.usang,
    required this.onCobaLagi,
  });

  final HasilPemeriksaanLokasiFoto hasil;
  final bool usang;
  final VoidCallback? onCobaLagi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    final (warnaBadgeLatar, warnaBadgeTeks, ikon) = switch (hasil.status) {
      StatusKecocokanLokasiFoto.terindikasiCocok => (
        gelap ? const Color(0xFF1F4236) : const Color(0xFFDCF6EB),
        gelap ? const Color(0xFFA7F0D3) : const Color(0xFF0E684B),
        Icons.verified_outlined,
      ),
      StatusKecocokanLokasiFoto.terindikasiTidakCocok => (
        skema.errorContainer,
        skema.onErrorContainer,
        Icons.wrong_location_outlined,
      ),
      StatusKecocokanLokasiFoto.belumDapatDipastikan => (
        gelap ? const Color(0xFF483A26) : const Color(0xFFFFF0CF),
        gelap ? const Color(0xFFFFDEA1) : const Color(0xFF75501C),
        Icons.help_outline,
      ),
      StatusKecocokanLokasiFoto.layananBelumDikonfigurasi => (
        skema.surfaceContainerHigh,
        skema.onSurfaceVariant,
        Icons.settings_outlined,
      ),
      StatusKecocokanLokasiFoto.gagalMemeriksa => (
        skema.errorContainer,
        skema.onErrorContainer,
        Icons.error_outline,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: usang
            ? skema.surfaceContainerLow.withValues(alpha: 0.7)
            : skema.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: usang ? skema.error : skema.outlineVariant,
        ),
      ),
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
                'Hasil analisis visual & pencocokan',
                style: tema.textTheme.titleSmall,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: warnaBadgeLatar,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      Icon(ikon, size: 15, color: warnaBadgeTeks),
                      Flexible(
                        child: Text(
                          hasil.status.label,
                          style: TextStyle(
                            color: warnaBadgeTeks,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasil.kodeStatusHttp case final kode?)
                LabelGlow('HTTP $kode', icon: Icons.http),
              if (usang)
                LabelGlow('Hasil lama · usang', icon: Icons.history_outlined),
            ],
          ),
          Text(
            hasil.ringkasan,
            style: tema.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(hasil.alasan, style: tema.textTheme.bodySmall),
          if (hasil.petunjuk.isNotEmpty) ...[
            const Divider(height: 8),
            Text(
              'Petunjuk landmark & teks lokasi terbaca',
              style: tema.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final item in hasil.petunjuk)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Icon(
                    item.jenis == JenisPetunjukVisual.landmark
                        ? Icons.account_balance_outlined
                        : Icons.text_fields,
                    size: 16,
                    color: skema.primary,
                  ),
                  Expanded(
                    child: Text(
                      _ringkasPetunjuk(item),
                      style: tema.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
          ],
          if (hasil.teksMentahOcr.isNotEmpty) ...[
            const Divider(height: 8),
            Text(
              'Teks terbaca pada foto (OCR Vision)',
              style: tema.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            SelectableText(
              hasil.teksMentahOcr.join('\n'),
              style: tema.textTheme.bodySmall,
            ),
          ],
          Text(
            'Diperiksa · ${waktuWibWarga(hasil.diperiksaAtUtc)}'
            '${hasil.sumberAnalisis == null ? '' : ' · ${hasil.sumberAnalisis}'}',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          if (hasil.catatanPencarianLokasi case final catatan?)
            _KotakInfoLokasiFoto(
              ikon: Icons.info_outline,
              warnaLatar: skema.surfaceContainerHigh,
              warnaTeks: skema.onSurfaceVariant,
              judul: 'Catatan pencarian lokasi',
              pesan: catatan,
            ),
          if (hasil.atribusiGeocoding case final atribusi?)
            Text(
              'Pencarian lokasi: $atribusi',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
          if (hasil.perluCobaLagi && onCobaLagi != null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('coba-lagi-lokasi-foto'),
                onPressed: onCobaLagi,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Coba lagi'),
              ),
            ),
          Text(
            'Hasil analisis Google Cloud Vision ini hanya bahan bantu. Keputusan '
            'akhir, status laporan, dan penjadwalan tetap ditetapkan oleh Admin.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _ringkasPetunjuk(PetunjukLokasiVisual item) {
    final labelJenis = item.jenis == JenisPetunjukVisual.landmark
        ? 'Landmark'
        : 'Teks';
    final prefix = '$labelJenis "${item.teks}"';
    if (item.terlaluUmum) {
      return '$prefix — terlalu umum atau hanya nama wilayah umum';
    }
    if (item.ambigu) {
      return '$prefix — beberapa lokasi mungkin (${item.namaLokasiTeridentifikasi ?? 'ambigu'})';
    }
    if (item.teridentifikasi && item.jarakMeterDariPin != null) {
      return '$prefix → ${item.namaLokasiTeridentifikasi ?? item.teks} '
          '(jarak ${AnalisisLokasiFoto.formatJarak(item.jarakMeterDariPin!)} dari pin)';
    }
    return '$prefix — koordinat lokasi belum ditemukan';
  }
}

class _FotoPemeriksaan extends StatelessWidget {
  const _FotoPemeriksaan({
    required this.foto,
    required this.kodeLaporan,
    required this.diunggah,
  });

  final FotoLaporan foto;
  final String kodeLaporan;
  final DateTime diunggah;

  String get nama => foto.namaBerkas;
  Uint8List get bytes => Uint8List.fromList(foto.dataFoto);

  void _buka(BuildContext context) {
    final metadata = _bacaExif(bytes);
    final waktuFoto = metadata?.exifIfd[0x9003]?.toString().trim();
    final zona = metadata?.exifIfd[0x9011]?.toString().trim();
    final gps = metadata?.gpsIfd;
    final latitude = _derajat(gps?[2], gps?[1]?.toString(), 'N', 'S', 90);
    final longitude = _derajat(gps?[4], gps?[3]?.toString(), 'E', 'W', 180);
    final koordinat = latitude == null || longitude == null
        ? 'Belum dapat dinilai'
        : '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    final waktu = waktuFoto == null || waktuFoto.isEmpty
        ? 'Belum dapat dinilai'
        : '$waktuFoto · ${zona == null || zona.isEmpty ? 'zona tidak tercatat' : zona}';

    showDialog<void>(
      context: context,
      builder: (context) {
        final ukuran = MediaQuery.sizeOf(context);
        return AlertDialog(
          title: const Text('Foto asli dan metadata'),
          content: SizedBox(
            width: (ukuran.width - 48).clamp(260, 640).toDouble(),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: InteractiveViewer(
                      child: FotoBuktiBerstempel(
                        foto: foto,
                        kodeLaporan: kodeLaporan,
                        tinggi: 280,
                        fit: BoxFit.contain,
                        lengkap: true,
                      ),
                    ),
                  ),
                  SelectableText(nama),
                  Text('Foto tersimpan · ${waktuWibWarga(diunggah)}'),
                  Text('Waktu pengambilan (EXIF) · $waktu'),
                  Text('Koordinat kamera (EXIF) · $koordinat'),
                  const Text(
                    'Metadata foto dibaca sebagai bukti pendukung. '
                    'Citra asli tanpa stempel tetap digunakan untuk Google Cloud '
                    'Vision dan pemeriksaan kemiripan.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TombolUnduhFotoBukti(foto: foto, kodeLaporan: kodeLaporan),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  static img.ExifData? _bacaExif(Uint8List bytes) {
    try {
      if (bytes.length < 8) return null;
      if (bytes[0] == 0xff && bytes[1] == 0xd8) return img.decodeJpgExif(bytes);
      const tandaPng = [137, 80, 78, 71, 13, 10, 26, 10];
      for (var indeks = 0; indeks < tandaPng.length; indeks++) {
        if (bytes[indeks] != tandaPng[indeks]) return null;
      }
      final data = ByteData.sublistView(bytes);
      var posisi = 8;
      while (posisi + 12 <= bytes.length) {
        final panjang = data.getUint32(posisi);
        final awal = posisi + 8;
        final akhir = awal + panjang;
        if (akhir + 4 > bytes.length) return null;
        final tipe = data.getUint32(posisi + 4);
        if (tipe == 0x65584966) {
          // eXIf
          return img.ExifData.fromInputBuffer(
            img.InputBuffer(Uint8List.sublistView(bytes, awal, akhir)),
          );
        }
        if (tipe == 0x49454e44) return null; // IEND
        posisi = akhir + 4;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static double? _derajat(
    img.IfdValue? data,
    String? arah,
    String positif,
    String negatif,
    int batas,
  ) {
    final referensi = arah?.trim().toUpperCase();
    if (data == null ||
        data.length != 3 ||
        (referensi != positif && referensi != negatif)) {
      return null;
    }
    try {
      final derajat = data.toDouble(0);
      final menit = data.toDouble(1);
      final detik = data.toDouble(2);
      if (derajat < 0 || menit < 0 || menit >= 60 || detik < 0 || detik >= 60) {
        return null;
      }
      final nilai = derajat + menit / 60 + detik / 3600;
      if (!nilai.isFinite || nilai > batas) return null;
      return referensi == negatif ? -nilai : nilai;
    } catch (_) {
      return null;
    }
  }

  Widget _gambar(BoxFit fit) => Image.memory(
    bytes,
    fit: fit,
    errorBuilder: (_, error, stackTrace) =>
        const Center(child: Text('Pratinjau foto tidak dapat dibuka')),
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 240,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 145,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _gambar(BoxFit.cover),
          ),
        ),
        Text(nama, overflow: TextOverflow.ellipsis),
        OutlinedButton.icon(
          onPressed: () => _buka(context),
          icon: const Icon(Icons.image_search_outlined, size: 18),
          label: const Text('Buka Foto dan EXIF'),
        ),
      ],
    ),
  );
}