import 'package:flutter/material.dart';

import '../models/laporan_sampah.dart';
import '../services/gub_api_service.dart';
import '../theme/app_theme.dart';
import 'kerangka_warga.dart';

/// Filter tampilan fokus utama pada Dashboard Admin.
enum FokusDashboardAdmin { semua, laporanBaru, balasanKlarifikasi }

/// Tampilan utama Dashboard Admin yang memfokuskan peninjauan pada
/// Laporan Baru dan Balasan Klarifikasi secara terpisah dan mudah dipindai.
class DashboardAdminView extends StatefulWidget {
  const DashboardAdminView({
    super.key,
    required this.namaAdmin,
    required this.modeApi,
    required this.memuatAwal,
    required this.sedangRefresh,
    required this.laporanBaru,
    required this.balasanKlarifikasi,
    this.metaRingkasan,
    this.siapDijadwalkanLokal = const <Map<String, Object?>>[],
    this.galatUtama,
    this.galatBalasan,
    required this.onMuatUlang,
    required this.onBukaSemuaLaporan,
    required this.onTinjauLaporan,
    this.onJadwalkanLokal,
  });

  final String namaAdmin;
  final bool modeApi;
  final bool memuatAwal;
  final bool sedangRefresh;
  final List<Map<String, Object?>> laporanBaru;
  final List<Map<String, Object?>> balasanKlarifikasi;
  final MetaDaftarLaporanAdminApi? metaRingkasan;
  final List<Map<String, Object?>> siapDijadwalkanLokal;
  final String? galatUtama;
  final String? galatBalasan;
  final VoidCallback onMuatUlang;
  final VoidCallback onBukaSemuaLaporan;
  final void Function(int idLaporan, {String? kodeLaporan}) onTinjauLaporan;
  final void Function(Map<String, Object?> item)? onJadwalkanLokal;

  @override
  State<DashboardAdminView> createState() => _DashboardAdminViewState();
}

class _DashboardAdminViewState extends State<DashboardAdminView> {
  FokusDashboardAdmin _fokus = FokusDashboardAdmin.semua;

  void _aturFokus(FokusDashboardAdmin target) {
    setState(() {
      _fokus = _fokus == target ? FokusDashboardAdmin.semua : target;
    });
  }

  int get _jumlahBaruTampil {
    if (widget.galatUtama != null && widget.laporanBaru.isEmpty) {
      return 0;
    }
    final dariMeta = widget.metaRingkasan?.jumlahBaru;
    if (dariMeta != null && dariMeta >= widget.laporanBaru.length) {
      return dariMeta;
    }
    return widget.laporanBaru.length;
  }

