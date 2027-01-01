import 'package:flutter/material.dart';

import '../models/laporan_sampah.dart';
import '../theme/app_theme.dart';
import 'kerangka_warga.dart';

/// Item ringkas yang ditampilkan pada bagian Laporan Terbaru di Dashboard Warga.
class ItemLaporanDashboardWarga {
  const ItemLaporanDashboardWarga({
    required this.laporan,
    required this.namaKategori,
  });

  final LaporanSampah laporan;
  final String namaKategori;
}

/// Tampilan utama Dashboard Warga yang selaras dengan acuan visual Dashboard Admin:
/// header ringkas 2 baris, tindakan utama Buat Laporan, diikuti Laporan Terbaru
/// yang mengutamakan jenis, lokasi, dan status serta meletakkan kode secara sekunder.
class DashboardWargaView extends StatefulWidget {
  const DashboardWargaView({
    super.key,
    required this.namaWarga,
    required this.modeApi,
    required this.memuatAwal,
    required this.sedangRefresh,
    required this.daftar,
    this.belumDibacaLokal = 0,
    this.galat,
    required this.onMuatUlang,
    required this.onBuatLaporan,
    required this.onBukaRiwayat,
    required this.onBukaNotifikasi,
    required this.onBukaDetail,
  });

  final String namaWarga;
  final bool modeApi;
  final bool memuatAwal;
  final bool sedangRefresh;
  final List<ItemLaporanDashboardWarga> daftar;
  final int belumDibacaLokal;
  final String? galat;
  final VoidCallback onMuatUlang;
  final VoidCallback onBuatLaporan;
  final VoidCallback onBukaRiwayat;
  final VoidCallback onBukaNotifikasi;
  final ValueChanged<LaporanSampah> onBukaDetail;

  @override
  State<DashboardWargaView> createState() => _DashboardWargaViewState();
}

class _DashboardWargaViewState extends State<DashboardWargaView> {
  String _filterStatus = 'semua'; // semua | berjalan | selesai

  int _tahapProgres(StatusPenanganan status) => switch (status) {
    StatusPenanganan.baru || StatusPenanganan.menungguKlarifikasi => 0,
    StatusPenanganan.diterima => 1,
    StatusPenanganan.dijadwalkan => 2,
    StatusPenanganan.sedangDitangani || StatusPenanganan.diproses => 3,
    StatusPenanganan.selesai => 4,
    StatusPenanganan.ditolak || StatusPenanganan.ditutupSebagaiDuplikat => 0,
  };

