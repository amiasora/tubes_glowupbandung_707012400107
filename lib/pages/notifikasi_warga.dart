import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/warga_notifikasi_cubit.dart';
import '../db/database_helper.dart';
import '../models/notifikasi_laporan.dart';
import '../navigation/app_routes.dart';
import '../services/sesi_akun.dart';
import '../widgets/kerangka_warga.dart';
import 'riwayat_laporan.dart';

class NotifikasiWarga extends StatefulWidget {
  const NotifikasiWarga({super.key, this.idWarga = 1});
  final int idWarga;

  @override
  State<NotifikasiWarga> createState() => _NotifikasiWargaState();
}

class _NotifikasiWargaState extends State<NotifikasiWarga> {
  WargaNotifikasiCubit? _cubitLokal;

  // State jalur SQLite lokal (dipertahankan penuh).
  List<NotifikasiLaporan> _daftar = [];
  bool _memuat = true;
  bool _membuka = false;
  bool _hanyaBelumDibaca = false;
  String? _galat;
  int _nomorMuat = 0;

  bool get _modeApi => SesiAkun.aktif?.modeApi == true;

  WargaNotifikasiCubit _dapatkanCubit() {
    try {
      return context.read<WargaNotifikasiCubit>();
    } catch (_) {
      return _cubitLokal ??= WargaNotifikasiCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    if (!_modeApi) {
      _muat();
    } else {
      _memuat = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _muatApi();
      });
    }
  }

  @override
  void dispose() {
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muatApi({bool? hanyaBelumDibaca}) async {
    final token = SesiAkun.aktif?.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().muat(
      token: token,
      hanyaBelumDibaca: hanyaBelumDibaca,
    );
  }

  Future<void> _tandaiSatuApi(NotifikasiWargaApi item) async {
    final token = SesiAkun.aktif?.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().tandaiDibaca(token: token, notifikasiId: item.id);
  }

  Future<void> _tandaiSemuaApi() async {
    final token = SesiAkun.aktif?.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().tandaiSemuaDibaca(token: token);
  }

  Future<void> _bukaDetailApi(NotifikasiWargaApi item) async {
    if (_membuka) return;
    final kode = item.kodeLaporan?.trim() ?? '';
    final token = SesiAkun.aktif?.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }

    setState(() => _membuka = true);
    try {
      if (!item.sudahDibaca) {
        final berhasil = await _dapatkanCubit().tandaiDibaca(
          token: token,
          notifikasiId: item.id,
        );
        if (!mounted) return;
        if (_dapatkanCubit().state.sesiDitolak) {
          tanganiSesiBerakhir(context);
          return;
        }
        if (!berhasil && kode.isEmpty) return;
      }
      if (kode.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notifikasi ini tidak terhubung ke kode laporan.'),
          ),
        );
        return;
      }
      await Navigator.pushNamed<Object?>(
        context,
        AppRoutes.detailLaporan,
        arguments: <String, Object?>{
          'kodeLaporan': kode,
          if (item.laporanId != null && item.laporanId! > 0)
            'idLaporan': item.laporanId,
        },
      );
      if (mounted) await _muatApi();
    } finally {
      if (mounted) setState(() => _membuka = false);
    }
  }

  Future<void> _muat() async {
    final nomor = ++_nomorMuat;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final daftar = await DatabaseHelper.instance.ambilNotifikasiWarga(
        widget.idWarga,
      );
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _daftar = daftar;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted || nomor != _nomorMuat) return;
      setState(() {
        _memuat = false;
        _galat = 'Notifikasi belum dapat dimuat. Coba muat ulang.';
      });
    }
  }

  Future<void> _buka(NotifikasiLaporan item) async {
    if (_membuka) return;
    setState(() => _membuka = true);
    try {
      final db = DatabaseHelper.instance;
      final laporan = await db.ambilDetailLaporan(
        idLaporan: item.idLaporan,
        idWarga: widget.idWarga,
      );
      if (laporan == null) throw StateError('Laporan tidak ditemukan.');
      await db.tandaiNotifikasiDibaca(
        idNotifikasi: item.idNotifikasi,
        idWarga: widget.idWarga,
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => DetailLaporanTersimpan(
            idLaporan: item.idLaporan,
            idWarga: widget.idWarga,
            bukaAktivitas: item.jenis == 'tanggapan',
          ),
        ),
      );
      if (mounted) await _muat();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pemberitahuan belum dapat dibuka. Coba lagi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _membuka = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      return _buildModeApi(context);
    }

    final tema = Theme.of(context);
    final belumDibaca = _daftar.where((item) => !item.sudahDibaca).toList();
    final terlihat = _hanyaBelumDibaca ? belumDibaca : _daftar;
    return KerangkaWarga(
      menuAktif: MenuWarga.notifikasi,
      navigasiAktif: !_membuka,
      onKembali: _muat,
      child: KontenWarga(
        maxLebar: 960,
        children: [
          const JudulHalamanWarga(
            judul: 'Notifikasi',
            deskripsi:
                'Pembaruan verifikasi, jadwal, dan aktivitas laporan Anda.',
          ),
          if (_memuat || _membuka) const LinearProgressIndicator(),
          if (_galat case final galat?)
            KeadaanGlow(
              judul: 'Notifikasi tidak tersedia',
              pesan: galat,
              icon: Icons.error_outline,
              aksi: OutlinedButton(
                onPressed: _muat,
                child: const Text('Muat ulang'),
              ),
            )
          else if (!_memuat) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: !_hanyaBelumDibaca,
                  onSelected: (_) => setState(() => _hanyaBelumDibaca = false),
                ),
                ChoiceChip(
                  label: Text('Belum dibaca (${belumDibaca.length})'),
                  selected: _hanyaBelumDibaca,
                  onSelected: (_) => setState(() => _hanyaBelumDibaca = true),
                ),
                IconButton(
                  tooltip: 'Muat ulang notifikasi',
                  onPressed: _membuka ? null : _muat,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (terlihat.isEmpty)
              KeadaanGlow(
                judul: _hanyaBelumDibaca
                    ? 'Semua sudah dibaca'
                    : 'Belum ada notifikasi',
                pesan: _hanyaBelumDibaca
                    ? 'Pemberitahuan sebelumnya tersedia di tab Semua.'
                    : 'Pembaruan untuk laporan Anda akan muncul di sini.',
                icon: Icons.notifications_none,
              ),
            for (final item in terlihat)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  color: item.sudahDibaca
                      ? null
                      : tema.colorScheme.surfaceContainerLow,
                  child: InkWell(
                    onTap: _membuka ? null : () => _buka(item),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Icon(
                            item.jenis == 'tanggapan'
                                ? Icons.chat_bubble_outline
                                : Icons.notifications_outlined,
                            color: tema.colorScheme.primary,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      item.judul,
                                      style: tema.textTheme.titleMedium,
                                    ),
                                    if (!item.sudahDibaca)
                                      const LabelGlow('Belum dibaca'),
                                  ],
                                ),
                                Text(
                                  '${item.kodeLaporan} · ${waktuWibWarga(item.dibuatAtUtc)}',
                                  style: tema.textTheme.bodySmall,
                                ),
                                Text(item.ringkasan),
                                Text(
                                  item.jenis == 'tanggapan'
                                      ? 'Buka tanggapan'
                                      : 'Buka detail',
                                  style: TextStyle(
                                    color: tema.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildModeApi(BuildContext context) {
    final cubit = _dapatkanCubit();
    return BlocConsumer<WargaNotifikasiCubit, WargaNotifikasiState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          (!sebelum.sesiDitolak && sesudah.sesiDitolak) ||
          (sesudah.pesanErrorAksi != null &&
              sebelum.pesanErrorAksi != sesudah.pesanErrorAksi) ||
          (sesudah.pesanSukses != null &&
              sebelum.pesanSukses != sesudah.pesanSukses),
      listener: (context, state) {
        if (state.sesiDitolak) {
          tanganiSesiBerakhir(context, pesan: state.pesanError ?? state.pesanErrorAksi);
          return;
        }
        if (state.pesanErrorAksi case final galat?) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(galat)));
        } else if (state.pesanSukses case final sukses?) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(sukses)));
        }
      },
      builder: (context, state) {
        final tema = Theme.of(context);
        final skema = tema.colorScheme;
        final sibuk = state.memuat || state.sedangSibukAksi || _membuka;

        return KerangkaWarga(
          menuAktif: MenuWarga.notifikasi,
          navigasiAktif: !_membuka,
          onKembali: () => _muatApi(),
          child: KontenWarga(
            maxLebar: 960,
            children: [
              JudulHalamanWarga(
                judul: 'Notifikasi',
                deskripsi:
                    'Pembaruan verifikasi, klarifikasi, jadwal, dan penyelesaian laporan Anda.',
                aksi: OutlinedButton.icon(
                  key: const ValueKey('muat-ulang-notifikasi-api'),
                  onPressed: sibuk ? null : () => _muatApi(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Muat ulang'),
                ),
              ),
              if (sibuk)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Memuat notifikasi Warga',
                  ),
                ),
              if (state.pesanError != null && state.daftar.isEmpty)
                KeadaanGlow(
                  judul: state.aksesDitolak
                      ? 'Akses notifikasi ditolak'
                      : 'Notifikasi belum dapat dimuat',
                  pesan: state.pesanError!,
                  icon: state.aksesDitolak
                      ? Icons.lock_outline
                      : Icons.error_outline,
                  aksi: OutlinedButton.icon(
                    onPressed: sibuk ? null : () => _muatApi(),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Coba lagi'),
                  ),
                )
              else ...[
                PanelGlow(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LabelGlow(
                            'Total: ${state.total}',
                            icon: Icons.notifications_outlined,
                          ),
                          LabelGlow(
                            'Belum dibaca: ${state.belumDibaca}',
                            icon: state.belumDibaca > 0
                                ? Icons.mark_email_unread_outlined
                                : Icons.mark_email_read_outlined,
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChoiceChip(
                            key: const ValueKey('filter-notifikasi-semua'),
                            label: Text(
                              state.hanyaBelumDibaca
                                  ? 'Semua'
                                  : 'Semua (${state.total})',
                            ),
                            selected: !state.hanyaBelumDibaca,
                            onSelected: sibuk
                                ? null
                                : (dipilih) {
                                    if (dipilih && state.hanyaBelumDibaca) {
                                      _muatApi(hanyaBelumDibaca: false);
                                    }
                                  },
                          ),
                          ChoiceChip(
                            key: const ValueKey(
                              'filter-notifikasi-belum-dibaca',
                            ),
                            label: Text('Belum dibaca (${state.belumDibaca})'),
                            selected: state.hanyaBelumDibaca,
                            onSelected: sibuk
                                ? null
                                : (dipilih) {
                                    if (dipilih && !state.hanyaBelumDibaca) {
                                      _muatApi(hanyaBelumDibaca: true);
                                    }
                                  },
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('tandai-semua-notifikasi'),
                            onPressed: sibuk || state.belumDibaca <= 0
                                ? null
                                : _tandaiSemuaApi,
                            icon: state.sedangMenandaiSemua
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.done_all, size: 18),
                            label: Text(
                              state.sedangMenandaiSemua
                                  ? 'Menandai…'
                                  : 'Tandai semua dibaca',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (state.pesanError != null && state.daftar.isNotEmpty) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: skema.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        spacing: 10,
                        children: [
                          Icon(Icons.error_outline, color: skema.error),
                          Expanded(
                            child: Text(
                              state.pesanError!,
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: skema.onErrorContainer,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: sibuk ? null : () => _muatApi(),
                            child: const Text('Muat ulang'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!state.memuat && state.daftar.isEmpty)
                  KeadaanGlow(
                    judul: state.hanyaBelumDibaca
                        ? 'Semua notifikasi sudah dibaca'
                        : 'Belum ada notifikasi',
                    pesan: state.hanyaBelumDibaca
                        ? 'Tidak ada pemberitahuan baru yang belum dibaca. Lihat riwayat lengkap di filter Semua.'
                        : 'Pembaruan verifikasi, jadwal, dan penyelesaian laporan Anda akan tampil di sini.',
                    icon: state.hanyaBelumDibaca
                        ? Icons.mark_email_read_outlined
                        : Icons.notifications_none,
                    aksi: state.hanyaBelumDibaca
                        ? OutlinedButton(
                            onPressed: () =>
                                _muatApi(hanyaBelumDibaca: false),
                            child: const Text('Lihat Semua Notifikasi'),
                          )
                        : null,
                  )
                else
                  for (final item in state.daftar)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _KartuNotifikasiApi(
                        item: item,
                        sedangMenandai: state.sedangMenandaiId == item.id,
                        nonaktif: sibuk,
                        onTandaiDibaca: item.sudahDibaca
                            ? null
                            : () => _tandaiSatuApi(item),
                        onBukaDetail: item.bisaBukaDetail
                            ? () => _bukaDetailApi(item)
                            : null,
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _KartuNotifikasiApi extends StatelessWidget {
  const _KartuNotifikasiApi({
    required this.item,
    required this.sedangMenandai,
    required this.nonaktif,
    required this.onTandaiDibaca,
    required this.onBukaDetail,
  });

  final NotifikasiWargaApi item;
  final bool sedangMenandai;
  final bool nonaktif;
  final VoidCallback? onTandaiDibaca;
  final VoidCallback? onBukaDetail;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final belumDibaca = !item.sudahDibaca;

    return Card(
      key: ValueKey('notifikasi-api-${item.id}'),
      color: belumDibaca ? skema.surfaceContainerLow : skema.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: belumDibaca
              ? skema.primary.withValues(alpha: .45)
              : skema.outlineVariant,
          width: belumDibaca ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: nonaktif ? null : onBukaDetail,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  belumDibaca
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_outlined,
                  color: belumDibaca ? skema.primary : skema.onSurfaceVariant,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.judul,
                          style: tema.textTheme.titleMedium?.copyWith(
                            fontWeight: belumDibaca
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        if (belumDibaca)
                          const LabelGlow(
                            'Belum dibaca',
                            icon: Icons.circle,
                          ),
                      ],
                    ),
                    Text(
                      [
                        if (item.kodeLaporan != null &&
                            item.kodeLaporan!.isNotEmpty)
                          item.kodeLaporan!,
                        waktuWibWarga(item.dibuatAtUtc),
                      ].join(' · '),
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                    if (item.pesan.isNotEmpty)
                      Text(
                        item.pesan,
                        style: tema.textTheme.bodyMedium?.copyWith(height: 1.4),
                      ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (onBukaDetail != null)
                          FilledButton.tonalIcon(
                            key: ValueKey('buka-detail-notifikasi-${item.id}'),
                            onPressed: nonaktif ? null : onBukaDetail,
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text('Buka ${item.kodeLaporan ?? 'Detail'}'),
                          ),
                        if (onTandaiDibaca != null)
                          OutlinedButton.icon(
                            key: ValueKey('tandai-dibaca-${item.id}'),
                            onPressed: nonaktif ? null : onTandaiDibaca,
                            icon: sedangMenandai
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.check, size: 16),
                            label: Text(
                              sedangMenandai ? 'Menyimpan…' : 'Tandai dibaca',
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
      ),
    );
  }
}
