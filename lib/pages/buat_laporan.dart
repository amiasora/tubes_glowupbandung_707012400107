import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/auth_cubit.dart';
import '../cubit/buat_laporan_cubit.dart';
import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/laporan_sampah.dart';
import '../models/titik_laporan.dart';
import '../services/gub_api_service.dart';
import '../services/layanan_kamera.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/stempel_foto.dart';
import 'kamera_foto.dart';
import 'pilih_lokasi_laporan.dart';

/// Membuka kamera untuk satu slot. Dapat diganti pada pengujian.
typedef PembukaKamera =
    Future<HasilKamera?> Function(BuildContext context, int slot);

Future<HasilKamera?> _bukaKameraBawaan(BuildContext context, int slot) =>
    Navigator.of(context).push<HasilKamera>(
      MaterialPageRoute(builder: (_) => HalamanKameraFoto(slot: slot)),
    );

class BuatLaporan extends StatelessWidget {
  const BuatLaporan({
    super.key,
    this.idWarga = 1,
    this.pembukaKamera,
    this.pabrikCubit,
  });

  // Akun warga praktikum. Sesi login menentukan nilai ini pada rute aplikasi.
  final int idWarga;
  final PembukaKamera? pembukaKamera;
  final BuatLaporanCubit Function(int idWarga)? pabrikCubit;

  @override
  Widget build(BuildContext context) {
    GubApiService? apiService;
    try {
      apiService = context.read<AuthCubit>().apiService;
    } catch (_) {
      apiService = null;
    }
    return BlocProvider(
      create: (_) =>
          (pabrikCubit?.call(idWarga) ??
                BuatLaporanCubit(idWarga: idWarga, apiService: apiService))
            ..muatReferensi(),
      child: _FormBuatLaporan(pembukaKamera: pembukaKamera ?? _bukaKameraBawaan),
    );
  }
}

class _FormBuatLaporan extends StatefulWidget {
  const _FormBuatLaporan({required this.pembukaKamera});

  final PembukaKamera pembukaKamera;

  @override
  State<_FormBuatLaporan> createState() => _FormBuatLaporanState();
}

class _FormBuatLaporanState extends State<_FormBuatLaporan> {
  final _form = GlobalKey<FormState>();
  final _deskripsi = TextEditingController();
  final _deskripsiLokasi = TextEditingController();
  final _membukaKamera = <int>{};
  bool _pernahMenyimpan = false;
  bool _mencobaKirim = false;

  @override
  void dispose() {
    _deskripsi.dispose();
    _deskripsiLokasi.dispose();
    super.dispose();
  }

  Future<void> _pilihLokasi() async {
    final cubit = context.read<BuatLaporanCubit>();
    final titik = await Navigator.push<TitikLaporan>(
      context,
      MaterialPageRoute(
        builder: (_) => PilihLokasiLaporan(lokasiAwal: cubit.state.lokasi),
      ),
    );
    if (!mounted || titik == null) return;
    cubit.tetapkanLokasi(titik);
  }

  Future<void> _ambilFoto(int slot) async {
    if (_membukaKamera.contains(slot)) return;
    final cubit = context.read<BuatLaporanCubit>();
    setState(() => _membukaKamera.add(slot));
    HasilKamera? hasil;
    try {
      hasil = await widget.pembukaKamera(context, slot);
    } finally {
      if (mounted) setState(() => _membukaKamera.remove(slot));
    }
    if (!mounted || hasil == null) return;
    unawaited(cubit.terimaFotoKamera(slot, hasil));
  }

  Future<void> _kirim() async {
    setState(() => _mencobaKirim = true);
    final valid = _form.currentState?.validate() ?? false;
    FocusScope.of(context).unfocus();
    final cubit = context.read<BuatLaporanCubit>();
    if (!valid) return;
    await cubit.kirim();
  }

  void _formBaru() {
    setState(() => _mencobaKirim = false);
    _deskripsi.clear();
    _deskripsiLokasi.clear();
    _form.currentState?.reset();
    final cubit = context.read<BuatLaporanCubit>();
    cubit.mulaiFormBaru();
    cubit.muatReferensi();
  }