  int get _jumlahBalasanTampil {
    if (widget.galatBalasan != null && widget.balasanKlarifikasi.isEmpty) {
      return 0;
    }
    final dariMeta = widget.metaRingkasan?.balasanBelumDitinjau;
    if (dariMeta != null && dariMeta >= widget.balasanKlarifikasi.length) {
      return dariMeta;
    }
    return widget.balasanKlarifikasi.length;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final totalBaru = _jumlahBaruTampil;
    final totalBalasan = _jumlahBalasanTampil;
    final gagalBaru = widget.galatUtama != null && widget.laporanBaru.isEmpty;
    final gagalBalasan =
        widget.galatBalasan != null && widget.balasanKlarifikasi.isEmpty;
    final adaData =
        widget.laporanBaru.isNotEmpty || widget.balasanKlarifikasi.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HeaderDashboardAdmin(
          namaAdmin: widget.namaAdmin,
          sedangRefresh: widget.sedangRefresh,
          onMuatUlang: widget.onMuatUlang,
          onBukaSemuaLaporan: widget.onBukaSemuaLaporan,
        ),
        if (widget.memuatAwal) ...[
          const _KerangkaMemuatDashboardAdmin(),
        ] else if (widget.galatUtama != null && !adaData) ...[
          _PanelGalatDashboardAdmin(
            pesan: widget.galatUtama!,
            onMuatUlang: widget.onMuatUlang,
          ),
        ] else ...[
          if (widget.sedangRefresh)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(
                  semanticsLabel: 'Memperbarui antrean laporan',
                ),
              ),
            ),
          if (widget.galatUtama != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _PitaGalatParsial(
                pesan: widget.galatUtama!,
                onCobaLagi: widget.onMuatUlang,
              ),
            ),
          _KartuFokusUtamaAdmin(
            jumlahBaru: totalBaru,
            jumlahBalasan: totalBalasan,
            gagalBaru: gagalBaru,
            gagalBalasan: gagalBalasan,
            fokusAktif: _fokus,
            onPilihFokus: _aturFokus,
          ),
          if (widget.metaRingkasan case final meta?
              when meta.total != null || meta.ringkasanStatus.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PitaRingkasanMetaAdmin(
              meta: meta,
              onBukaSemuaLaporan: widget.onBukaSemuaLaporan,
            ),
          ],
          const SizedBox(height: 14),
          ..._bangunDaftarFokus(context, skema),
          if (!widget.modeApi && widget.siapDijadwalkanLokal.isNotEmpty) ...[
            const SizedBox(height: 18),
            _KepalaBagianAntrean(
              judul: 'Siap Dijadwalkan',
              jumlah: widget.siapDijadwalkanLokal.length,
              aksenJingga: false,
            ),
            const SizedBox(height: 8),
            _DaftarBarisLaporanAdmin(
              daftar: widget.siapDijadwalkanLokal.take(5).toList(),
              adalahBalasan: false,
              modeApi: widget.modeApi,
              onTinjau: widget.onTinjauLaporan,
              onJadwalkanLokal: widget.onJadwalkanLokal,
            ),
          ],
        ],
      ],
    );
  }

  List<Widget> _bangunDaftarFokus(BuildContext context, ColorScheme skema) {
    final totalBaru = _jumlahBaruTampil;
    final totalBalasan = _jumlahBalasanTampil;
    final tampilkanBalasan =
        _fokus == FokusDashboardAdmin.semua ||
        _fokus == FokusDashboardAdmin.balasanKlarifikasi;
    final tampilkanBaru =
        _fokus == FokusDashboardAdmin.semua ||
        _fokus == FokusDashboardAdmin.laporanBaru;

    // Jika keduanya kosong dan tidak ada galat parsial, tampilkan 1 state kosong tenang.
    if (_fokus == FokusDashboardAdmin.semua &&
        totalBaru == 0 &&
        totalBalasan == 0 &&
        widget.galatUtama == null &&
        widget.galatBalasan == null) {
      return [
        KeadaanGlow(
          key: const ValueKey('dashboard-admin-kosong-semua'),
          judul: 'Belum ada antrean untuk ditinjau',
          pesan:
              'Laporan baru dan balasan klarifikasi dari warga akan muncul di sini saat tersedia.',
          icon: Icons.task_alt,
          aksi: OutlinedButton.icon(
            onPressed: widget.onBukaSemuaLaporan,
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: const Text('Buka Laporan Masuk'),
          ),
        ),
      ];
    }

    final bagianBalasan = <Widget>[
      if (tampilkanBalasan) ...[
        _KepalaBagianAntrean(
          key: const ValueKey('bagian-balasan-klarifikasi'),
          judul: 'Balasan Klarifikasi',
          jumlah: totalBalasan,
          aksenJingga: true,
          onResetFokus: _fokus == FokusDashboardAdmin.balasanKlarifikasi
              ? () => setState(() => _fokus = FokusDashboardAdmin.semua)
              : null,
        ),
        const SizedBox(height: 8),
        if (widget.galatBalasan != null && widget.balasanKlarifikasi.isEmpty)
          _PitaGalatParsial(
            key: const ValueKey('galat-balasan-klarifikasi'),
            pesan: widget.galatBalasan!,
            onCobaLagi: widget.onMuatUlang,
          )
        else if (widget.balasanKlarifikasi.isEmpty)
          const _KeadaanKosongRingkas(
            key: ValueKey('kosong-balasan-klarifikasi'),
            icon: Icons.mark_chat_read_outlined,
            pesan: 'Belum ada balasan klarifikasi yang perlu ditinjau.',
          )
        else
          _DaftarBarisLaporanAdmin(
            daftar: widget.balasanKlarifikasi.take(5).toList(),
            adalahBalasan: true,
            modeApi: widget.modeApi,
            onTinjau: widget.onTinjauLaporan,
          ),
      ],
    ];

    final bagianBaru = <Widget>[
      if (tampilkanBaru) ...[
        _KepalaBagianAntrean(
          key: const ValueKey('bagian-laporan-baru'),
          judul: 'Laporan Baru',
          jumlah: totalBaru,
          aksenJingga: false,
          onResetFokus: _fokus == FokusDashboardAdmin.laporanBaru
              ? () => setState(() => _fokus = FokusDashboardAdmin.semua)
              : null,
        ),
        const SizedBox(height: 8),
        if (widget.galatUtama != null && widget.laporanBaru.isEmpty)
          _PitaGalatParsial(
            key: const ValueKey('galat-laporan-baru'),
            pesan: widget.galatUtama!,
            onCobaLagi: widget.onMuatUlang,
          )
        else if (widget.laporanBaru.isEmpty)
          const _KeadaanKosongRingkas(
            key: ValueKey('kosong-laporan-baru'),
            icon: Icons.inbox_outlined,
            pesan: 'Semua laporan baru sudah ditinjau.',
          )
        else
          _DaftarBarisLaporanAdmin(
            daftar: widget.laporanBaru.take(5).toList(),
            adalahBalasan: false,
            modeApi: widget.modeApi,
            onTinjau: widget.onTinjauLaporan,
          ),
      ],
    ];

    // Prioritaskan Balasan Klarifikasi di atas hanya ketika ada balasan masuk;
    // bila balasan kosong, tampilkan Laporan Baru lebih dulu agar langsung terlihat.
    final balasanDiAtas = totalBalasan > 0;
    if (balasanDiAtas) {
      return [
        ...bagianBalasan,
        if (tampilkanBalasan && tampilkanBaru) const SizedBox(height: 18),
        ...bagianBaru,
      ];
    }
    return [
      ...bagianBaru,
      if (tampilkanBalasan && tampilkanBaru) const SizedBox(height: 18),
      ...bagianBalasan,
    ];
  }
}

