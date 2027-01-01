import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../cubit/buat_laporan_cubit.dart' show BuatLaporanCubit;
import '../cubit/petugas_ketersediaan_cubit.dart';
import '../cubit/petugas_penugasan_cubit.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_admin_api.dart';
import '../navigation/app_routes.dart';
import '../services/analisis_lokasi_foto.dart';
import '../services/layanan_kamera.dart';
import '../services/pemeriksaan_foto.dart';
import '../services/sesi_akun.dart';
import '../theme/app_theme.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/panel_bukti_after_api.dart';
import 'kamera_foto.dart';
import 'pilih_lokasi_laporan.dart';

const _menuPetugas = <String, String>{
  '/': 'Dashboard',
  '/petugas/jadwal': 'Jadwal Pengangkutan',
  '/petugas/ketersediaan': 'Ketersediaan Saya',
  '/petugas/notifikasi': 'Notifikasi',
};

typedef PembukaKameraAfter =
    Future<HasilKamera?> Function(BuildContext context);

/// Dashboard & Daftar Penugasan Petugas mode API (Tahap 7A/7C).
class HalamanPenugasanPetugasApi extends StatefulWidget {
  const HalamanPenugasanPetugasApi({
    super.key,
    required this.akun,
    this.rute = '/',
  });

  final AkunAktif akun;
  final String rute;

  @override
  State<HalamanPenugasanPetugasApi> createState() =>
      _HalamanPenugasanPetugasApiState();
}