  @override
  Widget build(BuildContext context) {
    final daftar = widget.daftar;
    final perluKlarifikasi = daftar
        .where(
          (item) =>
              item.laporan.statusPenanganan ==
              StatusPenanganan.menungguKlarifikasi,
        )
        .toList(growable: false);
    final berjalan = daftar
        .where(
          (item) =>
              item.laporan.statusPenanganan != StatusPenanganan.selesai &&
              item.laporan.statusPenanganan != StatusPenanganan.ditolak &&
              item.laporan.statusPenanganan !=
                  StatusPenanganan.ditutupSebagaiDuplikat,
        )
        .toList(growable: false);
    final selesai = daftar
        .where(
          (item) => item.laporan.statusPenanganan == StatusPenanganan.selesai,
        )
        .toList(growable: false);

    final daftarTampil = switch (_filterStatus) {
      'berjalan' => berjalan,
      'selesai' => selesai,
      _ => daftar,
    };

    ItemLaporanDashboardWarga? laporanAktifUtama;
    for (final item in daftar) {
      final st = item.laporan.statusPenanganan;
      if (st == StatusPenanganan.sedangDitangani ||
          st == StatusPenanganan.diproses ||
          st == StatusPenanganan.dijadwalkan ||
          st == StatusPenanganan.diterima) {
        laporanAktifUtama = item;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KartuAksiBuatLaporan(
          namaWarga: widget.namaWarga,
          totalLaporan: daftar.length,
          sedangMemuat: widget.memuatAwal,
          sedangRefresh: widget.sedangRefresh,
          onMuatUlang: widget.onMuatUlang,
          onBuatLaporan: widget.onBuatLaporan,
        ),
        const SizedBox(height: 10),
        _BarPintasanWarga(
          totalLaporan: daftar.length,
          belumDibaca: widget.belumDibacaLokal,
          perluKlarifikasi: perluKlarifikasi.length,
          onBukaRiwayat: widget.onBukaRiwayat,
          onBukaNotifikasi: widget.onBukaNotifikasi,
          onBukaKlarifikasi: () {
            if (perluKlarifikasi.length == 1) {
              widget.onBukaDetail(perluKlarifikasi.first.laporan);
            } else {
              widget.onBukaRiwayat();
            }
          },
        ),
        const SizedBox(height: 14),
        if (widget.memuatAwal) ...[
          const _KerangkaMemuatDashboardWarga(),
        ] else if (widget.galat != null && daftar.isEmpty) ...[
          _PanelGalatDashboardWarga(
            pesan: widget.galat!,
            onMuatUlang: widget.onMuatUlang,
          ),
        ] else ...[
          if (widget.sedangRefresh)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(
                  semanticsLabel: 'Memperbarui laporan warga',
                ),
              ),
            ),
          if (widget.galat != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PitaGalatRingkasWarga(
                pesan: widget.galat!,
                onCobaLagi: widget.onMuatUlang,
              ),
            ),
          if (perluKlarifikasi.isNotEmpty) ...[
            _PitaKlarifikasiWarga(
              jumlah: perluKlarifikasi.length,
              kodePertama: perluKlarifikasi.first.laporan.kodeLaporan,
              onBuka: () {
                if (perluKlarifikasi.length == 1) {
                  widget.onBukaDetail(perluKlarifikasi.first.laporan);
                } else {
                  widget.onBukaRiwayat();
                }
              },
            ),
            const SizedBox(height: 12),
          ],
          if (laporanAktifUtama != null) ...[
            _KartuPerkembanganLaporanAktif(
              item: laporanAktifUtama,
              tahap: _tahapProgres(laporanAktifUtama.laporan.statusPenanganan),
              onBukaDetail: () =>
                  widget.onBukaDetail(laporanAktifUtama!.laporan),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              const Expanded(child: _KepalaLaporanTerbaru()),
              TextButton(
                key: const ValueKey('dashboard-warga-buka-riwayat'),
                onPressed: widget.onBukaRiwayat,
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Riwayat →'),
              ),
            ],
          ),
          if (daftar.length >= 2) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('dashboard-warga-filter-semua'),
                    label: Text('Semua (${daftar.length})'),
                    selected: _filterStatus == 'semua',
                    onSelected: (_) => setState(() => _filterStatus = 'semua'),
                  ),
                  ChoiceChip(
                    key: const ValueKey('dashboard-warga-filter-berjalan'),
                    label: Text('Berjalan (${berjalan.length})'),
                    selected: _filterStatus == 'berjalan',
                    onSelected: (_) =>
                        setState(() => _filterStatus = 'berjalan'),
                  ),
                  ChoiceChip(
                    key: const ValueKey('dashboard-warga-filter-selesai'),
                    label: Text('Selesai (${selesai.length})'),
                    selected: _filterStatus == 'selesai',
                    onSelected: (_) =>
                        setState(() => _filterStatus = 'selesai'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (daftar.isEmpty)
            KeadaanGlow(
              key: const ValueKey('dashboard-warga-kosong'),
              judul: 'Belum ada laporan',
              pesan:
                  'Gunakan tombol Buat Laporan di atas untuk mengirim laporan sampah pertama Anda.',
              icon: Icons.receipt_long_outlined,
              aksi: FilledButton.icon(
                onPressed: widget.onBuatLaporan,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Buat Laporan'),
              ),
            )
          else if (daftarTampil.isEmpty)
            KeadaanGlow(
              judul: 'Tidak ada laporan pada filter ini',
              pesan: 'Pilih filter Semua untuk melihat seluruh laporan Anda.',
              icon: Icons.filter_list_off_outlined,
              aksi: OutlinedButton(
                onPressed: () => setState(() => _filterStatus = 'semua'),
                child: const Text('Tampilkan Semua'),
              ),
            )
          else
            _DaftarLaporanTerbaruWarga(
              daftar: daftarTampil.take(6).toList(growable: false),
              onBukaDetail: widget.onBukaDetail,
            ),
        ],
      ],
    );
  }
}

class _KartuAksiBuatLaporan extends StatelessWidget {
  const _KartuAksiBuatLaporan({
    required this.namaWarga,
    required this.totalLaporan,
    required this.sedangMemuat,
    required this.sedangRefresh,
    required this.onMuatUlang,
    required this.onBuatLaporan,
  });

  final String namaWarga;
  final int totalLaporan;
  final bool sedangMemuat;
  final bool sedangRefresh;
  final VoidCallback onMuatUlang;
  final VoidCallback onBuatLaporan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final sapaan = namaWarga.trim().isEmpty
        ? 'Beranda Warga · Kota Bandung'
        : 'Halo, ${namaWarga.trim()} · Kota Bandung';