  String? _validasiPanjang(String? nilai, int minimum, int maksimum) {
    final panjang = (nilai ?? '').trim().runes.length;
    if (panjang < minimum || panjang > maksimum) {
      return 'Isi $minimum–$maksimum karakter.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BuatLaporanCubit, BuatLaporanState>(
      listener: (context, state) {
        if (state.hasilSimpan != null) _pernahMenyimpan = true;
        if (state.sesiDitolak) {
          tanganiSesiBerakhir(context, pesan: state.pesanError);
        }
      },
      builder: (context, state) {
        final cubit = context.read<BuatLaporanCubit>();
        final hasil = state.hasilSimpan;
        final terkunci = state.sibuk || hasil != null;
        return PopScope<Object?>(
          canPop: !state.sibuk && !_pernahMenyimpan,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && !state.sibuk && _pernahMenyimpan) {
              Navigator.pop(context, true);
            }
          },
          child: KerangkaWarga(
            menuAktif: MenuWarga.buatLaporan,
            navigasiAktif: !state.sibuk,
            child: hasil != null
                ? _tampilanBerhasil(state)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Form(
                          key: _form,
                          child: KontenWarga(
                            maxLebar: 1040,
                            children: _isiForm(state, cubit, terkunci),
                          ),
                        ),
                      ),
                      _BarKirim(
                        state: state,
                        onKirim: _kirim,
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  List<Widget> _isiForm(
    BuatLaporanState state,
    BuatLaporanCubit cubit,
    bool terkunci,
  ) {
    final tema = Theme.of(context);
    final lokasi = state.lokasi;
    final detailLengkap =
        state.idKategori != null &&
        state.jenisDipilih.isNotEmpty &&
        state.deskripsiLaporan.trim().runes.length >= 10;
    final pilihJenisLain = state.daftarJenisSampah.any(
      (item) =>
          item.namaJenis == DatabaseHelper.namaJenisSampahLain &&
          state.jenisDipilih.contains(item.idJenis),
    );
    return [
      JudulHalamanWarga(
        judul: 'Buat Laporan',
        deskripsi: state.namaWarga.isEmpty
            ? 'Memuat identitas pelapor…'
            : 'Pelapor · ${state.namaWarga}',
      ),
      if (state.memuatReferensi) const LinearProgressIndicator(),
      if (state.fieldErrors.isNotEmpty) ...[
        _RingkasanGalatServer(
          pesanUtama: state.pesanError,
          fieldErrors: state.fieldErrors,
        ),
        const SizedBox(height: 12),
      ],
      _Kelengkapan(
        lokasiSiap: lokasi != null,
        detailSiap: detailLengkap,
        jumlahFoto: state.jumlahFotoSiap,
      ),
      const SizedBox(height: 16),

      // 1. Lokasi Sampah
      _BagianForm(
        nomor: 1,
        judul: 'Lokasi Sampah',
        deskripsi: 'Tandai titik tempat sampah berada pada peta.',
        selesai: lokasi != null,
        children: [
          if (lokasi != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: tema.colorScheme.primaryContainer.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 160,
                        maxWidth: 640,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Row(
                            spacing: 6,
                            children: [
                              Icon(
                                Icons.location_on,
                                size: 18,
                                color: tema.colorScheme.primary,
                              ),
                              Expanded(
                                child: Text(
                                  'Kecamatan ${lokasi.kecamatan}',
                                  style: tema.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          SelectableText(
                            lokasi.alamatPeta ??
                                'Alamat belum tersedia untuk titik ini.',
                          ),
                          Text(
                            '${lokasi.latitude.toStringAsFixed(6)}, '
                            '${lokasi.longitude.toStringAsFixed(6)}',
                            style: tema.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: terkunci ? null : _pilihLokasi,
                      icon: const Icon(Icons.edit_location_alt_outlined),
                      label: const Text('Ubah titik'),
                    ),
                  ],
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Text(
                  'Belum ada titik lokasi.',
                  style: _mencobaKirim
                      ? TextStyle(
                          color: tema.colorScheme.error,
                          fontWeight: FontWeight.w700,
                        )
                      : tema.textTheme.bodyMedium,
                ),
                FilledButton.icon(
                  onPressed: terkunci ? null : _pilihLokasi,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Pilih titik di peta'),
                ),
              ],
            ),
          TextFormField(
            controller: _deskripsiLokasi,
            enabled: !terkunci,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Patokan lokasi (opsional)',
              hintText: 'Nama jalan, patokan, atau ciri lokasi sampah.',
              helperText: 'Jika diisi, 5–500 karakter.',
              counterText: '${state.deskripsiLokasi.trim().runes.length}/500',
              border: const OutlineInputBorder(),
            ),
            validator: (nilai) => (nilai ?? '').trim().isEmpty
                ? null
                : _validasiPanjang(nilai, 5, 500),
            onChanged: cubit.ubahDeskripsiLokasi,
          ),
        ],
      ),
      const SizedBox(height: 14),

      // 2. Detail Laporan
      _BagianForm(
        nomor: 2,
        judul: 'Detail Laporan',
        deskripsi: 'Jelaskan jenis dan kondisi sampah yang ditemukan.',
        selesai: detailLengkap,
        children: [
          if (!state.referensiSiap && !state.memuatReferensi)
            _PesanDenganAksi(
              pesan: 'Pilihan kategori dan jenis sampah belum termuat.',
              aksi: OutlinedButton.icon(
                onPressed: state.sibuk ? null : cubit.muatReferensi,
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang pilihan'),
              ),
            ),
          DropdownButtonFormField<int>(
            key: ValueKey(state.idKategori),
            initialValue: state.idKategori,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Kategori laporan',
              hintText: 'Pilih satu kategori',
              border: OutlineInputBorder(),
            ),
            items: state.daftarKategori
                .map(
                  (item) => DropdownMenuItem(
                    value: item.idKategori,
                    child: Text(item.namaKategori),
                  ),
                )
                .toList(),
            onChanged: terkunci || !state.referensiSiap
                ? null
                : cubit.pilihKategori,
            validator: (nilai) => nilai == null ? 'Pilih kategori.' : null,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text('Jenis sampah', style: tema.textTheme.titleSmall),
              Text(
                'Pilih sedikitnya satu jenis; boleh lebih dari satu.',
                style: tema.textTheme.bodySmall,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: state.daftarJenisSampah
                    .map(
                      (item) => FilterChip(
                        label: Text(item.namaJenis),
                        selected: state.jenisDipilih.contains(item.idJenis),
                        onSelected: terkunci
                            ? null
                            : (dipilih) =>
                                  cubit.ubahJenisSampah(item.idJenis, dipilih),
                      ),
                    )
                    .toList(),
              ),
              if (pilihJenisLain)
                DecoratedBox(
                  key: const ValueKey('petunjuk-jenis-lain'),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.secondaryContainer.withValues(
                      alpha: 0.7,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: tema.colorScheme.onSecondaryContainer,
                        ),
                        Expanded(
                          child: Text(
                            'Anda memilih Jenis lain. Sebutkan jenis sampah '
                            'tersebut pada kolom Deskripsi laporan di bawah.',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: tema.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_mencobaKirim && state.jenisDipilih.isEmpty)
                Text(
                  'Pilih sedikitnya satu jenis sampah.',
                  style: TextStyle(color: tema.colorScheme.error),
                ),
            ],
          ),
          TextFormField(
            controller: _deskripsi,
            enabled: !terkunci,
            minLines: 4,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: 'Deskripsi laporan',
              hintText: pilihJenisLain
                  ? 'Sebutkan jenis sampah lainnya serta kondisi dan dampak '
                      'sampah yang ditemukan.'
                  : 'Jelaskan kondisi dan dampak sampah yang ditemukan.',
              helperText: pilihJenisLain
                  ? 'Wajib diisi, 10–2.000 karakter. Sertakan jenis sampah '
                      'lainnya di kolom ini.'
                  : 'Wajib diisi, 10–2.000 karakter.',
              counterText: '${state.deskripsiLaporan.trim().runes.length}/2000',
              border: const OutlineInputBorder(),
            ),
            validator: (nilai) => _validasiPanjang(nilai, 10, 2000),
            onChanged: cubit.ubahDeskripsi,
          ),
        ],
      ),
      const SizedBox(height: 14),

      // 3. Bukti Foto
      _BagianForm(
        nomor: 3,
        judul: 'Bukti Foto',
        deskripsi:
            'Ambil tiga foto langsung dari kamera agar waktu dan lokasi '
            'pengambilan tercatat otomatis, atau pilih dari galeri jika '
            'kamera tidak tersedia.',
        selesai: state.jumlahFotoSiap == jumlahSlotFoto,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              '${state.jumlahFotoSiap} dari $jumlahSlotFoto foto siap',
              style: tema.textTheme.titleSmall,
            ),
          ),
          LinearProgressIndicator(
            value: state.jumlahFotoSiap / jumlahSlotFoto,
            minHeight: 6,
            borderRadius: BorderRadius.circular(99),
            semanticsLabel: 'Kemajuan foto',
          ),
          KisiGlow(
            lebarMinimum: 280,
            kolomMaksimal: 3,
            children: [
              for (var i = 0; i < jumlahSlotFoto; i++)
                _KartuSlotFoto(
                  slot: i + 1,
                  data: state.slotFoto[i],
                  membuka: _membukaKamera.contains(i + 1),
                  terkunci: terkunci,
                  onAmbil: () => _ambilFoto(i + 1),
                  onPilihGaleri: () => unawaited(cubit.pilihFotoGaleri(i + 1)),
                  onCobaLagiLokasi: () => cubit.cobaLagiLokasi(i + 1),
                ),
            ],
          ),
          if (_mencobaKirim && state.slotFoto.any((slot) => slot.foto == null))
            Text(
              'Lengkapi ketiga foto sebelum mengirim.',
              style: TextStyle(color: tema.colorScheme.error),
            ),
        ],
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _tampilanBerhasil(BuatLaporanState state) {
    final laporan = state.hasilSimpan!;
    final tema = Theme.of(context);
    final jenisTerpilih = state.daftarJenisSampah
        .where((item) => state.jenisDipilih.contains(item.idJenis))
        .toList(growable: false);
    return KontenWarga(
      maxLebar: 760,
      children: [
        const JudulHalamanWarga(judul: 'Laporan Tersimpan'),
        PanelGlow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Row(
                spacing: 10,
                children: [
                  Icon(Icons.task_alt, color: tema.colorScheme.primary),
                  Expanded(
                    child: Text(
                      'Laporan berhasil dikirim',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              SelectableText(
                '${laporan.kodeLaporan} · ${waktuWibWarga(laporan.dibuatAtUtc)}',
                style: tema.textTheme.titleLarge,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (state.modeApi)
                    LabelGlow(
                      laporan.statusPenanganan == StatusPenanganan.baru
                          ? 'Menunggu verifikasi'
                          : laporan.statusPenanganan.nilaiDatabase,
                    )
                  else ...[
                    LabelGlow(laporan.statusPenanganan.nilaiDatabase),
                    const LabelGlow('Menunggu verifikasi'),
                  ],
                  if (laporan.namaKategoriSaatKirim case final kategori?
                      when kategori.trim().isNotEmpty)
                    LabelGlow(kategori, icon: Icons.category_outlined),
                ],
              ),
              if (jenisTerpilih.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('Jenis sampah dipilih', style: tema.textTheme.bodySmall),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final item in jenisTerpilih)
                          LabelGlow(item.namaJenis),
                      ],
                    ),
                  ],
                ),
              Text(
                state.modeApi
                    ? 'Laporan telah diterima server dan menunggu peninjauan admin.'
                    : 'Laporan menunggu peninjauan admin. Bukti pengiriman tersedia '
                          'di Notifikasi.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: () => Navigator.pushNamed<Object?>(
                context,
                '/detail-laporan',
                arguments: <String, Object?>{
                  if (laporan.idLaporan != null) 'idLaporan': laporan.idLaporan,
                  if (laporan.kodeLaporan != null)
                    'kodeLaporan': laporan.kodeLaporan,
                  'idWarga': state.idWarga,
                },
              ),
              child: const Text('Lihat Detail Laporan'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Kembali'),
            ),
            TextButton(
              onPressed: _formBaru,
              child: const Text('Buat Laporan Baru'),
            ),
          ],
        ),
      ],
    );
  }
}