class _HalamanPenugasanPetugasApiState
    extends State<HalamanPenugasanPetugasApi> {
  PetugasPenugasanCubit? _cubitLokal;
  String _filterJadwal = 'semua'; // semua | dijadwalkan | berjalan | selesai

  PetugasPenugasanCubit _dapatkanCubit() {
    try {
      return context.read<PetugasPenugasanCubit>();
    } catch (_) {
      return _cubitLokal ??= PetugasPenugasanCubit();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _muat();
    });
  }

  @override
  void dispose() {
    _cubitLokal?.close();
    super.dispose();
  }

  Future<void> _muat() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().muatDaftar(
      token: token,
      currentUserId: widget.akun.id,
    );
  }

  Future<void> _bukaDetail(PenugasanPetugasApi item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HalamanDetailPenugasanPetugasApi(
          akun: widget.akun,
          jadwalId: item.jadwal.id,
          ringkasanAwal: item,
        ),
      ),
    );
    if (mounted) await _muat();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _dapatkanCubit();
    final dashboard = widget.rute == '/';
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return BlocConsumer<PetugasPenugasanCubit, PetugasPenugasanState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          !sebelum.sesiDitolak && sesudah.sesiDitolak,
      listener: (context, state) {
        tanganiSesiBerakhir(context, pesan: state.pesanErrorDaftar);
      },
      builder: (context, state) {
        final daftar = state.daftar;
        String? statusKetersediaanRingkas;
        try {
          final ketersediaan = context
              .watch<PetugasKetersediaanCubit>()
              .state
              .data;
          if (ketersediaan != null) {
            statusKetersediaanRingkas = ketersediaan.labelStatusAktif;
          }
        } catch (_) {}

        final aktifBerjalan = daftar
            .where((e) => e.jadwal.status.trim().toLowerCase() == 'sedang ditangani')
            .toList(growable: false);
        final dijadwalkan = daftar
            .where((e) => e.jadwal.status.trim().toLowerCase() == 'dijadwalkan')
            .toList(growable: false);
        final selesai = daftar
            .where((e) => e.jadwal.statusSelesai)
            .toList(growable: false);

        PenugasanPetugasApi? tugasBerikutnya;
        if (aktifBerjalan.isNotEmpty) {
          tugasBerikutnya = aktifBerjalan.first;
        } else if (dijadwalkan.isNotEmpty) {
          tugasBerikutnya = dijadwalkan.first;
        } else if (daftar.isNotEmpty) {
          tugasBerikutnya = daftar.first;
        }

        final daftarTerfilter = switch (_filterJadwal) {
          'dijadwalkan' => dijadwalkan,
          'berjalan' => aktifBerjalan,
          'selesai' => selesai,
          _ => daftar,
        };

        return KerangkaPeran(
          peran: PeranAkun.petugas,
          ruteAktif: widget.rute,
          menu: _menuPetugas,
          onKembali: _muat,
          child: KontenWarga(
            maxLebar: 1020,
            children: [
              if (dashboard)
                _BarProfilPetugasRingkas(
                  nama: widget.akun.nama,
                  statusKetersediaan: statusKetersediaanRingkas,
                  sedangMuat: state.memuatDaftar,
                  onMuatUlang: _muat,
                  onBukaKetersediaan: () => Navigator.pushNamed<Object?>(
                    context,
                    AppRoutes.ketersediaanPetugas,
                  ),
                )
              else
                JudulHalamanWarga(
                  judul: 'Jadwal Pengangkutan',
                  deskripsi:
                      'Daftar penugasan pengangkutan yang ditetapkan untuk ${widget.akun.nama}.',
                  aksi: OutlinedButton.icon(
                    key: const ValueKey('muat-ulang-penugasan-petugas'),
                    onPressed: state.memuatDaftar ? null : _muat,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Muat ulang'),
                  ),
                ),
              if (dashboard) const SizedBox(height: 12),
              if (state.memuatDaftar && daftar.isEmpty)
                const PanelGlow(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      LinearProgressIndicator(
                        semanticsLabel: 'Memuat daftar penugasan',
                      ),
                      Text('Memuat penugasan dari server…'),
                    ],
                  ),
                )
              else if (state.pesanErrorDaftar case final err?)
                KeadaanGlow(
                  judul: state.aksesDitolakDaftar
                      ? 'Akses penugasan ditolak'
                      : 'Daftar penugasan belum dapat dimuat',
                  pesan: err,
                  icon: state.aksesDitolakDaftar
                      ? Icons.lock_outline
                      : Icons.error_outline,
                  aksi: state.aksesDitolakDaftar
                      ? null
                      : OutlinedButton.icon(
                          onPressed: _muat,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba lagi'),
                        ),
                )
              else if (daftar.isEmpty)
                const KeadaanGlow(
                  key: ValueKey('keadaan-kosong-penugasan-petugas'),
                  judul: 'Belum ada penugasan',
                  pesan:
                      'Anda belum ditetapkan pada jadwal pengangkutan aktif. '
                      'Penugasan akan muncul di sini setelah Admin menjadwalkan tim Anda.',
                  icon: Icons.event_busy_outlined,
                )
              else if (dashboard && tugasBerikutnya != null) ...[
                LayoutBuilder(
                  builder: (context, batas) {
                    final desktop = batas.maxWidth >= 880;
                    final kartuUtama = _KartuTugasBerikutnyaPetugas(
                      item: tugasBerikutnya!,
                      onBuka: () => _bukaDetail(tugasBerikutnya!),
                    );
                    final kartuJadwal = _KartuAksesMenuJadwalPetugas(
                      totalSemua: daftar.length,
                      jumlahAktif: aktifBerjalan.length + dijadwalkan.length,
                      jumlahSelesai: selesai.length,
                      onBukaJadwal: () => Navigator.pushNamed<Object?>(
                        context,
                        '/petugas/jadwal',
                      ),
                    );
                    if (desktop) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Expanded(flex: 7, child: kartuUtama),
                          Expanded(flex: 4, child: kartuJadwal),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [kartuUtama, kartuJadwal],
                    );
                  },
                ),
              ] else ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Semua (${daftar.length})'),
                        selected: _filterJadwal == 'semua',
                        onSelected: (_) =>
                            setState(() => _filterJadwal = 'semua'),
                      ),
                      ChoiceChip(
                        label: Text('Dijadwalkan (${dijadwalkan.length})'),
                        selected: _filterJadwal == 'dijadwalkan',
                        onSelected: (_) =>
                            setState(() => _filterJadwal = 'dijadwalkan'),
                      ),
                      ChoiceChip(
                        label: Text('Berjalan (${aktifBerjalan.length})'),
                        selected: _filterJadwal == 'berjalan',
                        onSelected: (_) =>
                            setState(() => _filterJadwal = 'berjalan'),
                      ),
                      ChoiceChip(
                        label: Text('Selesai (${selesai.length})'),
                        selected: _filterJadwal == 'selesai',
                        onSelected: (_) =>
                            setState(() => _filterJadwal = 'selesai'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${daftarTerfilter.length} penugasan ditemukan',
                  style: tema.textTheme.titleSmall?.copyWith(
                    color: skema.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                if (daftarTerfilter.isEmpty)
                  KeadaanGlow(
                    judul: 'Tidak ada penugasan pada filter ini',
                    pesan: 'Pilih filter Semua untuk melihat seluruh jadwal Anda.',
                    icon: Icons.filter_list_off_outlined,
                    aksi: OutlinedButton(
                      onPressed: () => setState(() => _filterJadwal = 'semua'),
                      child: const Text('Tampilkan Semua'),
                    ),
                  )
                else
                  KisiGlow(
                    kolomMaksimal: 2,
                    lebarMinimum: 340,
                    jarak: 12,
                    children: [
                      for (final item in daftarTerfilter)
                        _KartuPenugasanPetugasApi(
                          item: item,
                          onBuka: () => _bukaDetail(item),
                        ),
                    ],
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _BarProfilPetugasRingkas extends StatelessWidget {
  const _BarProfilPetugasRingkas({
    required this.nama,
    required this.statusKetersediaan,
    required this.sedangMuat,
    required this.onMuatUlang,
    required this.onBukaKetersediaan,
  });

  final String nama;
  final String? statusKetersediaan;
  final bool sedangMuat;
  final VoidCallback onMuatUlang;
  final VoidCallback onBukaKetersediaan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final labelStatus = statusKetersediaan ?? 'Atur ketersediaan';
    final tersedia =
        statusKetersediaan == null ||
        statusKetersediaan!.toLowerCase().contains('tersedia') &&
            !statusKetersediaan!.toLowerCase().contains('tidak');

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: skema.primaryContainer,
                  child: Icon(
                    Icons.local_shipping_outlined,
                    size: 18,
                    color: skema.primary,
                  ),
                ),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Beranda Petugas',
                        style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                InkWell(
                  key: const ValueKey('beranda-petugas-status-ketersediaan'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: onBukaKetersediaan,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tersedia
                          ? (gelap
                                ? const Color(0xFF17362A)
                                : const Color(0xFFE4F6EC))
                          : (gelap
                                ? const Color(0xFF4B2410)
                                : AppTheme.jinggaLembut),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Icon(
                          tersedia
                              ? Icons.event_available_outlined
                              : Icons.pause_circle_outline,
                          size: 14,
                          color: tersedia
                              ? (gelap
                                    ? const Color(0xFF8CE0B5)
                                    : const Color(0xFF0E684B))
                              : AppTheme.jinggaBara,
                        ),
                        Text(
                          '$labelStatus · Ubah',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: tersedia
                                ? (gelap
                                      ? const Color(0xFF8CE0B5)
                                      : const Color(0xFF0E684B))
                                : (gelap
                                      ? const Color(0xFFFFB48A)
                                      : AppTheme.jinggaTeks),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('muat-ulang-penugasan-petugas'),
                  tooltip: 'Muat ulang',
                  onPressed: sedangMuat ? null : onMuatUlang,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh, size: 19),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuTugasBerikutnyaPetugas extends StatelessWidget {
  const _KartuTugasBerikutnyaPetugas({
    required this.item,
    required this.onBuka,
  });

  final PenugasanPetugasApi item;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final jadwal = item.jadwal;
    final statusLower = jadwal.status.trim().toLowerCase();
    final sedangDitangani = statusLower == 'sedang ditangani';
    final dijadwalkan = statusLower == 'dijadwalkan';

    final (labelAksi, ikonAksi, aksenHangat) =
        item.sayaKoordinator && dijadwalkan
        ? ('Mulai Penanganan', Icons.play_arrow_rounded, false)
        : item.sayaKoordinator && sedangDitangani
        ? (
            item.menungguTinjauanAdmin
                ? 'Lihat Bukti Terkirim'
                : 'Ambil & Kirim Foto After',
            item.menungguTinjauanAdmin
                ? Icons.verified_outlined
                : Icons.photo_camera_rounded,
            !item.menungguTinjauanAdmin,
          )
        : ('Lihat Detail Penugasan', Icons.arrow_forward_rounded, false);

    final alamatTampil = (jadwal.alamat != null && jadwal.alamat!.isNotEmpty)
        ? jadwal.alamat!
        : (jadwal.kecamatan ?? 'Lokasi penugasan');

    return Card(
      key: ValueKey('kartu-tugas-berikutnya-${jadwal.id}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: aksenHangat
              ? AppTheme.jinggaBara
              : skema.primary.withValues(alpha: 0.45),
          width: 1.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                LabelGlow(
                  jadwal.statusSelesai ? 'PENUGASAN TERAKHIR' : 'TUGAS BERIKUTNYA',
                  icon: Icons.local_shipping_outlined,
                ),
                LabelGlow(jadwal.status),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Icon(Icons.schedule_rounded, size: 21, color: skema.primary),
                Expanded(
                  child: Text(
                    jadwal.rentangWaktuWib,
                    style: tema.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: skema.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: skema.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          size: 19,
                          color: skema.primary,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                alamatTampil,
                                style: tema.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (jadwal.patokan != null &&
                                  jadwal.patokan!.isNotEmpty)
                                Text(
                                  'Patokan: ${jadwal.patokan}',
                                  style: tema.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 1, color: skema.outlineVariant),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        LabelGlow(
                          item.ringkasanPeranSaya,
                          icon: item.sayaKoordinator
                              ? Icons.star_outline
                              : Icons.person_outline,
                        ),
                        LabelGlow('Jadwal #${jadwal.id} · ${jadwal.kodeLaporan}'),
                      ],
                    ),
                    Text(
                      jadwal.ringkasanTim,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              key: ValueKey('tombol-detail-penugasan-${jadwal.id}'),
              onPressed: onBuka,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: aksenHangat
                    ? AppTheme.jinggaBara
                    : (gelap ? skema.primary : AppTheme.biruKobalt),
                foregroundColor: aksenHangat
                    ? Colors.white
                    : (gelap ? skema.onPrimary : Colors.white),
              ),
              icon: Icon(ikonAksi, size: 20),
              label: Text(labelAksi),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuAksesMenuJadwalPetugas extends StatelessWidget {
  const _KartuAksesMenuJadwalPetugas({
    required this.totalSemua,
    required this.jumlahAktif,
    required this.jumlahSelesai,
    required this.onBukaJadwal,
  });

  final int totalSemua;
  final int jumlahAktif;
  final int jumlahSelesai;
  final VoidCallback onBukaJadwal;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Card(
      color: skema.surfaceContainerLow,
      child: InkWell(
        key: const ValueKey('petugas-buka-daftar-jadwal'),
        borderRadius: BorderRadius.circular(16),
        onTap: onBukaJadwal,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            spacing: 12,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: skema.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.calendar_month_outlined,
                  color: skema.primary,
                  size: 20,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      'Jadwal Lainnya & Riwayat',
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$jumlahAktif aktif · $jumlahSelesai selesai ($totalSemua total penugasan)',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                'Buka',
                style: TextStyle(
                  color: skema.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Icon(Icons.chevron_right, color: skema.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _KartuPenugasanPetugasApi extends StatelessWidget {
  const _KartuPenugasanPetugasApi({
    required this.item,
    required this.onBuka,
  });

  final PenugasanPetugasApi item;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final jadwal = item.jadwal;
    final lokasiBaris = <String>[
      if (jadwal.kecamatan != null && jadwal.kecamatan!.isNotEmpty)
        jadwal.kecamatan!,
      if (jadwal.patokan != null && jadwal.patokan!.isNotEmpty)
        jadwal.patokan!,
    ].join(' · ');

    return PanelGlow(
      key: ValueKey('kartu-penugasan-petugas-${jadwal.id}'),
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
                jadwal.kodeLaporan,
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              LabelGlow(jadwal.status),
              LabelGlow('Jadwal #${jadwal.id}'),
            ],
          ),
          Row(
            spacing: 6,
            children: [
              Icon(Icons.schedule, size: 16, color: skema.primary),
              Expanded(
                child: Text(
                  jadwal.rentangWaktuWib,
                  style: tema.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.labelPeranOperasionalSaya case final peranOp?)
                LabelGlow(peranOp),
              LabelGlow(
                item.labelPeranSaya,
                icon: item.sayaKoordinator
                    ? Icons.star_outline
                    : Icons.person_outline,
              ),
            ],
          ),
          Text(
            'Peran saya: ${item.ringkasanPeranSaya}',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (jadwal.alamat != null && jadwal.alamat!.isNotEmpty)
            Text(
              jadwal.alamat!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.bodySmall,
            ),
          if (lokasiBaris.isNotEmpty)
            Text(
              lokasiBaris,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
          Text(
            jadwal.ringkasanTim,
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          const Divider(height: 1),
          FilledButton.tonalIcon(
            key: ValueKey('tombol-detail-penugasan-${jadwal.id}'),
            onPressed: onBuka,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: const Text('Lihat Detail Penugasan'),
          ),
        ],
      ),
    );
  }
}

/// Detail Penugasan Petugas mode API (Tahap 7A baca + Tahap 7C mulai/kamera after/selesai).
class HalamanDetailPenugasanPetugasApi extends StatefulWidget {
  const HalamanDetailPenugasanPetugasApi({
    super.key,
    required this.akun,
    required this.jadwalId,
    this.ringkasanAwal,
    this.pembukaKamera,
    this.layananPosisi = const LayananPosisiPerangkat(),
    this.sekarangUtc,
    this.pembuatIdempotencyKey,
    this.batasWaktuAkurasiLokasi = const Duration(seconds: 25),
  });

  static const double batasAkurasiAfterMeter = 15.0;
  static const double batasRadiusAfterMeter = 25.0;

  final AkunAktif akun;
  final int jadwalId;
  final PenugasanPetugasApi? ringkasanAwal;
  final PembukaKameraAfter? pembukaKamera;
  final LayananPosisiPengambilan layananPosisi;
  final DateTime Function()? sekarangUtc;
  final String Function()? pembuatIdempotencyKey;
  final Duration batasWaktuAkurasiLokasi;

  @override
  State<HalamanDetailPenugasanPetugasApi> createState() =>
      _HalamanDetailPenugasanPetugasApiState();
}

class _HalamanDetailPenugasanPetugasApiState
    extends State<HalamanDetailPenugasanPetugasApi> {
  PetugasPenugasanCubit? _cubitLokal;
  final _catatanCtrl = TextEditingController();

  // Draft foto after (kamera-saja) + kunci idempotensi per jepretan.
  FotoLaporan? _fotoAfter;
  String? _idempotencyKeyAktif;
  bool _membukaKamera = false;
  bool _memprosesFoto = false;
  bool _memuatLokasi = false;
  String? _galatKamera;
  String? _pesanLokasi;
  AlasanPosisiGagal? _alasanLokasiGagal;
  String? _galatCatatanLokal;
  int _nomorProsesFoto = 0;
  StreamSubscription<LokasiPengambilan>? _subLokasiUlang;
  Timer? _timerLokasiUlang;
  double? _akurasiPantauUlang;
  String? _pesanKesiapanKamera;
  bool _siapAmbilFotoBaru = false;

  PetugasPenugasanCubit _dapatkanCubit() {
    try {
      return context.read<PetugasPenugasanCubit>();
    } catch (_) {
      return _cubitLokal ??= PetugasPenugasanCubit();
    }
  }

  String _buatIdempotencyKeyBaru() {
    final pembuat = widget.pembuatIdempotencyKey;
    if (pembuat != null) return pembuat();
    final acak = Random.secure().nextInt(1 << 30);
    return 'gub-selesai-${widget.jadwalId}-${DateTime.now().microsecondsSinceEpoch}-$acak';
  }

  bool get _sibukLokal => _membukaKamera || _memprosesFoto || _memuatLokasi;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _muat();
    });
  }

  @override
  void dispose() {
    _hentikanPantauLokasiUlang();
    _catatanCtrl.dispose();
    _cubitLokal?.close();
    super.dispose();
  }

  void _hentikanPantauLokasiUlang() {
    _timerLokasiUlang?.cancel();
    _timerLokasiUlang = null;
    unawaited(_subLokasiUlang?.cancel());
    _subLokasiUlang = null;
  }

  String _formatMeter(double nilai) =>
      nilai.toStringAsFixed(1).replaceAll('.', ',');

  Future<void> _muat() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    await _dapatkanCubit().muatDetail(
      token: token,
      jadwalId: widget.jadwalId,
      currentUserId: widget.akun.id,
    );
  }

  Future<void> _mulaiPenanganan() async {
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    final cubit = _dapatkanCubit();
    final berhasil = await cubit.mulaiPenanganan(
      token: token,
      jadwalId: widget.jadwalId,
      currentUserId: widget.akun.id,
    );
    if (!mounted) return;
    if (berhasil) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Penanganan dimulai. Ambil foto after melalui kamera setelah lokasi bersih.',
          ),
        ),
      );
    }
  }

  Future<HasilKamera?> _bukaKameraBawaan(
    BuildContext context,
    JadwalAdminApi jadwal,
  ) => Navigator.of(context).push<HasilKamera>(
    MaterialPageRoute(
      builder: (_) => HalamanKameraFoto(
        slot: 1,
        layananPosisi: widget.layananPosisi,
        judulKhusus: 'Foto After · ${jadwal.kodeLaporan}',
        panduanKhusus:
            'Ambil satu foto kondisi lokasi setelah sampah selesai diangkut '
            '(kamera langsung + lokasi akurasi ≤ ${HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter.round()} m, '
            'radius ≤ ${HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter.round()} m).',
        awalanNamaBerkas: 'gub_after',
        batasAkurasiMaksMeter:
            HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter,
        batasRadiusMeter:
            HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter,
        latitudeTarget: jadwal.latitude,
        longitudeTarget: jadwal.longitude,
        batasWaktuAkurasi: widget.batasWaktuAkurasiLokasi,
        sekarangUtc: widget.sekarangUtc,
      ),
    ),
  );

  Future<void> _ambilFotoAfter(JadwalAdminApi jadwal) async {
    final cubit = _dapatkanCubit();
    if (_sibukLokal || cubit.state.sedangSelesai || cubit.state.sedangMulai) {
      return;
    }
    _hentikanPantauLokasiUlang();
    setState(() {
      _membukaKamera = true;
      _galatKamera = null;
      _akurasiPantauUlang = null;
      _pesanKesiapanKamera = null;
      _siapAmbilFotoBaru = false;
    });
    HasilKamera? hasil;
    try {
      final pembuka = widget.pembukaKamera;
      hasil = pembuka != null
          ? await pembuka(context)
          : await _bukaKameraBawaan(context, jadwal);
    } catch (_) {
      if (mounted) {
        setState(() {
          _galatKamera =
              'Kamera tidak dapat dibuka atau izin kamera ditolak. '
              'Izinkan akses kamera pada perangkat/browser lalu coba lagi.';
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _membukaKamera = false);
    }
    if (!mounted || hasil == null) return;
    await _siapkanFotoAfter(hasil);
  }

  Future<void> _siapkanFotoAfter(HasilKamera hasil) async {
    final nomor = ++_nomorProsesFoto;
    final cubit = _dapatkanCubit();
    cubit.bersihkanStatusAksi();
    setState(() {
      _memprosesFoto = true;
      _galatKamera = null;
      _pesanLokasi = null;
      _alasanLokasiGagal = null;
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
      final akurasiAda =
          posisiSah &&
          posisi.akurasiMeter != null &&
          posisi.akurasiMeter!.isFinite &&
          posisi.akurasiMeter! > 0;
      final alasan = posisiSah
          ? null
          : (lokasi.alasan ??
                (posisi == null
                    ? AlasanPosisiGagal.tidakTersedia
                    : AlasanPosisiGagal.kedaluwarsa));

      final lengkap = PemeriksaanFoto.denganMetadata(
        foto,
        MetadataPengambilan.kamera(
          slot: 1,
          diambilAtUtc: hasil.diambilAtUtc,
          latitude: posisiSah ? posisi.latitude : null,
          longitude: posisiSah ? posisi.longitude : null,
          akurasiMeter: akurasiAda ? posisi.akurasiMeter : null,
        ),
      );
      if (!mounted || nomor != _nomorProsesFoto) return;
      setState(() {
        _fotoAfter = lengkap;
        // Kunci idempotensi baru dibuat untuk setiap hasil jepretan / Ambil Ulang.
        _idempotencyKeyAktif = _buatIdempotencyKeyBaru();
        _memprosesFoto = false;
        _alasanLokasiGagal = alasan;
        _pesanKesiapanKamera = null;
        _siapAmbilFotoBaru = false;
        _pesanLokasi = alasan != null
            ? alasan.pesan
            : (!akurasiAda
                  ? 'Estimasi akurasi horizontal lokasi belum terbaca saat foto diambil. '
                        'Periksa kesiapan lokasi lalu Ambil Ulang foto di tempat terbuka.'
                  : null);
        _galatKamera = null;
      });
    } catch (galat) {
      if (!mounted || nomor != _nomorProsesFoto) return;
      setState(() {
        _memprosesFoto = false;
        _galatKamera = galat is FormatException
            ? galat.message
            : 'Foto after belum dapat disiapkan (wajib JPEG/PNG maks. 2 MB & 24 MP). '
                  'Ambil ulang foto.';
      });
    }
  }

  /// Memeriksa ulang kesiapan lokasi kamera untuk pengambilan foto baru.
  ///
  /// Metadata lokasi [_fotoAfter] lama TIDAK pernah ditimpa di sini agar lokasi
  /// tetap terikat pada waktu jepretan masing-masing foto. Foto lama yang gagal
  /// syarat lokasi tetap tidak dapat dikirim sampai Petugas mengambil foto baru
  /// melalui Ambil Ulang.
  Future<void> _cobaBacaLokasiLagi(JadwalAdminApi jadwal) async {
    final cubit = _dapatkanCubit();
    if (_sibukLokal || cubit.state.sedangSelesai) {
      return;
    }

    _hentikanPantauLokasiUlang();
    final nomor = ++_nomorProsesFoto;
    setState(() {
      _memuatLokasi = true;
      _akurasiPantauUlang = null;
      _pesanKesiapanKamera = null;
      _siapAmbilFotoBaru = false;
    });

    void terapkanHasilKesiapan(PosisiPengambilan posisi) {
      final akurasi = posisi.akurasiMeter;
      final akurasiAda = akurasi != null && akurasi.isFinite && akurasi > 0;
      final akurasiOk =
          akurasiAda &&
          akurasi <= HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter;
      final double? jarak =
          (jadwal.latitude != null && jadwal.longitude != null)
          ? AnalisisLokasiFoto.hitungJarakMeter(
              jadwal.latitude!,
              jadwal.longitude!,
              posisi.latitude,
              posisi.longitude,
            )
          : null;
      final radiusOk =
          jarak == null ||
          jarak <= HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter;

      if (akurasiOk) {
        _hentikanPantauLokasiUlang();
      }
      setState(() {
        _akurasiPantauUlang = akurasiAda ? akurasi : null;
        if (akurasiOk && radiusOk) {
          _memuatLokasi = false;
          _siapAmbilFotoBaru = true;
          _pesanKesiapanKamera =
              'Lokasi kamera siap (±${_formatMeter(akurasi)} m'
              '${jarak == null ? '' : ' · jarak ${_formatMeter(jarak)} m'}). '
              'Tekan Ambil Ulang untuk mengambil foto baru — foto lama tetap tidak dapat dikirim.';
        } else if (akurasiOk && !radiusOk) {
          _memuatLokasi = false;
          _siapAmbilFotoBaru = false;
          _pesanKesiapanKamera =
              'Lokasi kamera belum siap: akurasi ±${_formatMeter(akurasi)} m, '
              'tetapi jarak ${_formatMeter(jarak)} m masih di luar radius '
              '${HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter.round()} m. '
              'Dekati titik penugasan lalu tekan Coba Lagi.';
        } else {
          _siapAmbilFotoBaru = false;
          _pesanKesiapanKamera = null;
        }
      });
    }

    final layanan = widget.layananPosisi;
    if (layanan is PemantauPosisiPengambilan) {
      _timerLokasiUlang = Timer(widget.batasWaktuAkurasiLokasi, () {
        if (!mounted || nomor != _nomorProsesFoto) return;
        _hentikanPantauLokasiUlang();
        final akurasiTerakhir = _akurasiPantauUlang;
        setState(() {
          _memuatLokasi = false;
          _siapAmbilFotoBaru = false;
          if (akurasiTerakhir != null &&
              akurasiTerakhir >
                  HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter) {
            _pesanKesiapanKamera =
                'Batas waktu tercapai. Lokasi kamera masih di atas '
                '${HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter.round()} m '
                '(±${_formatMeter(akurasiTerakhir)} m). Pindah ke area lebih terbuka '
                'lalu tekan Coba Lagi sebelum Ambil Ulang.';
          } else {
            _pesanKesiapanKamera = AlasanPosisiGagal.habisWaktu.pesan;
          }
        });
      });

      _subLokasiUlang = (layanan as PemantauPosisiPengambilan).pantau().listen(
        (lokasi) {
          if (!mounted || nomor != _nomorProsesFoto) return;
          final posisi = lokasi.posisi;
          if (posisi == null) {
            final alasan = lokasi.alasan ?? AlasanPosisiGagal.tidakTersedia;
            if (alasan == AlasanPosisiGagal.izinDitolak ||
                alasan == AlasanPosisiGagal.layananNonaktif) {
              _hentikanPantauLokasiUlang();
              setState(() {
                _memuatLokasi = false;
                _alasanLokasiGagal = alasan;
                _siapAmbilFotoBaru = false;
                _pesanKesiapanKamera = alasan.pesan;
                _akurasiPantauUlang = null;
              });
            }
            return;
          }
          terapkanHasilKesiapan(posisi);
        },
        onError: (_) {
          if (!mounted || nomor != _nomorProsesFoto) return;
          _hentikanPantauLokasiUlang();
          setState(() {
            _memuatLokasi = false;
            _siapAmbilFotoBaru = false;
            _pesanKesiapanKamera = AlasanPosisiGagal.tidakTersedia.pesan;
          });
        },
        onDone: () {
          if (!mounted || nomor != _nomorProsesFoto || !_memuatLokasi) return;
          _hentikanPantauLokasiUlang();
          setState(() {
            _memuatLokasi = false;
            _siapAmbilFotoBaru = false;
            _pesanKesiapanKamera ??= _akurasiPantauUlang != null
                ? 'Lokasi kamera masih ±${_formatMeter(_akurasiPantauUlang!)} m '
                      '(batas maks. ${HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter.round()} m). '
                      'Tekan Coba Lagi sebelum Ambil Ulang.'
                : AlasanPosisiGagal.tidakTersedia.pesan;
          });
        },
      );
      return;
    }

    try {
      final lokasi = await layanan.cari();
      final posisi = lokasi.posisi;
      if (!mounted || nomor != _nomorProsesFoto) return;
      if (posisi == null) {
        final alasan = lokasi.alasan ?? AlasanPosisiGagal.tidakTersedia;
        setState(() {
          _memuatLokasi = false;
          _alasanLokasiGagal = alasan;
          _siapAmbilFotoBaru = false;
          _pesanKesiapanKamera = alasan.pesan;
        });
        return;
      }
      terapkanHasilKesiapan(posisi);
      if (mounted && nomor == _nomorProsesFoto && _memuatLokasi) {
        setState(() {
          _memuatLokasi = false;
          _pesanKesiapanKamera ??= _akurasiPantauUlang != null
              ? 'Lokasi kamera masih ±${_formatMeter(_akurasiPantauUlang!)} m '
                    '(batas maks. ${HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter.round()} m). '
                    'Tekan Coba Lagi sebelum Ambil Ulang.'
              : 'Estimasi akurasi horizontal lokasi kamera belum terbaca. Tekan Coba Lagi.';
        });
      }
    } catch (_) {
      if (!mounted || nomor != _nomorProsesFoto) return;
      setState(() {
        _memuatLokasi = false;
        _siapAmbilFotoBaru = false;
        _pesanKesiapanKamera = AlasanPosisiGagal.tidakTersedia.pesan;
      });
    }
  }

  Future<void> _bukaPengaturanLokasi() async {
    if (kIsWeb) return;
    try {
      if (_alasanLokasiGagal == AlasanPosisiGagal.layananNonaktif) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (_) {}
  }

  ({
    bool memenuhiSyarat,
    double? jarakMeter,
    String? pesanTidakMemenuhi,
    String? infoLokasi,
  })
  _evaluasiSyaratAfter(FotoLaporan? foto, JadwalAdminApi jadwal) {
    if (foto == null) {
      return (
        memenuhiSyarat: false,
        jarakMeter: null,
        pesanTidakMemenuhi: null,
        infoLokasi: null,
      );
    }
    final meta = foto.metadata;
    if (meta == null ||
        meta.diambilAtUtc == null ||
        meta.latitude == null ||
        meta.longitude == null) {
      return (
        memenuhiSyarat: false,
        jarakMeter: null,
        pesanTidakMemenuhi:
            _pesanLokasi ??
            'Foto after wajib dilengkapi koordinat dan akurasi lokasi perangkat saat dijepret.',
        infoLokasi: null,
      );
    }
    final double? jarak =
        (jadwal.latitude != null && jadwal.longitude != null)
        ? AnalisisLokasiFoto.hitungJarakMeter(
            jadwal.latitude!,
            jadwal.longitude!,
            meta.latitude!,
            meta.longitude!,
          )
        : null;
    final akurasi = meta.akurasiMeter;
    if (akurasi == null || !akurasi.isFinite || akurasi <= 0) {
      return (
        memenuhiSyarat: false,
        jarakMeter: jarak,
        pesanTidakMemenuhi:
            'Estimasi akurasi horizontal lokasi belum terbaca saat foto diambil. '
            'Periksa kesiapan lokasi lewat Coba Lagi lalu Ambil Ulang foto.',
        infoLokasi: null,
      );
    }

    // Tidak memblokir kirim berdasarkan akurasi > 15 m atau jarak > 25 m:
    // tampilkan jarak dan akurasi sebagai informasi dan serahkan hasil validasi ke Laravel.
    final catatanInfo = <String>[];
    if (akurasi > HalamanDetailPenugasanPetugasApi.batasAkurasiAfterMeter) {
      catatanInfo.add(
        'Akurasi ±${_formatMeter(akurasi)} m (di atas 15 m). Bukti tetap dapat '
        'dikirim dan akan ditinjau Admin jika server menandainya Perlu Verifikasi Lokasi.',
      );
    }
    if (jarak != null &&
        jarak > HalamanDetailPenugasanPetugasApi.batasRadiusAfterMeter) {
      catatanInfo.add(
        'Perkiraan jarak ${_formatMeter(jarak)} m dari titik penugasan. '
        'Server akan menentukan hasil validasi area saat bukti dikirim.',
      );
    }

    return (
      memenuhiSyarat: true,
      jarakMeter: jarak,
      pesanTidakMemenuhi: null,
      infoLokasi: catatanInfo.isEmpty ? null : catatanInfo.join(' '),
    );
  }

  Future<void> _kirimPenyelesaian(JadwalAdminApi jadwal) async {
    final cubit = _dapatkanCubit();
    if (_sibukLokal || cubit.state.sedangSelesai || cubit.state.sedangMulai) {
      return;
    }
    final token = widget.akun.token;
    if (token == null || token.isEmpty) {
      if (mounted) tanganiSesiBerakhir(context);
      return;
    }
    final foto = _fotoAfter;
    final meta = foto?.metadata;
    final syarat = _evaluasiSyaratAfter(foto, jadwal);
    if (foto == null || !syarat.memenuhiSyarat || meta == null) {
      setState(() {
        _pesanLokasi ??=
            syarat.pesanTidakMemenuhi ??
            'Foto after wajib dilengkapi lokasi dan akurasi perangkat yang valid.';
      });
      return;
    }
    if (_catatanCtrl.text.trim().runes.length > 2000) {
      setState(() {
        _galatCatatanLokal = 'Catatan penyelesaian maksimal 2.000 karakter.';
      });
      return;
    }
    setState(() => _galatCatatanLokal = null);

    // Pertahankan Idempotency-Key yang sama untuk retry foto & metadata yang sama.
    final kunci = _idempotencyKeyAktif ??= _buatIdempotencyKeyBaru();
    final berhasil = await cubit.selesaikanPenanganan(
      token: token,
      jadwalId: widget.jadwalId,
      fotoBytes: foto.dataFoto,
      namaBerkas: foto.namaBerkas,
      mimeType: foto.mimeType,
      latitude: meta.latitude!,
      longitude: meta.longitude!,
      waktuPengambilanUtc: meta.diambilAtUtc!,
      akurasiMeter: meta.akurasiMeter!,
      catatanPenyelesaian: _catatanCtrl.text,
      idempotencyKey: kunci,
      currentUserId: widget.akun.id,
    );
    if (!mounted) return;
    if (berhasil) {
      setState(() {
        _fotoAfter = null;
        _idempotencyKeyAktif = null;
        _pesanLokasi = null;
        _alasanLokasiGagal = null;
        _pesanKesiapanKamera = null;
        _siapAmbilFotoBaru = false;
        _akurasiPantauUlang = null;
        _galatKamera = null;
        _catatanCtrl.clear();
      });
      final detailTerbaru = cubit.state.detail;
      final pesanSukses = detailTerbaru?.statusSelesai == true
          ? 'Bukti foto after VALID · Penanganan selesai.'
          : detailTerbaru?.menungguTinjauanAdmin == true
          ? 'Bukti terkirim, menunggu tinjauan Admin.'
          : 'Bukti foto after berhasil dikirim.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pesanSukses)),
      );
    }
  }

  void _pratinjauGambar({required String judul, required Uint8List bytes}) {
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

  List<String> _kumpulkanPesanErrorSelesai(PetugasPenugasanState state) {
    final daftar = <String>[];
    if (state.pesanErrorSelesai != null &&
        state.pesanErrorSelesai!.trim().isNotEmpty) {
      daftar.add(
        state.conflictCodeSelesai != null
            ? 'Konflik (${state.conflictCodeSelesai}): ${state.pesanErrorSelesai}'
            : state.pesanErrorSelesai!,
      );
    }
    for (final entry in state.fieldErrorsSelesai.entries) {
      for (final msg in entry.value) {
        final bersih = msg.trim();
        if (bersih.isNotEmpty && !daftar.contains(bersih)) {
          daftar.add(bersih);
        }
      }
    }
    return daftar;
  }

  Widget _panelTindakanPenanganan(
    BuildContext context,
    PenugasanPetugasApi item,
    PetugasPenugasanState state,
  ) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final jadwal = item.jadwal;

    // 1) Status SELESAI -> tampilkan hasil penyelesaian, badge VALID / Disetujui Admin, dan foto after privat.
    if (item.statusSelesai) {
      final daftarErrorSelesai = _kumpulkanPesanErrorSelesai(state);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (daftarErrorSelesai.isNotEmpty)
            _KotakPeringatanPenugasan(
              key: const ValueKey('galat-selesai-409-api'),
              pesan: daftarErrorSelesai,
            ),
          PanelBuktiAfterApi(
            kodeLaporan: jadwal.kodeLaporan,
            buktiAfter: item.buktiAfter,
            selesaiPadaUtc:
                item.buktiAfter?.selesaiPadaUtc ?? item.selesaiPadaUtc,
            sedangMemuat: state.memuatDetail,
            tampilkanStatusSelesai: true,
            tampilkanMetrikLokasi: true,
            judul: 'Hasil Penyelesaian & Foto After',
            onMuatUlang: _muat,
          ),
        ],
      );
    }

    // 2) Bukti terkirim & menunggu tinjauan Admin (`Perlu Verifikasi Lokasi`):
    // jadwal tetap Sedang ditangani dan pengiriman foto berikutnya dikunci.
    if (item.menungguTinjauanAdmin) {
      final daftarErrorSelesai = _kumpulkanPesanErrorSelesai(state);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          DecoratedBox(
            key: const ValueKey('banner-menunggu-tinjauan-admin-after'),
            decoration: BoxDecoration(
              color: tema.brightness == Brightness.dark
                  ? const Color(0xFF42341F)
                  : const Color(0xFFFFF4D9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: tema.brightness == Brightness.dark
                    ? const Color(0xFF8C6B32)
                    : const Color(0xFFE6BE6A),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Icon(
                    Icons.hourglass_top_outlined,
                    color: tema.brightness == Brightness.dark
                        ? const Color(0xFFFFDEA1)
                        : const Color(0xFF75501C),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          'Bukti terkirim, menunggu tinjauan Admin',
                          style: tema.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: tema.brightness == Brightness.dark
                                ? const Color(0xFFFFDEA1)
                                : const Color(0xFF5D3E12),
                          ),
                        ),
                        Text(
                          'Jadwal tetap berstatus ${jadwal.status}. Pengiriman foto '
                          'berikutnya dikunci sementara sampai Admin menyetujui bukti '
                          'atau meminta foto ulang.',
                          style: tema.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (daftarErrorSelesai.isNotEmpty)
            _KotakPeringatanPenugasan(
              key: const ValueKey('galat-selesai-409-api'),
              pesan: daftarErrorSelesai,
            ),
          PanelBuktiAfterApi(
            kodeLaporan: jadwal.kodeLaporan,
            buktiAfter: item.buktiAfter,
            selesaiPadaUtc: null,
            sedangMemuat: state.memuatDetail,
            tampilkanStatusSelesai: false,
            tampilkanMetrikLokasi: true,
            judul: 'Bukti Foto After Terkirim',
            onMuatUlang: _muat,
          ),
        ],
      );
    }

    // 3) Bukan Koordinator (Anggota) -> hanya baca untuk aksi mulai/kirim bukti.
    if (!item.sayaKoordinator) {
      return DecoratedBox(
        key: const ValueKey('info-anggota-baca-saja-api'),
        decoration: BoxDecoration(
          color: skema.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: skema.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Icon(Icons.info_outline, size: 18, color: skema.primary),
              Expanded(
                child: Text(
                  'Anda bertugas sebagai ${item.labelPeranSaya}. Hanya Koordinator '
                  '(${jadwal.labelKoordinator}) yang dapat memulai penanganan, '
                  'mengambil foto after, dan mengirim bukti foto after.',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: skema.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 4) Koordinator + Status DIJADWALKAN -> Mulai Penanganan.
    if (item.bolehMulaiPenanganan) {
      return PanelGlow(
        key: const ValueKey('panel-mulai-penanganan-api'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('Tindakan Koordinator', style: tema.textTheme.titleMedium),
            Text(
              'Mulai penanganan saat tim tiba atau mulai menangani lokasi penugasan. '
              'Pengambilan foto after tersedia setelah status menjadi Sedang ditangani.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            if (state.pesanErrorMulai case final err?)
              _KotakPeringatanPenugasan(
                pesan: [
                  state.conflictCodeMulai != null
                      ? 'Konflik (${state.conflictCodeMulai}): $err'
                      : err,
                ],
              ),
            FilledButton.icon(
              key: const ValueKey('tombol-mulai-penanganan-api'),
              onPressed: state.sedangMulai ? null : _mulaiPenanganan,
              icon: state.sedangMulai
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_outlined),
              label: Text(
                state.sedangMulai
                    ? 'Memulai penanganan…'
                    : 'Mulai Penanganan',
              ),
            ),
          ],
        ),
      );
    }

    // 5) Koordinator + Status SEDANG DITANGANI -> Kamera Foto After + Pratinjau + Kirim Bukti Foto After.
    if (item.bolehSelesaikanPenanganan) {
      final foto = _fotoAfter;
      final meta = foto?.metadata;
      final syaratAfter = _evaluasiSyaratAfter(foto, jadwal);
      final pesanSyaratLokasi = _pesanLokasi ?? syaratAfter.pesanTidakMemenuhi;
      final siapKirim =
          foto != null &&
          syaratAfter.memenuhiSyarat &&
          !_sibukLokal &&
          !state.sedangSelesai;
      final daftarErrorSelesai = _kumpulkanPesanErrorSelesai(state);
      final akurasiAktual = meta?.akurasiMeter;
      final jarakAktual = syaratAfter.jarakMeter;
      final catatanAdminUlang = item.buktiAfter?.catatanAdmin?.trim();

      return PanelGlow(
        key: const ValueKey('panel-selesai-after-api'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'Kirim Bukti Foto After (Koordinator)',
              style: tema.textTheme.titleMedium,
            ),
            if (item.dimintaFotoUlang)
              DecoratedBox(
                key: const ValueKey('banner-diminta-foto-ulang-after'),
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
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.replay_outlined,
                            size: 18,
                            color: skema.onErrorContainer,
                          ),
                          Expanded(
                            child: Text(
                              'Diminta Foto Ulang oleh Admin',
                              style: tema.textTheme.titleSmall?.copyWith(
                                color: skema.onErrorContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (catatanAdminUlang != null &&
                          catatanAdminUlang.isNotEmpty)
                        SelectableText(
                          catatanAdminUlang,
                          key: const ValueKey('catatan-admin-foto-ulang-petugas'),
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.onErrorContainer,
                          ),
                        ),
                      Text(
                        'Ambil dan kirim foto after baru langsung dari kamera.',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Text(
              'Ambil satu foto kondisi lokasi setelah bersih melalui kamera langsung '
              '(tidak menerima unggahan galeri). Lokasi, jarak, akurasi horizontal, '
              'dan waktu pengambilan dicatat otomatis saat jepretan. Hasil validasi '
              '(VALID, Perlu Verifikasi Lokasi, atau di luar area) ditentukan oleh server.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            if (_memprosesFoto || _memuatLokasi)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  const LinearProgressIndicator(),
                  Text(
                    _memprosesFoto
                        ? 'Menyiapkan foto after dan membaca lokasi perangkat…'
                        : (_akurasiPantauUlang != null &&
                              _akurasiPantauUlang! >
                                  HalamanDetailPenugasanPetugasApi
                                      .batasAkurasiAfterMeter)
                        ? 'Menunggu lokasi lebih akurat (saat ini ±${_formatMeter(_akurasiPantauUlang!)} m, target ≤ 15 m)…'
                        : 'Memeriksa kesiapan lokasi kamera…',
                    style: tema.textTheme.bodySmall,
                  ),
                ],
              ),
            if (_galatKamera case final errKamera?)
              _KotakPeringatanPenugasan(
                key: const ValueKey('galat-kamera-after'),
                pesan: [errKamera],
              ),
            if (foto == null)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('tombol-buka-kamera-after'),
                  onPressed: (_sibukLokal || state.sedangSelesai)
                      ? null
                      : () => _ambilFotoAfter(jadwal),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(
                    item.dimintaFotoUlang
                        ? 'Ambil Foto After Baru'
                        : 'Buka Kamera Foto After',
                  ),
                ),
              )
            else ...[
              ClipRRect(
                key: const ValueKey('pratinjau-foto-after'),
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: Image.memory(
                    Uint8List.fromList(foto.dataFoto),
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      height: 160,
                      child: Center(
                        child: Text('Pratinjau foto after tidak tersedia.'),
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: skema.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: skema.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Berkas: ${foto.namaBerkas} · '
                        '${(foto.ukuranByte / 1024).toStringAsFixed(0)} KB',
                        style: tema.textTheme.bodySmall,
                      ),
                      if (meta?.diambilAtUtc case final t?)
                        Text(
                          'Waktu pengambilan: ${KonversiWaktuJadwal.formatWaktuWib(t)}',
                          style: tema.textTheme.bodySmall,
                        ),
                      if (meta?.latitude != null && meta?.longitude != null)
                        Text(
                          'Koordinat jepretan: ${meta!.latitude!.toStringAsFixed(6)}, '
                          '${meta.longitude!.toStringAsFixed(6)}'
                          '${akurasiAktual == null ? '' : ' · Akurasi ±${_formatMeter(akurasiAktual)} m'}'
                          '${jarakAktual == null ? '' : ' · Jarak ${_formatMeter(jarakAktual)} m'}',
                          style: tema.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      else
                        Text(
                          'Koordinat jepretan: belum tersedia',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: skema.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (syaratAfter.infoLokasi case final infoLok?)
                DecoratedBox(
                  key: const ValueKey('info-lokasi-after'),
                  decoration: BoxDecoration(
                    color: skema.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: skema.onSecondaryContainer,
                        ),
                        Expanded(
                          child: Text(
                            infoLok,
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (pesanSyaratLokasi != null) ...[
                _KotakPeringatanPenugasan(
                  key: const ValueKey('galat-lokasi-after'),
                  pesan: [pesanSyaratLokasi],
                ),
                if (_pesanKesiapanKamera case final pesanSiap?)
                  DecoratedBox(
                    key: const ValueKey('status-kesiapan-lokasi-after'),
                    decoration: BoxDecoration(
                      color: _siapAmbilFotoBaru
                          ? (tema.brightness == Brightness.dark
                                ? const Color(0xFF17362A)
                                : const Color(0xFFE4F6EC))
                          : skema.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _siapAmbilFotoBaru
                            ? (tema.brightness == Brightness.dark
                                  ? const Color(0xFF8CE0B5)
                                  : const Color(0xFF0E684B))
                            : skema.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Icon(
                            _siapAmbilFotoBaru
                                ? Icons.gps_fixed
                                : Icons.gps_not_fixed,
                            size: 18,
                            color: _siapAmbilFotoBaru
                                ? (tema.brightness == Brightness.dark
                                      ? const Color(0xFF8CE0B5)
                                      : const Color(0xFF0E684B))
                                : skema.secondary,
                          ),
                          Expanded(
                            child: Text(
                              pesanSiap,
                              style: tema.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('tombol-coba-lokasi-after'),
                      onPressed: (_sibukLokal || state.sedangSelesai)
                          ? null
                          : () => _cobaBacaLokasiLagi(jadwal),
                      icon: const Icon(Icons.my_location, size: 18),
                      label: const Text('Coba Lagi'),
                    ),
                    if (!kIsWeb &&
                        (_alasanLokasiGagal == AlasanPosisiGagal.izinDitolak ||
                            _alasanLokasiGagal ==
                                AlasanPosisiGagal.layananNonaktif))
                      OutlinedButton.icon(
                        onPressed: _bukaPengaturanLokasi,
                        icon: const Icon(Icons.settings_outlined, size: 18),
                        label: const Text('Buka Pengaturan Lokasi'),
                      ),
                  ],
                ),
              ],
              if (daftarErrorSelesai.isNotEmpty)
                _KotakPeringatanPenugasan(
                  key: state.statusSelesaiBelumDiketahui
                      ? const ValueKey('galat-selesai-timeout-api')
                      : const ValueKey('galat-selesai-422-api'),
                  pesan: daftarErrorSelesai,
                ),
              if (state.statusSelesaiBelumDiketahui)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('tombol-cek-status-selesai-api'),
                      onPressed: state.memuatDetail ? null : _muat,
                      icon: const Icon(Icons.sync, size: 18),
                      label: const Text('Cek Status di Server'),
                    ),
                  ],
                ),
              TextField(
                key: const ValueKey('input-catatan-penyelesaian-api'),
                controller: _catatanCtrl,
                enabled: !state.sedangSelesai,
                maxLines: 3,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Catatan penyelesaian (opsional)',
                  hintText:
                      'Contoh: Seluruh tumpukan sampah sudah diangkut dan area dibersihkan.',
                ),
              ),
              if (_galatCatatanLokal case final errCat?)
                _KotakPeringatanPenugasan(pesan: [errCat]),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('tombol-kirim-selesai-api'),
                    onPressed: siapKirim ? () => _kirimPenyelesaian(jadwal) : null,
                    icon: state.sedangSelesai
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      state.sedangSelesai
                          ? 'Mengirim bukti…'
                          : state.statusSelesaiBelumDiketahui
                          ? 'Kirim Ulang (Kunci Sama)'
                          : 'Kirim Bukti Foto After',
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('tombol-ambil-ulang-after'),
                    onPressed: (_sibukLokal || state.sedangSelesai)
                        ? null
                        : () => _ambilFotoAfter(jadwal),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Ambil Ulang'),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _dapatkanCubit();
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return BlocConsumer<PetugasPenugasanCubit, PetugasPenugasanState>(
      bloc: cubit,
      listenWhen: (sebelum, sesudah) =>
          !sebelum.sesiDitolak && sesudah.sesiDitolak,
      listener: (context, state) {
        tanganiSesiBerakhir(
          context,
          pesan:
              state.pesanErrorDetail ??
              state.pesanErrorMulai ??
              state.pesanErrorSelesai,
        );
      },
      builder: (context, state) {
        final cocok = state.jadwalIdDetailAktif == widget.jadwalId;
        final item = cocok
            ? (state.detail ?? widget.ringkasanAwal)
            : widget.ringkasanAwal;
        final jadwal = item?.jadwal;
        final sedangAksi = state.sedangMulai || state.sedangSelesai;

        return PopScope(
          canPop: !sedangAksi,
          child: KerangkaPeran(
            peran: PeranAkun.petugas,
            ruteAktif: '/petugas/jadwal',
            menu: _menuPetugas,
            navigasiAktif: !sedangAksi,
            child: KontenWarga(
              maxLebar: 980,
              children: [
                JudulHalamanWarga(
                  judul: 'Detail Penugasan #${widget.jadwalId}',
                  deskripsi: jadwal?.kodeLaporan ?? 'Memuat detail penugasan…',
                  aksi: OutlinedButton.icon(
                    onPressed: (state.memuatDetail || sedangAksi) ? null : _muat,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Muat ulang'),
                  ),
                ),
                if (state.memuatDetail && item == null)
                  const PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        LinearProgressIndicator(
                          semanticsLabel: 'Memuat detail penugasan',
                        ),
                        Text('Memuat detail penugasan dan foto awal…'),
                      ],
                    ),
                  )
                else if (cocok && state.pesanErrorDetail != null && item == null)
                  KeadaanGlow(
                    judul: state.aksesDitolakDetail
                        ? 'Akses penugasan ditolak'
                        : 'Detail penugasan belum tersedia',
                    pesan: state.pesanErrorDetail!,
                    icon: state.aksesDitolakDetail
                        ? Icons.lock_outline
                        : Icons.error_outline,
                    aksi: state.aksesDitolakDetail
                        ? null
                        : OutlinedButton.icon(
                            onPressed: _muat,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Coba lagi'),
                          ),
                  )
                else if (item != null && jadwal != null) ...[
                  if (state.memuatDetail)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Memperbarui detail penugasan',
                      ),
                    ),
                  if (cocok && state.pesanErrorDetail != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _KotakPeringatanPenugasan(
                        pesan: [state.pesanErrorDetail!],
                      ),
                    ),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              jadwal.kodeLaporan,
                              style: tema.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            LabelGlow(jadwal.status),
                            if (jadwal.statusLaporan != null)
                              LabelGlow('Laporan: ${jadwal.statusLaporan}'),
                          ],
                        ),
                        Row(
                          spacing: 8,
                          children: [
                            Icon(
                              Icons.event_outlined,
                              size: 18,
                              color: skema.primary,
                            ),
                            Expanded(
                              child: SelectableText(
                                jadwal.rentangWaktuWib,
                                style: tema.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 1),
                        Text(
                          'Peran Anda dalam Jadwal',
                          style: tema.textTheme.titleSmall,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (item.labelPeranOperasionalSaya
                                case final peranOp?)
                              LabelGlow(peranOp),
                            LabelGlow(
                              item.labelPeranSaya,
                              icon: item.sayaKoordinator
                                  ? Icons.star_outline
                                  : Icons.person_outline,
                            ),
                          ],
                        ),
                        Text(
                          item.ringkasanPeranSaya,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: skema.primary,
                          ),
                        ),
                        if (jadwal.catatan.isNotEmpty) ...[
                          const Divider(height: 1),
                          Text(
                            'Catatan Penugasan',
                            style: tema.textTheme.titleSmall,
                          ),
                          SelectableText(jadwal.catatan),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _panelTindakanPenanganan(context, item, state),
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Text(
                          'Lokasi Penugasan',
                          style: tema.textTheme.titleMedium,
                        ),
                        if (jadwal.alamat != null && jadwal.alamat!.isNotEmpty)
                          SelectableText('Alamat: ${jadwal.alamat}'),
                        if (jadwal.kecamatan != null || jadwal.patokan != null)
                          SelectableText(
                            [
                              if (jadwal.kecamatan != null &&
                                  jadwal.kecamatan!.isNotEmpty)
                                'Kecamatan ${jadwal.kecamatan!}',
                              if (jadwal.patokan != null &&
                                  jadwal.patokan!.isNotEmpty)
                                'Patokan: ${jadwal.patokan!}',
                            ].join(' · '),
                          ),
                        if (jadwal.punyaKoordinat) ...[
                          SelectableText(
                            'Koordinat: ${jadwal.latitude!.toStringAsFixed(6)}, '
                            '${jadwal.longitude!.toStringAsFixed(6)}',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              height: 220,
                              child: PetaLaporan(
                                pusatAwal: LatLng(
                                  jadwal.latitude!,
                                  jadwal.longitude!,
                                ),
                                titik: LatLng(
                                  jadwal.latitude!,
                                  jadwal.longitude!,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Text(
                          'Tim & Koordinator',
                          style: tema.textTheme.titleMedium,
                        ),
                        Text(
                          'Koordinator: ${jadwal.labelKoordinator}',
                          style: tema.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (jadwal.anggota.isNotEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 8,
                            children: [
                              for (final anggota in jadwal.anggota)
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: skema.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: anggota.userId == widget.akun.id
                                          ? skema.primary
                                          : skema.outlineVariant,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          anggota.userId == widget.akun.id
                                              ? '${anggota.nama} (Anda)'
                                              : anggota.nama,
                                          style: tema.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        if (anggota.labelPeranOperasionalTampil
                                            case final peranOp?)
                                          LabelGlow(peranOp),
                                        if (anggota.isKoordinator)
                                          const LabelGlow(
                                            'Koordinator',
                                            icon: Icons.star_outline,
                                          )
                                        else
                                          const LabelGlow(
                                            'Anggota',
                                            icon: Icons.person_outline,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          )
                        else
                          Text(
                            'Daftar anggota tim belum disertakan pada ringkasan ini.',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PanelGlow(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Text(
                          'Informasi Laporan & Foto Bukti Awal',
                          style: tema.textTheme.titleMedium,
                        ),
                        if (item.kategori != null && item.kategori!.isNotEmpty)
                          Text('Kategori: ${item.kategori!}'),
                        if (item.jenisSampah.isNotEmpty)
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final jenis in item.jenisSampah)
                                LabelGlow(jenis),
                            ],
                          ),
                        if (item.deskripsiLaporan != null &&
                            item.deskripsiLaporan!.isNotEmpty)
                          SelectableText(item.deskripsiLaporan!),
                        if (item.fotoAwal.isEmpty)
                          Text(
                            state.memuatDetail
                                ? 'Memuat foto bukti awal…'
                                : 'Foto bukti awal belum tersedia.',
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: skema.onSurfaceVariant,
                            ),
                          )
                        else
                          KisiGlow(
                            kolomMaksimal: 3,
                            lebarMinimum: 160,
                            jarak: 10,
                            children: [
                              for (final foto in item.fotoAwal)
                                InkWell(
                                  key: ValueKey(
                                    'foto-awal-penugasan-${foto.slot}',
                                  ),
                                  onTap: foto.bytes != null
                                      ? () => _pratinjauGambar(
                                          judul:
                                              'Foto Bukti Awal · Slot ${foto.slot}',
                                          bytes: foto.bytes!,
                                        )
                                      : null,
                                  borderRadius: BorderRadius.circular(10),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: skema.surfaceContainerLowest,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: skema.outlineVariant,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(9),
                                              ),
                                          child: SizedBox(
                                            height: 130,
                                            child: foto.bytes != null
                                                ? Image.memory(
                                                    foto.bytes!,
                                                    fit: BoxFit.cover,
                                                  )
                                                : Center(
                                                    child: Icon(
                                                      foto.gagalUnduh
                                                          ? Icons
                                                                .broken_image_outlined
                                                          : Icons
                                                                .image_outlined,
                                                      color: skema
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text(
                                            foto.gagalUnduh
                                                ? 'Slot ${foto.slot} · Gagal dimuat'
                                                : 'Foto awal ${foto.slot}',
                                            style: tema.textTheme.bodySmall,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KotakPeringatanPenugasan extends StatelessWidget {
  const _KotakPeringatanPenugasan({super.key, required this.pesan});

  final List<String> pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final teks in pesan)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 16,
                    color: skema.onErrorContainer,
                  ),
                  Expanded(
                    child: Text(
                      teks,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