    final gradasi = gelap
        ? const [Color(0xFF102259), Color(0xFF0A1742)]
        : const [AppTheme.biruKobalt, AppTheme.biruDalam];

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: DecoratedBox(
        key: const ValueKey('kartu-aksi-buat-laporan'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradasi,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          border: gelap
              ? Border.all(color: skema.primary.withValues(alpha: 0.35))
              : null,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        sapaan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFDCE8FF),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('dashboard-warga-muat-ulang'),
                    tooltip: 'Muat ulang',
                    onPressed: sedangRefresh ? null : onMuatUlang,
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      minimumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                    ),
                    icon: sedangRefresh
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.refresh, size: 17),
                  ),
                ],
              ),
              Material(
                key: const ValueKey('tombol-buat-laporan-utama'),
                color: gelap ? const Color(0xFFEAF1FF) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: sedangMemuat ? null : onBuatLaporan,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 54),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        spacing: 10,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppTheme.biruKobalt,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.add_a_photo_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 1,
                              children: [
                                Text(
                                  'Buat Laporan',
                                  style: TextStyle(
                                    color: AppTheme.biruDalam,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Ambil 3 foto & tandai lokasi di peta',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF4B5B78),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: AppTheme.biruKobalt,
                          ),
                        ],
                      ),
                    ),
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

class _BarPintasanWarga extends StatelessWidget {
  const _BarPintasanWarga({
    required this.totalLaporan,
    required this.belumDibaca,
    required this.perluKlarifikasi,
    required this.onBukaRiwayat,
    required this.onBukaNotifikasi,
    required this.onBukaKlarifikasi,
  });

  final int totalLaporan;
  final int belumDibaca;
  final int perluKlarifikasi;
  final VoidCallback onBukaRiwayat;
  final VoidCallback onBukaNotifikasi;
  final VoidCallback onBukaKlarifikasi;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: _TilePintasanWarga(
            key: const ValueKey('pintasan-warga-riwayat'),
            ikon: Icons.receipt_long_outlined,
            label: 'Riwayat',
            badge: totalLaporan > 0 ? '$totalLaporan' : null,
            onTap: onBukaRiwayat,
          ),
        ),
        Expanded(
          child: _TilePintasanWarga(
            key: const ValueKey('pintasan-warga-notifikasi'),
            ikon: Icons.notifications_outlined,
            label: 'Notifikasi',
            badge: belumDibaca > 0 ? '$belumDibaca' : null,
            aksenHangat: belumDibaca > 0,
            onTap: onBukaNotifikasi,
          ),
        ),
        Expanded(
          child: _TilePintasanWarga(
            key: const ValueKey('pintasan-warga-klarifikasi'),
            ikon: Icons.edit_note_rounded,
            label: 'Klarifikasi',
            badge: perluKlarifikasi > 0 ? '$perluKlarifikasi' : null,
            aksenHangat: perluKlarifikasi > 0,
            onTap: onBukaKlarifikasi,
          ),
        ),
      ],
    );
  }
}

class _TilePintasanWarga extends StatelessWidget {
  const _TilePintasanWarga({
    super.key,
    required this.ikon,
    required this.label,
    required this.onTap,
    this.badge,
    this.aksenHangat = false,
  });