class _RingkasanGalatServer extends StatelessWidget {
  const _RingkasanGalatServer({
    required this.pesanUtama,
    required this.fieldErrors,
  });

  final String? pesanUtama;
  final Map<String, List<String>> fieldErrors;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final daftarPesan = <String>[];
    for (final entry in fieldErrors.entries) {
      for (final msg in entry.value) {
        if (!daftarPesan.contains(msg)) daftarPesan.add(msg);
      }
    }
    return DecoratedBox(
      key: const ValueKey('panel-galat-422'),
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                    pesanUtama ?? 'Periksa kembali data yang ditolak server:',
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: skema.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            for (final pesan in daftarPesan)
              Text(
                '• $pesan',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onErrorContainer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Kelengkapan extends StatelessWidget {
  const _Kelengkapan({
    required this.lokasiSiap,
    required this.detailSiap,
    required this.jumlahFoto,
  });

  final bool lokasiSiap;
  final bool detailSiap;
  final int jumlahFoto;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Langkah(siap: lokasiSiap, label: '1 · Lokasi Sampah'),
        _Langkah(siap: detailSiap, label: '2 · Detail Laporan'),
        _Langkah(
          siap: jumlahFoto == jumlahSlotFoto,
          label: '3 · Bukti Foto ($jumlahFoto/$jumlahSlotFoto)',
        ),
      ],
    );
  }
}