class _HeaderDashboardAdmin extends StatelessWidget {
  const _HeaderDashboardAdmin({
    required this.namaAdmin,
    required this.sedangRefresh,
    required this.onMuatUlang,
    required this.onBukaSemuaLaporan,
  });

  final String namaAdmin;
  final bool sedangRefresh;
  final VoidCallback onMuatUlang;
  final VoidCallback onBukaSemuaLaporan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final ponsel = MediaQuery.sizeOf(context).width < 680;

    final tombolRefresh = IconButton(
      key: const ValueKey('dashboard-admin-muat-ulang'),
      tooltip: 'Muat ulang',
      onPressed: sedangRefresh ? null : onMuatUlang,
      visualDensity: VisualDensity.compact,
      icon: sedangRefresh
          ? SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: skema.primary,
              ),
            )
          : Icon(Icons.refresh, size: 20, color: skema.onSurfaceVariant),
    );

    final tombolSemua = TextButton(
      key: const ValueKey('dashboard-admin-buka-semua'),
      onPressed: onBukaSemuaLaporan,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 36),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: skema.primary,
        textStyle: tema.textTheme.labelLarge?.copyWith(fontSize: 13),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Text('Semua Laporan'),
          Icon(Icons.chevron_right, size: 17),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, batas) {
          if (batas.maxWidth >= 680) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Dashboard Admin',
                          style: tema.textTheme.headlineMedium,
                        ),
                      ),
                      Text(
                        'Halo, $namaAdmin',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                tombolRefresh,
                tombolSemua,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Dashboard Admin',
                        style: ponsel
                            ? tema.textTheme.headlineSmall
                            : tema.textTheme.headlineMedium,
                      ),
                    ),
                  ),
                  tombolRefresh,
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      'Halo, $namaAdmin',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall,
                    ),
                  ),
                  tombolSemua,
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KartuFokusUtamaAdmin extends StatelessWidget {
  const _KartuFokusUtamaAdmin({
    required this.jumlahBaru,
    required this.jumlahBalasan,
    required this.gagalBaru,
    required this.gagalBalasan,
    required this.fokusAktif,
    required this.onPilihFokus,
  });

  final int jumlahBaru;
  final int jumlahBalasan;
  final bool gagalBaru;
  final bool gagalBalasan;
  final FokusDashboardAdmin fokusAktif;
  final ValueChanged<FokusDashboardAdmin> onPilihFokus;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, batas) {
        final duaKolom = batas.maxWidth >= 320;
        final kartuBaru = _KartuMetrikFokus(
          key: const ValueKey('kartu-fokus-laporan-baru'),
          judul: 'Laporan Baru',
          angka: jumlahBaru,
          gagalMemuat: gagalBaru,
          keterangan: gagalBaru
              ? 'Gagal memuat antrean'
              : jumlahBaru > 0
              ? 'Menunggu verifikasi'
              : 'Tidak ada antrean',
          icon: Icons.inbox_outlined,
          aksenJingga: false,
          terpilih: fokusAktif == FokusDashboardAdmin.laporanBaru,
          onTap: () => onPilihFokus(FokusDashboardAdmin.laporanBaru),
        );
        final kartuBalasan = _KartuMetrikFokus(
          key: const ValueKey('kartu-fokus-balasan-klarifikasi'),
          judul: 'Balasan Klarifikasi',
          angka: jumlahBalasan,
          gagalMemuat: gagalBalasan,
          keterangan: gagalBalasan
              ? 'Gagal memuat balasan'
              : jumlahBalasan > 0
              ? 'Perlu ditinjau ulang'
              : 'Belum ada balasan',
          icon: Icons.mark_chat_unread_outlined,
          aksenJingga: true,
          terpilih: fokusAktif == FokusDashboardAdmin.balasanKlarifikasi,
          onTap: () => onPilihFokus(FokusDashboardAdmin.balasanKlarifikasi),
        );

        if (!duaKolom) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [kartuBaru, kartuBalasan],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: kartuBaru),
            const SizedBox(width: 12),
            Expanded(child: kartuBalasan),
          ],
        );
      },
    );
  }
}