  final IconData ikon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final bool aksenHangat;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: aksenHangat
                          ? skema.secondaryContainer
                          : skema.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      ikon,
                      size: 18,
                      color: aksenHangat ? AppTheme.jinggaBara : skema.primary,
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      right: -6,
                      top: -5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: aksenHangat
                              ? AppTheme.jinggaBara
                              : AppTheme.biruKobalt,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: tema.textTheme.labelMedium?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: skema.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KartuPerkembanganLaporanAktif extends StatelessWidget {
  const _KartuPerkembanganLaporanAktif({
    required this.item,
    required this.tahap,
    required this.onBukaDetail,
  });

  final ItemLaporanDashboardWarga item;
  final int tahap; // 1..4
  final VoidCallback onBukaDetail;

  static const _langkah = ['Diterima', 'Dijadwalkan', 'Ditangani', 'Selesai'];

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final kode = item.laporan.kodeLaporan ?? '#${item.laporan.idLaporan ?? 0}';
    final indeksAktif = (tahap - 1).clamp(0, 3);

    return Card(
      key: const ValueKey('kartu-perkembangan-laporan-aktif'),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onBukaDetail,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.track_changes_rounded,
                    size: 18,
                    color: skema.primary,
                  ),
                  Expanded(
                    child: Text(
                      'Perkembangan Laporan Aktif · $kode',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: skema.onSurfaceVariant,
                  ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < _langkah.length; i++)
                    Expanded(
                      child: Column(
                        spacing: 4,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 3,
                                  color: i == 0
                                      ? Colors.transparent
                                      : (i <= indeksAktif
                                            ? skema.primary
                                            : skema.outlineVariant),
                                ),
                              ),
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i < indeksAktif
                                      ? skema.primary
                                      : i == indeksAktif
                                      ? AppTheme.jinggaBara
                                      : skema.surfaceContainerHigh,
                                ),
                                child: Icon(
                                  i < indeksAktif
                                      ? Icons.check
                                      : i == indeksAktif
                                      ? Icons.local_shipping
                                      : Icons.circle,
                                  size: i == indeksAktif ? 11 : 9,
                                  color: i <= indeksAktif
                                      ? Colors.white
                                      : skema.outline,
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 3,
                                  color: i == _langkah.length - 1
                                      ? Colors.transparent
                                      : (i < indeksAktif
                                            ? skema.primary
                                            : skema.outlineVariant),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            _langkah[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == indeksAktif
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: i == indeksAktif
                                  ? skema.onSurface
                                  : skema.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PitaKlarifikasiWarga extends StatelessWidget {
  const _PitaKlarifikasiWarga({
    required this.jumlah,
    required this.onBuka,
    this.kodePertama,
  });

  final int jumlah;
  final String? kodePertama;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final gelap = tema.brightness == Brightness.dark;
    final latar = gelap ? const Color(0xFF332016) : AppTheme.jinggaLembut;
    final aksen = gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks;
    final border = gelap ? const Color(0xFF7D431E) : const Color(0xFFFFCEB0);

    return Card(
      key: const ValueKey('pita-klarifikasi-warga'),
      color: latar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(Icons.priority_high_rounded, size: 19, color: aksen),
                Expanded(
                  child: Text(
                    jumlah == 1 && kodePertama != null
                        ? 'Permintaan Klarifikasi · $kodePertama'
                        : '$jumlah laporan menunggu balasan klarifikasi Anda.',
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: aksen,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Admin meminta pelengkapan data atau foto sebelum laporan diproses lebih lanjut.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: gelap ? const Color(0xFFFFE5D6) : const Color(0xFF752905),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const ValueKey('tombol-balas-klarifikasi-warga'),
                onPressed: onBuka,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.jinggaBara,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.reply_rounded, size: 17),
                label: const Text('Balas Klarifikasi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KepalaLaporanTerbaru extends StatelessWidget {
  const _KepalaLaporanTerbaru();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Text(
      'Laporan Terbaru',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: tema.textTheme.titleLarge,
    );
  }
}

class _DaftarLaporanTerbaruWarga extends StatelessWidget {
  const _DaftarLaporanTerbaruWarga({
    required this.daftar,
    required this.onBukaDetail,
  });

  final List<ItemLaporanDashboardWarga> daftar;
  final ValueChanged<LaporanSampah> onBukaDetail;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, batas) {
        final duaKolom = batas.maxWidth >= 820;
        if (!duaKolom) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final item in daftar)
                _KartuLaporanWarga(
                  item: item,
                  onTap: () => onBukaDetail(item.laporan),
                ),
            ],
          );
        }

        const jarak = 12.0;
        final lebarKartu = (batas.maxWidth - jarak) / 2;
        return Wrap(
          spacing: jarak,
          runSpacing: jarak,
          children: [
            for (final item in daftar)
              SizedBox(
                width: lebarKartu,
                child: _KartuLaporanWarga(
                  item: item,
                  onTap: () => onBukaDetail(item.laporan),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _KartuLaporanWarga extends StatelessWidget {
  const _KartuLaporanWarga({
    required this.item,
    required this.onTap,
  });

  final ItemLaporanDashboardWarga item;
  final VoidCallback onTap;

  Color _warnaStrip(BuildContext context, StatusPenanganan status) {
    final skema = Theme.of(context).colorScheme;
    final gelap = Theme.of(context).brightness == Brightness.dark;
    return switch (status) {
      StatusPenanganan.selesai || StatusPenanganan.diterima =>
        gelap ? const Color(0xFF6EE7B7) : const Color(0xFF178254),
      StatusPenanganan.menungguKlarifikasi =>
        gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaBara,
      StatusPenanganan.ditolak || StatusPenanganan.ditutupSebagaiDuplikat =>
        skema.error,
      StatusPenanganan.baru ||
      StatusPenanganan.dijadwalkan ||
      StatusPenanganan.sedangDitangani ||
      StatusPenanganan.diproses => skema.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final laporan = item.laporan;
    final kode = (laporan.kodeLaporan ?? '').trim().isEmpty
        ? '#${laporan.idLaporan ?? 0}'
        : laporan.kodeLaporan!.trim();
    final jenis = item.namaKategori.trim().isEmpty
        ? 'Laporan Sampah'
        : item.namaKategori.trim();
    final kecamatan = laporan.kecamatan.trim().isEmpty
        ? 'Bandung'
        : laporan.kecamatan.trim();
    final patokan = laporan.deskripsiLokasi.trim();
    final lokasi = patokan.isEmpty ? kecamatan : '$kecamatan · $patokan';
    final labelStatus = laporan.statusPenanganan == StatusPenanganan.baru
        ? 'Menunggu verifikasi'
        : laporan.statusPenanganan.nilaiDatabase;
    final strip = _warnaStrip(context, laporan.statusPenanganan);
    final perluBalasan =
        laporan.statusPenanganan == StatusPenanganan.menungguKlarifikasi;

    return Card(
      key: ValueKey('kartu-warga-$kode'),
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: strip, width: 4)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                // Baris 1: Jenis laporan (utama) + Status rata kanan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        jenis,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: skema.onSurface,
                        ),
                      ),
                    ),
                    LabelGlow(labelStatus),
                  ],
                ),
                // Baris 2: Lokasi mudah dipindai
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.location_on_outlined,
                        size: 15,
                        color: skema.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        lokasi,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          height: 1.38,
                          color: skema.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                // Baris 3: Waktu + Kode laporan (sekunder) + chevron detail
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              Icon(
                                Icons.schedule_outlined,
                                size: 13.5,
                                color: skema.onSurfaceVariant,
                              ),
                              Flexible(
                                child: Text(
                                  waktuWibWarga(laporan.dibuatAtUtc),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tema.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                    color: skema.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            key: ValueKey('kode-sekunder-warga-$kode'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: skema.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: skema.outlineVariant),
                            ),
                            child: Text(
                              kode,
                              style: tema.textTheme.labelSmall?.copyWith(
                                color: skema.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 19,
                      color: perluBalasan ? strip : skema.onSurfaceVariant,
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
}

class _PitaGalatRingkasWarga extends StatelessWidget {
  const _PitaGalatRingkasWarga({
    required this.pesan,
    required this.onCobaLagi,
  });

  final String pesan;
  final VoidCallback onCobaLagi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: skema.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          spacing: 8,
          children: [
            Icon(Icons.error_outline, size: 18, color: skema.onErrorContainer),
            Expanded(
              child: Text(
                pesan,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: onCobaLagi,
              style: TextButton.styleFrom(
                foregroundColor: skema.onErrorContainer,
                minimumSize: const Size(44, 34),
              ),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelGalatDashboardWarga extends StatelessWidget {
  const _PanelGalatDashboardWarga({
    required this.pesan,
    required this.onMuatUlang,
  });

  final String pesan;
  final VoidCallback onMuatUlang;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return PanelGlow(
      key: const ValueKey('dashboard-warga-galat'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: skema.errorContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.error_outline,
              size: 21,
              color: skema.onErrorContainer,
            ),
          ),
          Text(
            'Laporan belum dapat dimuat',
            style: tema.textTheme.titleMedium,
          ),
          Text(pesan, style: tema.textTheme.bodySmall),
          FilledButton.icon(
            onPressed: onMuatUlang,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Muat ulang'),
          ),
        ],
      ),
    );
  }
}

class _KerangkaMemuatDashboardWarga extends StatelessWidget {
  const _KerangkaMemuatDashboardWarga();

  @override
  Widget build(BuildContext context) {
    final balok = Theme.of(context).colorScheme.surfaceContainerHigh;

    Widget kotak({double? lebar, required double tinggi}) => Container(
      width: lebar,
      height: tinggi,
      decoration: BoxDecoration(
        color: balok,
        borderRadius: BorderRadius.circular(8),
      ),
    );

    return Column(
      key: const ValueKey('dashboard-warga-memuat'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: const LinearProgressIndicator(semanticsLabel: 'Memuat laporan'),
        ),
        for (var i = 0; i < 2; i++)
          PanelGlow(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                kotak(lebar: 170, tinggi: 16),
                kotak(lebar: double.infinity, tinggi: 14),
                kotak(lebar: 140, tinggi: 12),
              ],
            ),
          ),
      ],
    );
  }
}