class _Langkah extends StatelessWidget {
  const _Langkah({required this.siap, required this.label});

  final bool siap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label, ${siap ? 'selesai' : 'belum selesai'}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: siap ? skema.primaryContainer : skema.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(
                siap ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 16,
                color: siap ? skema.primary : skema.onSurfaceVariant,
              ),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: siap
                        ? skema.onPrimaryContainer
                        : skema.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BagianForm extends StatelessWidget {
  const _BagianForm({
    required this.nomor,
    required this.judul,
    required this.deskripsi,
    required this.selesai,
    required this.children,
  });

  final int nomor;
  final String judul;
  final String deskripsi;
  final bool selesai;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return PanelGlow(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: selesai ? skema.primary : skema.primaryContainer,
                foregroundColor: selesai
                    ? skema.onPrimary
                    : skema.onPrimaryContainer,
                child: selesai
                    ? const Icon(Icons.check, size: 18)
                    : Text(
                        '$nomor',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(judul, style: tema.textTheme.titleLarge),
                    ),
                    Text(
                      deskripsi,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ...children,
        ],
      ),
    );
  }
}

class _PesanDenganAksi extends StatelessWidget {
  const _PesanDenganAksi({required this.pesan, required this.aksi});

  final String pesan;
  final Widget aksi;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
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
            aksi,
          ],
        ),
      ),
    );
  }
}

