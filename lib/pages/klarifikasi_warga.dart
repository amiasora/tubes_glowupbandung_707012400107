import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/warga_laporan_cubit.dart';
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/klarifikasi_laporan.dart';
import '../models/titik_laporan.dart';
import '../services/layanan_foto.dart';
import '../services/sesi_akun.dart';
import '../widgets/bagian_klarifikasi_inline.dart';
import '../widgets/kerangka_warga.dart';
import 'pilih_lokasi_laporan.dart';

class KlarifikasiWarga extends StatefulWidget {
  const KlarifikasiWarga({
    super.key,
    required this.idLaporan,
    required this.idWarga,
    required this.idPermintaan,
    required this.kode,
    required this.permintaan,
    required this.titikAwal,
    this.layananFoto,
  });

  final int idLaporan;
  final int idWarga;
  final int idPermintaan;
  final String kode;
  final String permintaan;
  final TitikLaporan titikAwal;
  final LayananFoto? layananFoto;

  @override
  State<KlarifikasiWarga> createState() => _KlarifikasiWargaState();
}

class _KlarifikasiWargaState extends State<KlarifikasiWarga> {
  final _penjelasan = TextEditingController();
  final _patokan = TextEditingController();
  final _foto = <FotoLaporan>[];
  TitikLaporan? _titik;
  String? _galat;
  Map<String, List<String>> _fieldErrors = const <String, List<String>>{};
  bool _memilihFoto = false;
  bool _menyimpan = false;
  late int _idPermintaanAktif = widget.idPermintaan;
  late String _permintaanAktif = widget.permintaan;
  bool _permintaanDitutup = false;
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
  void dispose() {
    _penjelasan.dispose();
    _patokan.dispose();
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _pilihFoto() async {
    if (_memilihFoto || _menyimpan || _foto.length >= 3) return;
    setState(() {
      _memilihFoto = true;
      _galat = null;
      _fieldErrors = const <String, List<String>>{};
    });
    try {
      final layanan = widget.layananFoto ?? const LayananFoto();
      final pilihan = await layanan.pilihFoto(
        kapasitasTersisa: 3 - _foto.length,
      );
      if (mounted) setState(() => _foto.addAll(pilihan));
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _galat = 'Foto belum bisa ditambahkan. Pilih ulang berkasnya.',
        );
      }
    } finally {
      if (mounted) setState(() => _memilihFoto = false);
    }
  }

  Future<void> _pilihTitik() async {
    final titik = await Navigator.push<TitikLaporan>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PilihLokasiLaporan(lokasiAwal: _titik ?? widget.titikAwal),
      ),
    );
    if (!mounted || titik == null) return;
    setState(() {
      _titik = titik;
      _galat = null;
      _fieldErrors = const <String, List<String>>{};
    });
  }

  Future<void> _simpan() async {
    if (_menyimpan || _memilihFoto || _permintaanDitutup) return;
    final akun = SesiAkun.aktif;
    if (_modeApi) {
      await _simpanApi(akun);
      return;
    }
    if (akun?.peran != PeranAkun.warga || akun?.id != widget.idWarga) {
      setState(
        () => _galat =
            'Masuk sebagai pemilik laporan untuk mengirim klarifikasi.',
      );
      return;
    }
    final titik = _titik;
    setState(() {
      _menyimpan = true;
      _galat = null;
    });
    try {
      await DatabaseHelper.instance.simpanKlarifikasi(
        idLaporan: widget.idLaporan,
        idWarga: widget.idWarga,
        idPermintaan: _idPermintaanAktif,
        penjelasan: _penjelasan.text,
        foto: _foto,
        lokasi: titik == null
            ? null
            : LokasiKlarifikasi.usulan(titik, _patokan.text),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on GalatKlarifikasi catch (e) {
      if (mounted) setState(() => _galat = e.pesan);
    } catch (_) {
      if (mounted) {
        setState(
          () => _galat = 'Klarifikasi belum tersimpan. Coba kirim ulang.',
        );
      }
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _simpanApi(AkunAktif? akun) async {
    if (akun == null ||
        akun.peran != PeranAkun.warga ||
        akun.token == null ||
        akun.token!.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }

    final penjelasanBersih = _penjelasan.text.trim();
    final titik = _titik;
    final patokanBersih = _patokan.text.trim();

    if (penjelasanBersih.isEmpty && _foto.isEmpty && titik == null) {
      setState(() {
        _galat =
            'Isi minimal satu dari penjelasan, foto tambahan, atau usulan lokasi.';
        _fieldErrors = const <String, List<String>>{};
      });
      return;
    }
    if (penjelasanBersih.runes.length > 2000) {
      setState(() {
        _galat = 'Penjelasan maksimal 2.000 karakter.';
        _fieldErrors = const <String, List<String>>{};
      });
      return;
    }
    if (titik != null &&
        (patokanBersih.runes.length < 5 || patokanBersih.runes.length > 500)) {
      setState(() {
        _galat =
            'Patokan lokasi usulan wajib diisi antara 5 sampai 500 karakter.';
        _fieldErrors = const <String, List<String>>{};
      });
      return;
    }

    final cubit = _dapatkanCubit();
    if (cubit.state.mengirimKlarifikasi) return;

    setState(() {
      _menyimpan = true;
      _galat = null;
      _fieldErrors = const <String, List<String>>{};
    });

    final berhasil = await cubit.kirimKlarifikasi(
      token: akun.token!,
      kodeLaporan: widget.kode,
      permintaanId: _idPermintaanAktif,
      penjelasan: penjelasanBersih.isEmpty ? null : penjelasanBersih,
      fotoTambahan: List<FotoLaporan>.unmodifiable(_foto),
      usulanLokasi: titik,
      usulanPatokan: titik == null ? null : patokanBersih,
      fallbackNamaWarga: akun.nama,
    );

    if (!mounted) return;
    if (berhasil) {
      Navigator.of(context).pop(true);
      return;
    }

    final st = cubit.state;
    if (st.sesiDitolak) {
      tanganiSesiBerakhir(context, pesan: st.pesanKlarifikasiError);
      return;
    }

    if (st.conflictCodeKlarifikasi != null) {
      final permintaanTerbaru = st.detail?.permintaanKlarifikasiAktif;
      setState(() {
        _menyimpan = false;
        _fieldErrors = const <String, List<String>>{};
        if (permintaanTerbaru != null && permintaanTerbaru.menungguBalasan) {
          _idPermintaanAktif = permintaanTerbaru.id;
          _permintaanAktif = permintaanTerbaru.kebutuhanKlarifikasi;
          _permintaanDitutup = false;
          _galat =
              '${st.pesanKlarifikasiError ?? 'Permintaan klarifikasi telah diperbarui.'} '
              'Formulir telah disesuaikan ke permintaan terbaru (#${permintaanTerbaru.id}).';
        } else {
          _permintaanDitutup = true;
          _galat =
              st.pesanKlarifikasiError ??
              'Permintaan klarifikasi sudah dibalas atau tidak aktif lagi. Kembali ke halaman detail laporan.';
        }
      });
      return;
    }

    setState(() {
      _menyimpan = false;
      _galat =
          st.pesanKlarifikasiError ??
          'Klarifikasi belum tersimpan. Isian, foto, dan usulan lokasi tetap ada.';
      _fieldErrors = st.fieldErrorsKlarifikasi;
    });
  }

  @override
  Widget build(BuildContext context) {
    final terkunci = _menyimpan || _memilihFoto;
    final titik = _titik;
    final skema = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !terkunci,
      child: KerangkaWarga(
        menuAktif: MenuWarga.riwayat,
        navigasiAktif: !terkunci,
        child: KontenWarga(
          maxLebar: 930,
          children: [
            JudulHalamanWarga(
              judul: 'Kirim Klarifikasi',
              deskripsi: widget.kode,
            ),
            _KartuKlarifikasi(
              judul: 'Permintaan Admin',
              children: [
                SelectableText(_permintaanAktif),
                const Text(
                  'Jawab dengan penjelasan, foto tambahan, atau koreksi lokasi sesuai permintaan.',
                ),
              ],
            ),
            _KartuKlarifikasi(
              judul: 'Penjelasan',
              children: [
                TextField(
                  key: const ValueKey('input-penjelasan-klarifikasi'),
                  controller: _penjelasan,
                  enabled: !terkunci && !_permintaanDitutup,
                  maxLength: 2000,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Tulis penjelasan untuk Admin',
                  ),
                ),
              ],
            ),
            KisiGlow(
              lebarMinimum: 315,
              kolomMaksimal: 2,
              children: [
                _KartuKlarifikasi(
                  judul: 'Bukti tambahan',
                  children: [
                    const Text(
                      'Opsional. Maksimal 3 foto JPG atau PNG, masing-masing hingga 2 MB.',
                    ),
                    for (var indeks = 0; indeks < _foto.length; indeks++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.image_outlined),
                        title: Text(_foto[indeks].namaBerkas),
                        trailing: IconButton(
                          tooltip: 'Hapus foto',
                          onPressed: terkunci || _permintaanDitutup
                              ? null
                              : () => setState(() => _foto.removeAt(indeks)),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('tombol-tambah-foto-klarifikasi'),
                      onPressed: terkunci || _permintaanDitutup || _foto.length >= 3
                          ? null
                          : _pilihFoto,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                        _memilihFoto ? 'Memeriksa foto…' : 'Tambah foto',
                      ),
                    ),
                  ],
                ),
                _KartuKlarifikasi(
                  judul: 'Koreksi lokasi',
                  children: [
                    const Text(
                      'Gunakan bagian ini jika pin atau patokan lokasi perlu diperbaiki.',
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('tombol-pilih-usulan-lokasi'),
                      onPressed: terkunci || _permintaanDitutup ? null : _pilihTitik,
                      icon: const Icon(Icons.location_on_outlined),
                      label: Text(
                        titik == null
                            ? 'Pilih ulang titik'
                            : 'Ubah usulan titik',
                      ),
                    ),
                    if (titik != null) ...[
                      Text(
                        '${titik.alamatPeta ?? titik.kecamatan} · ${titik.latitude.toStringAsFixed(6)}, '
                        '${titik.longitude.toStringAsFixed(6)}',
                      ),
                      TextField(
                        key: const ValueKey('input-patokan-usulan-klarifikasi'),
                        controller: _patokan,
                        enabled: !terkunci && !_permintaanDitutup,
                        maxLength: 500,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Patokan lokasi baru',
                          helperText: 'Wajib 5–500 karakter jika mengusulkan titik baru.',
                        ),
                      ),
                      TextButton(
                        onPressed: terkunci || _permintaanDitutup
                            ? null
                            : () => setState(() {
                                _titik = null;
                                _patokan.clear();
                              }),
                        child: const Text('Hapus usulan lokasi'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (_galat case final pesan?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DecoratedBox(
                  key: const ValueKey('galat-klarifikasi-warga'),
                  decoration: BoxDecoration(
                    color: skema.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          pesan,
                          style: TextStyle(color: skema.onErrorContainer),
                        ),
                        for (final entry in _fieldErrors.entries)
                          for (final err in entry.value)
                            Text(
                              '• $err',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: skema.onErrorContainer),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('tombol-kirim-klarifikasi'),
                  icon: const Icon(Icons.send_outlined),
                  onPressed: terkunci || _permintaanDitutup ? null : _simpan,
                  label: Text(_menyimpan ? 'Mengirim…' : 'Kirim Klarifikasi'),
                ),
                TextButton(
                  onPressed: terkunci
                      ? null
                      : () => Navigator.maybePop(context),
                  child: const Text('Kembali ke laporan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class KartuRiwayatKlarifikasi extends StatelessWidget {
  const KartuRiwayatKlarifikasi({super.key, required this.klarifikasi});

  final KlarifikasiLaporan klarifikasi;

  @override
  Widget build(BuildContext context) {
    final data = klarifikasi;
    final awal = data.lokasiAwal;
    final usulan = data.lokasiUsulan;
    return _KartuKlarifikasi(
      judul: 'Klarifikasi Warga',
      children: [
        Text(waktuWibWarga(data.dikirimUtc)),
        Text(
          data.idTindakLanjut == null
              ? 'Menunggu pemeriksaan Admin'
              : 'Diperiksa · ${data.hasilTindakLanjut}',
        ),
        SelectableText('Permintaan Admin · ${data.permintaan}'),
        if (data.bagianDiminta.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final bagian in data.bagianDiminta)
                LabelGlow(BagianKlarifikasi.label(bagian)),
            ],
          ),
        if (data.penjelasan.isNotEmpty) SelectableText(data.penjelasan),
        if (data.perbaikanAlamat case final perbaikan?)
          PanelPerbandinganAlamatKlarifikasi(perbaikan: perbaikan),
        if (awal != null) _lokasi('Lokasi sebelum klarifikasi', awal),
        if (usulan != null) _lokasi('Usulan lokasi', usulan),
        if (data.usulanLokasiDiterapkan)
          const LabelGlow(
            'Usulan lokasi diterapkan',
            icon: Icons.where_to_vote_outlined,
          ),
        if (data.foto.isNotEmpty)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final bukti in data.foto)
                Builder(
                  builder: (context) {
                    void bukaPratinjau() => showDialog<void>(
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
                                child: Text('Foto tidak dapat ditampilkan.'),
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
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: bukaPratinjau,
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
                                color: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.image_outlined, size: 18),
                          label: Text(bukti.nama),
                          onPressed: bukaPratinjau,
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }

  Widget _lokasi(String label, LokasiKlarifikasi lokasi) => SelectableText(
    '$label · ${lokasi.kecamatan}'
    '${lokasi.alamatPeta == null ? '' : '\n${lokasi.alamatPeta}'}'
    '${lokasi.patokan.isEmpty ? '' : '\n${lokasi.patokan}'}'
    '\n${lokasi.latitude.toStringAsFixed(6)}, ${lokasi.longitude.toStringAsFixed(6)}',
  );
}

class _KartuKlarifikasi extends StatelessWidget {
  const _KartuKlarifikasi({required this.judul, required this.children});

  final String judul;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(judul, style: Theme.of(context).textTheme.titleMedium),
          ...children,
        ],
      ),
    ),
  );
}