class _PitaRingkasanMetaAdmin extends StatelessWidget {
  const _PitaRingkasanMetaAdmin({
    required this.meta,
    required this.onBukaSemuaLaporan,
  });

  final MetaDaftarLaporanAdminApi meta;
  final VoidCallback onBukaSemuaLaporan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final bagian = <String>[
      if (meta.total != null) 'Total ${meta.total} laporan',
      if (meta.jumlahBaru != null) 'Baru ${meta.jumlahBaru}',
      if (meta.jumlahDiterima != null) 'Diterima ${meta.jumlahDiterima}',
      if (meta.jumlahDijadwalkan != null && meta.jumlahDijadwalkan! > 0)
        'Dijadwalkan ${meta.jumlahDijadwalkan}',
      if (meta.jumlahSedangDitangani != null)
        'Sedang ditangani ${meta.jumlahSedangDitangani}',
      if (meta.jumlahSelesai != null) 'Selesai ${meta.jumlahSelesai}',
      if (meta.fotoAfterPerluVerifikasi != null &&
          meta.fotoAfterPerluVerifikasi! > 0)
        'Foto After ${meta.fotoAfterPerluVerifikasi}',
    ];
    if (bagian.isEmpty) return const SizedBox.shrink();

    return InkWell(
      key: const ValueKey('ringkasan-meta-admin'),
      borderRadius: BorderRadius.circular(12),
      onTap: onBukaSemuaLaporan,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: skema.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: skema.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              Icon(
                Icons.bar_chart_rounded,
                size: 16,
                color: skema.primary,
              ),
              Expanded(
                child: Text(
                  bagian.join(' · '),
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: skema.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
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

class _KartuMetrikFokus extends StatelessWidget {
  const _KartuMetrikFokus({
    super.key,
    required this.judul,
    required this.angka,
    this.gagalMemuat = false,
    required this.keterangan,
    required this.icon,
    required this.aksenJingga,
    required this.terpilih,
    required this.onTap,
  });

  final String judul;
  final int angka;
  final bool gagalMemuat;
  final String keterangan;
  final IconData icon;
  final bool aksenJingga;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final sorot = !gagalMemuat && angka > 0;

    final warnaAksen = aksenJingga
        ? (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks)
        : skema.primary;
    final latarIkon = aksenJingga && sorot
        ? (gelap ? const Color(0xFF522A12) : AppTheme.jinggaLembut)
        : sorot
        ? skema.primaryContainer
        : skema.surfaceContainerLow;
    final warnaIkon = sorot
        ? warnaAksen
        : skema.onSurfaceVariant.withValues(alpha: 0.65);

    // Bedakan penekanan visual secara tegas antara antrean berisi (>0) dan kosong (0).
    final warnaKartu = terpilih
        ? (aksenJingga
              ? (gelap ? const Color(0xFF34221B) : const Color(0xFFFFEFE4))
              : (gelap ? const Color(0xFF1C2E52) : const Color(0xFFEAF1FF)))
        : sorot
        ? (aksenJingga
              ? (gelap ? const Color(0xFF271B17) : const Color(0xFFFFF8F3))
              : (gelap ? const Color(0xFF172540) : const Color(0xFFF4F8FF)))
        : skema.surfaceContainerLowest;

    final warnaBorder = terpilih
        ? warnaAksen
        : sorot
        ? warnaAksen.withValues(alpha: gelap ? 0.55 : 0.38)
        : skema.outlineVariant.withValues(alpha: gelap ? 0.55 : 0.70);

    return Card(
      color: warnaKartu,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: warnaBorder,
          width: terpilih ? 1.8 : (sorot ? 1.25 : 1),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 8,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: latarIkon,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 17, color: warnaIkon),
                  ),
                  Text(
                    gagalMemuat ? '—' : '$angka',
                    style: (sorot
                            ? tema.textTheme.headlineSmall
                            : tema.textTheme.titleLarge)
                        ?.copyWith(
                          color: gagalMemuat
                              ? skema.error
                              : sorot
                              ? warnaAksen
                              : skema.onSurfaceVariant.withValues(alpha: 0.65),
                          fontWeight: sorot ? FontWeight.w800 : FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  const Spacer(),
                  if (terpilih)
                    Icon(Icons.filter_alt, size: 15, color: warnaAksen),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontSize: 13.5,
                      fontWeight: sorot ? FontWeight.w700 : FontWeight.w600,
                      color: sorot ? skema.onSurface : skema.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    keterangan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: sorot
                          ? skema.onSurfaceVariant
                          : skema.onSurfaceVariant.withValues(alpha: 0.78),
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

class _KepalaBagianAntrean extends StatelessWidget {
  const _KepalaBagianAntrean({
    super.key,
    required this.judul,
    required this.jumlah,
    required this.aksenJingga,
    this.onResetFokus,
  });

  final String judul;
  final int jumlah;
  final bool aksenJingga;
  final VoidCallback? onResetFokus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final latarBadge = aksenJingga && jumlah > 0
        ? (gelap ? const Color(0xFF4D2912) : AppTheme.jinggaLembut)
        : (jumlah > 0 ? skema.primaryContainer : skema.surfaceContainerHigh);
    final teksBadge = aksenJingga && jumlah > 0
        ? (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks)
        : (jumlah > 0 ? skema.primary : skema.onSurfaceVariant);

    return Row(
      children: [
        Flexible(
          child: Text(judul, style: tema.textTheme.titleLarge),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(
            color: latarBadge,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$jumlah',
            style: tema.textTheme.labelMedium?.copyWith(
              color: teksBadge,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const Spacer(),
        if (onResetFokus != null)
          TextButton(
            key: const ValueKey('reset-fokus-dashboard'),
            onPressed: onResetFokus,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            ),
            child: const Text('Tampilkan semua'),
          ),
      ],
    );
  }
}

class _DaftarBarisLaporanAdmin extends StatelessWidget {
  const _DaftarBarisLaporanAdmin({
    required this.daftar,
    required this.adalahBalasan,
    required this.modeApi,
    required this.onTinjau,
    this.onJadwalkanLokal,
  });

  final List<Map<String, Object?>> daftar;
  final bool adalahBalasan;
  final bool modeApi;
  final void Function(int idLaporan, {String? kodeLaporan}) onTinjau;
  final void Function(Map<String, Object?> item)? onJadwalkanLokal;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final item in daftar)
          _BarisLaporanDashboardAdmin(
            item: item,
            adalahBalasan: adalahBalasan,
            modeApi: modeApi,
            onTinjau: onTinjau,
            onJadwalkanLokal: onJadwalkanLokal,
          ),
      ],
    );
  }
}

class _BarisLaporanDashboardAdmin extends StatelessWidget {
  const _BarisLaporanDashboardAdmin({
    required this.item,
    required this.adalahBalasan,
    required this.modeApi,
    required this.onTinjau,
    this.onJadwalkanLokal,
  });

  final Map<String, Object?> item;
  final bool adalahBalasan;
  final bool modeApi;
  final void Function(int idLaporan, {String? kodeLaporan}) onTinjau;
  final void Function(Map<String, Object?> item)? onJadwalkanLokal;

  String _teksBersih(Object? nilai, {String cadangan = ''}) {
    final s = nilai?.toString().trim() ?? '';
    return s.isEmpty ? cadangan : s;
  }

  String _formatWaktu(Object? isoMentah) {
    final mentah = _teksBersih(isoMentah);
    final dt = DateTime.tryParse(mentah);
    if (dt == null) return '-';
    return waktuWibWarga(dt);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    final idLaporan = item['id_laporan'] as int? ?? 0;
    final kode = _teksBersih(item['kode_laporan'], cadangan: '#$idLaporan');
    final jenis = _teksBersih(
      item['nama_kategori'],
      cadangan: 'Laporan Sampah',
    );
    final kecamatan = _teksBersih(item['kecamatan'], cadangan: 'Bandung');
    final patokan = _teksBersih(item['deskripsi_lokasi']);
    final lokasi = patokan.isEmpty ? kecamatan : '$kecamatan · $patokan';
    final statusMentah = _teksBersih(
      item['status_penanganan'],
      cadangan: StatusPenanganan.baru.nilaiDatabase,
    );
    final balasanMasuk = _teksBersih(item['klarifikasi_masuk_at_utc']);
    final waktuTampil = adalahBalasan && balasanMasuk.isNotEmpty
        ? 'Balasan ${_formatWaktu(balasanMasuk)}'
        : _formatWaktu(item['dibuat_at_utc']);
    final labelStatus = adalahBalasan ? 'Klarifikasi masuk' : statusMentah;

    final latarStrip = adalahBalasan
        ? (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaBara)
        : skema.primary;

    final isiUtama = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 5,
      children: [
        // Baris 1: Jenis (utama) di kiri + Status sejajar di kanan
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
        // Baris 3: Waktu + Kode laporan (sekunder)
        Wrap(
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
                    waktuTampil,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      color: skema.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            Container(
              key: ValueKey('kode-sekunder-$kode'),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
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
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final tombolTinjau = FilledButton.icon(
      key: ValueKey('tombol-tinjau-$kode'),
      onPressed: () => onTinjau(idLaporan, kodeLaporan: kode),
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: const Icon(Icons.arrow_forward, size: 16),
      label: const Text('Tinjau Laporan'),
    );

    final tombolJadwalkan = !modeApi && onJadwalkanLokal != null
        ? OutlinedButton.icon(
            onPressed: () => onJadwalkanLokal!(item),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: const Text('Jadwalkan'),
          )
        : null;

    return Card(
      key: ValueKey('baris-dashboard-$kode'),
      child: InkWell(
        onTap: () => onTinjau(idLaporan, kodeLaporan: kode),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: latarStrip, width: 4)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: LayoutBuilder(
              builder: (context, batas) {
                if (batas.maxWidth >= 520) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    spacing: 14,
                    children: [
                      Expanded(child: isiUtama),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 6,
                        children: [
                          tombolTinjau,
                          ?tombolJadwalkan,
                        ],
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    isiUtama,
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        tombolTinjau,
                        ?tombolJadwalkan,
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _KeadaanKosongRingkas extends StatelessWidget {
  const _KeadaanKosongRingkas({
    super.key,
    required this.icon,
    required this.pesan,
  });

  final IconData icon;
  final String pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Card(
      color: skema.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: skema.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: skema.onSurfaceVariant),
            ),
            Expanded(
              child: Text(
                pesan,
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
}

class _PitaGalatParsial extends StatelessWidget {
  const _PitaGalatParsial({
    super.key,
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 18,
                  color: skema.onErrorContainer,
                ),
                Flexible(
                  child: Text(
                    pesan,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: onCobaLagi,
              style: TextButton.styleFrom(
                foregroundColor: skema.onErrorContainer,
                minimumSize: const Size(44, 36),
              ),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelGalatDashboardAdmin extends StatelessWidget {
  const _PanelGalatDashboardAdmin({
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
      key: const ValueKey('dashboard-admin-galat'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: skema.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.error_outline,
              size: 22,
              color: skema.onErrorContainer,
            ),
          ),
          Text(
            'Antrean laporan belum dapat dimuat',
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

class _KerangkaMemuatDashboardAdmin extends StatelessWidget {
  const _KerangkaMemuatDashboardAdmin();

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final balok = skema.surfaceContainerHigh;

    Widget placeholderKotak({double? lebar, required double tinggi}) => Container(
      width: lebar,
      height: tinggi,
      decoration: BoxDecoration(
        color: balok,
        borderRadius: BorderRadius.circular(8),
      ),
    );

    return Column(
      key: const ValueKey('dashboard-admin-memuat'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: const LinearProgressIndicator(semanticsLabel: 'Memuat laporan'),
        ),
        Row(
          children: [
            Expanded(
              child: PanelGlow(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    placeholderKotak(lebar: 36, tinggi: 36),
                    placeholderKotak(lebar: 48, tinggi: 28),
                    placeholderKotak(lebar: 120, tinggi: 14),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PanelGlow(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    placeholderKotak(lebar: 36, tinggi: 36),
                    placeholderKotak(lebar: 48, tinggi: 28),
                    placeholderKotak(lebar: 130, tinggi: 14),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (var i = 0; i < 2; i++)
          PanelGlow(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                placeholderKotak(lebar: 180, tinggi: 16),
                placeholderKotak(lebar: double.infinity, tinggi: 14),
                placeholderKotak(lebar: 140, tinggi: 12),
              ],
            ),
          ),
      ],
    );
  }
}