class _KartuSlotFoto extends StatelessWidget {
  const _KartuSlotFoto({
    required this.slot,
    required this.data,
    required this.membuka,
    required this.terkunci,
    required this.onAmbil,
    required this.onPilihGaleri,
    required this.onCobaLagiLokasi,
  });

  final int slot;
  final SlotFoto data;
  final bool membuka;
  final bool terkunci;
  final VoidCallback onAmbil;
  final VoidCallback onPilihGaleri;
  final VoidCallback onCobaLagiLokasi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final foto = data.foto;
    final panduan = panduanSlotFoto[slot - 1];
    final bermasalah = data.pesan != null || data.pesanMirip != null;
    final info = foto == null ? null : KeteranganFoto.dari(foto);
    final dariGaleri = foto?.metadata?.asal == AsalFoto.galeri;
    final (ikonStatus, teksStatus) = data.memproses
        ? (Icons.hourglass_top, 'Memeriksa foto')
        : bermasalah
        ? (Icons.error_outline, 'Perlu diperbaiki')
        : foto != null
        ? (Icons.check_circle, 'Siap')
        : (Icons.radio_button_unchecked, 'Belum diambil');
    final warnaStatus = bermasalah
        ? skema.error
        : foto != null && !data.memproses
        ? skema.primary
        : skema.onSurfaceVariant;
    final sibuk = data.sibuk || membuka;

    return Semantics(
      container: true,
      label: 'Foto $slot, ${panduan.judul}, $teksStatus',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: skema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: bermasalah ? skema.error : skema.outlineVariant,
            width: bermasalah ? 2 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bermasalah
                          ? skema.errorContainer
                          : foto != null && !data.memproses
                          ? skema.primary
                          : skema.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: foto != null && !data.memproses && !bermasalah
                        ? Icon(Icons.check, size: 16, color: skema.onPrimary)
                        : Text(
                            '$slot',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: bermasalah
                                  ? skema.onErrorContainer
                                  : skema.onPrimaryContainer,
                            ),
                          ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          'Foto $slot · ${panduan.judul}',
                          style: tema.textTheme.titleSmall,
                        ),
                        Text(
                          panduan.panduan,
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  children: [
                    if (foto != null)
                      FotoBuktiBerstempel(
                        foto: foto,
                        kodeLaporan: null,
                        tinggi: 175,
                        fit: BoxFit.cover,
                        cacheWidth: 640,
                        lengkap: true,
                      )
                    else
                      AspectRatio(
                        aspectRatio: 4 / 3,
                        child: ColoredBox(
                          color: skema.primaryContainer.withValues(alpha: .45),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            spacing: 6,
                            children: [
                              Icon(
                                Icons.photo_camera_outlined,
                                size: 34,
                                color: skema.primary,
                              ),
                              Text(
                                'Belum ada foto',
                                style: tema.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (data.sibuk)
                      Positioned.fill(
                        child: ColoredBox(
                          color: Colors.black54,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            spacing: 10,
                            children: [
                              const CircularProgressIndicator(),
                              Text(
                                data.memproses
                                    ? 'Memeriksa foto…'
                                    : 'Mencari lokasi…',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(ikonStatus, size: 16, color: warnaStatus),
                      Text(
                        teksStatus,
                        style: TextStyle(
                          color: warnaStatus,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  if (info != null)
                    LabelGlow(
                      info.sumber,
                      icon: dariGaleri
                          ? Icons.photo_library_outlined
                          : Icons.photo_camera_outlined,
                    ),
                ],
              ),
              if (info != null) ...[
                if (dariGaleri)
                  _Baris(
                    Icons.info_outline,
                    'Foto dari galeri: waktu dan lokasi pengambilan tidak '
                    'tersedia.',
                  )
                else ...[
                  _Baris(Icons.schedule, 'Dijepret ${info.waktu}'),
                  if (info.lokasiTersedia) ...[
                    _Baris(Icons.my_location, info.koordinat),
                    _Baris(Icons.place_outlined, info.keterangan),
                  ] else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        _Baris(
                          Icons.location_off_outlined,
                          'Lokasi pengambilan belum tersedia',
                        ),
                        if (data.pesanLokasi case final pesan?)
                          Text(pesan, style: tema.textTheme.bodySmall),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: terkunci || sibuk
                                ? null
                                : onCobaLagiLokasi,
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Coba lagi'),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
              if (data.pesan case final pesan?)
                _PesanSlot(pesan: pesan)
              else if (data.pesanMirip case final pesan?)
                _PesanSlot(pesan: pesan),
              if (foto == null || bermasalah)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: terkunci || sibuk ? null : onAmbil,
                  icon: Icon(
                    membuka
                        ? Icons.hourglass_top
                        : foto == null
                        ? Icons.photo_camera_outlined
                        : Icons.cameraswitch_outlined,
                  ),
                  label: Text(
                    membuka
                        ? 'Membuka kamera…'
                        : foto == null
                        ? 'Ambil Foto'
                        : 'Ambil Ulang',
                  ),
                )
              else
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: terkunci || sibuk ? null : onAmbil,
                  icon: Icon(
                    membuka ? Icons.hourglass_top : Icons.cameraswitch_outlined,
                  ),
                  label: Text(membuka ? 'Membuka kamera…' : 'Ambil Ulang'),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: terkunci || sibuk ? null : onPilihGaleri,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(
                  foto == null ? 'Pilih dari Galeri' : 'Ganti dari Galeri',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Icon(ikon, size: 16, color: tema.colorScheme.onSurfaceVariant),
        Expanded(child: Text(teks, style: tema.textTheme.bodySmall)),
      ],
    );
  }
}

class _PesanSlot extends StatelessWidget {
  const _PesanSlot({required this.pesan});

  final String pesan;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return DecoratedBox(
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
            Icon(Icons.error_outline, size: 18, color: skema.onErrorContainer),
            Expanded(
              child: Text(
                pesan,
                style: TextStyle(color: skema.onErrorContainer, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarKirim extends StatelessWidget {
  const _BarKirim({required this.state, required this.onKirim});

  final BuatLaporanState state;
  final VoidCallback onKirim;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kekurangan = state.kekurangan;
    final gagalKirim =
        state.pesanError != null && state.pesanError != state.pesanValidasi;
    final siap = kekurangan.isEmpty && state.referensiSiap;

    final (ikon, teks, warna) = state.menyimpan
        ? (Icons.cloud_upload_outlined, 'Mengirim laporan…', skema.onSurface)
        : gagalKirim
        ? (Icons.error_outline, state.pesanError!, skema.error)
        : siap
        ? (
            Icons.check_circle,
            'Semua bagian lengkap. Periksa lagi, lalu kirim.',
            skema.primary,
          )
        : (
            Icons.info_outline,
            kekurangan.isEmpty
                ? 'Data pilihan belum siap. Muat ulang pilihan.'
                : 'Belum bisa dikirim. ${kekurangan.first}'
                      '${kekurangan.length > 1 ? ' (+${kekurangan.length - 1} hal lain)' : ''}',
            skema.onSurfaceVariant,
          );

    final tombol = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(190, 52),
        backgroundColor: skema.primary,
        foregroundColor: skema.onPrimary,
        iconColor: skema.onPrimary,
        disabledBackgroundColor: skema.onSurface.withValues(alpha: 0.12),
        disabledForegroundColor: skema.onSurface.withValues(alpha: 0.45),
      ),
      onPressed: state.referensiSiap && !state.sibuk && !state.memprosesFoto
          ? onKirim
          : null,
      icon: state.menyimpan
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(gagalKirim ? Icons.refresh : Icons.send_outlined),
      label: Text(
        state.menyimpan
            ? 'Mengirim…'
            : state.memprosesFoto
            ? 'Memeriksa foto…'
            : gagalKirim
            ? 'Coba Kirim Lagi'
            : 'Kirim Laporan',
      ),
    );

    final papanKetik = MediaQuery.viewInsetsOf(context).bottom > 0;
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
                padding: EdgeInsets.fromLTRB(
                  16,
                  papanKetik ? 8 : 10,
                  16,
                  papanKetik ? 8 : 12,
                ),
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
                    if (batas.maxWidth >= 640) {
                      return Row(
                        spacing: 16,
                        children: [Expanded(child: pesan), tombol],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: papanKetik ? 6 : 10,
                      children: [
                        if (!papanKetik || gagalKirim || state.menyimpan) pesan,
                        tombol,
                      ],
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
