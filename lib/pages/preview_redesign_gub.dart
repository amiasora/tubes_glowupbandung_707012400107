import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/theme_cubit.dart';
import '../models/ketersediaan_petugas.dart';
import '../theme/app_theme.dart';
import '../widgets/logo_glow.dart';

/// Preview interaktif Tahap 1 (Revisi) redesign Glow Up Bandung (`/preview-redesign`).
/// Terisolasi penuh di memori lokal: tidak mengubah kontrak API, database,
/// ataupun halaman produksi.
class PreviewRedesignGubPage extends StatefulWidget {
  const PreviewRedesignGubPage({super.key, this.layarAwal = 0});

  final int layarAwal;

  @override
  State<PreviewRedesignGubPage> createState() => _PreviewRedesignGubPageState();
}

enum _LayarPreview {
  berandaWarga('1. Beranda Warga', 'Warga', Icons.home_outlined),
  berandaPetugas('2. Beranda Petugas', 'Petugas', Icons.local_shipping_outlined),
  ketersediaanSaya('3. Ketersediaan Saya', 'Petugas', Icons.event_available_outlined),
  buatJadwalAdmin('4. Buat Jadwal Admin', 'Admin', Icons.calendar_month_outlined);

  const _LayarPreview(this.label, this.peran, this.ikon);
  final String label;
  final String peran;
  final IconData ikon;
}

/// Model kandidat petugas bersama untuk menghubungkan Layar 3 (Ketersediaan Saya)
/// dengan Layar 4 (Buat Jadwal Admin) secara real-time di preview lokal.
class _ProfilKandidatPreview {
  _ProfilKandidatPreview({
    required this.id,
    required this.nama,
    required this.kodePegawai,
    required this.peran, // 'driver' | 'petugas_angkut'
    required Map<HariKetersediaan, Set<int>> polaMingguan,
    this.jadwalBentrok = const <HariKetersediaan, ({Set<int> jam, String info})>{},
  }) : polaMingguan = {
         for (final h in HariKetersediaan.values)
           h: Set<int>.of(polaMingguan[h] ?? const <int>{}),
       };

  final int id;
  final String nama;
  final String kodePegawai;
  final String peran;
  final Map<HariKetersediaan, Set<int>> polaMingguan;
  String statusPendukung = 'pola_mingguan';
  String catatanPendukung = '';
  final Map<HariKetersediaan, ({Set<int> jam, String info})> jadwalBentrok;

  bool get adalahDriver => peran == 'driver';

  String get labelPeran => adalahDriver ? 'Driver' : 'Petugas Angkut';

  ({
    _StatusKandidatPreview status,
    String alasan,
    String ringkasanHari,
  }) evaluasi(HariKetersediaan hari, int jamMulai, int jamSelesai) {
    final polaHari = polaMingguan[hari] ?? const <int>{};
    final ringkas = _ringkasRentangJam(polaHari);
    final labelMulai = SlotKetersediaan.formatJamTampil(jamMulai);
    final labelSelesai = SlotKetersediaan.formatJamTampil(jamSelesai);
    final butuh = [for (var j = jamMulai; j < jamSelesai; j++) j];

    if (statusPendukung == 'cuti' || statusPendukung == 'tidak_tersedia') {
      final labelSt = statusPendukung == 'cuti' ? 'Cuti' : 'Tidak tersedia';
      final catatan = catatanPendukung.trim();
      return (
        status: _StatusKandidatPreview.tidakTersedia,
        alasan: catatan.isEmpty
            ? 'Sedang berstatus $labelSt (pengecualian sementara).'
            : 'Berstatus $labelSt: $catatan',
        ringkasanHari: 'Pola ${hari.nama}: $ringkas · Status: $labelSt',
      );
    }

    final bentrokHari = jadwalBentrok[hari];
    if (bentrokHari != null && butuh.any(bentrokHari.jam.contains)) {
      return (
        status: _StatusKandidatPreview.bentrok,
        alasan: bentrokHari.info,
        ringkasanHari: 'Pola ${hari.nama}: $ringkas WIB',
      );
    }

    if (polaHari.isEmpty) {
      return (
        status: _StatusKandidatPreview.jamKurang,
        alasan: 'Tidak menjadwalkan jam tersedia pada hari ${hari.nama}.',
        ringkasanHari: 'Pola ${hari.nama}: Libur',
      );
    }

    final kurang = butuh.where((j) => !polaHari.contains(j)).toList();
    if (kurang.isNotEmpty) {
      final urutPola = polaHari.toList()..sort();
      final awalPola = urutPola.first;
      final akhirPola = urutPola.last + 1;
      final String alasanKonkret;
      if (jamMulai < awalPola && jamSelesai <= akhirPola) {
        alasanKonkret =
            'Baru tersedia mulai ${SlotKetersediaan.formatJamTampil(awalPola)} WIB, sementara jadwal dimulai $labelMulai WIB.';
      } else if (jamMulai >= awalPola && jamSelesai > akhirPola) {
        alasanKonkret =
            'Tersedia sampai ${SlotKetersediaan.formatJamTampil(akhirPola)} WIB, sementara jadwal berakhir $labelSelesai WIB.';
      } else {
        final slotKurang = kurang.map(SlotKetersediaan.labelRentang).join(', ');
        alasanKonkret =
            'Pola ${hari.nama} ($ringkas WIB) belum mencakup slot $slotKurang WIB.';
      }
      return (
        status: _StatusKandidatPreview.jamKurang,
        alasan: alasanKonkret,
        ringkasanHari: 'Pola ${hari.nama}: $ringkas WIB',
      );
    }

    return (
      status: _StatusKandidatPreview.tersedia,
      alasan: 'Mencakup penuh $labelMulai–$labelSelesai WIB dan bebas bentrok.',
      ringkasanHari: 'Pola ${hari.nama}: $ringkas WIB',
    );
  }
}

enum _StatusKandidatPreview { tersedia, jamKurang, bentrok, tidakTersedia }

String _ringkasRentangJam(Set<int> jamSet) {
  if (jamSet.isEmpty) return 'Libur';
  final urut = jamSet.toList()..sort();
  final rentang = <String>[];
  var awal = urut.first;
  var sebelum = urut.first;
  for (var i = 1; i < urut.length; i++) {
    if (urut[i] == sebelum + 1) {
      sebelum = urut[i];
    } else {
      rentang.add(
        '${SlotKetersediaan.formatJamTampil(awal)}–${SlotKetersediaan.formatJamTampil(sebelum + 1)}',
      );
      awal = urut[i];
      sebelum = urut[i];
    }
  }
  rentang.add(
    '${SlotKetersediaan.formatJamTampil(awal)}–${SlotKetersediaan.formatJamTampil(sebelum + 1)}',
  );
  return rentang.join(', ');
}

class _PreviewRedesignGubPageState extends State<PreviewRedesignGubPage> {
  late _LayarPreview _layarAktif = _LayarPreview
      .values[widget.layarAwal.clamp(0, _LayarPreview.values.length - 1)];

  // State bersama kandidat untuk menghubungkan Layar 3 <-> Layar 4 secara langsung.
  late final List<_ProfilKandidatPreview> _kandidatBersama = [
    _ProfilKandidatPreview(
      id: 1,
      nama: 'Raka Pratama',
      kodePegawai: 'PTG-014',
      peran: 'driver',
      polaMingguan: {
        HariKetersediaan.senin: {8, 9, 10, 11, 13, 14, 15},
        HariKetersediaan.selasa: {7, 8, 9, 10, 11},
        HariKetersediaan.rabu: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.kamis: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.jumat: {8, 9, 10, 11, 13, 14},
        HariKetersediaan.sabtu: {8, 9, 10, 11},
        HariKetersediaan.minggu: <int>{},
      },
    ),
    _ProfilKandidatPreview(
      id: 2,
      nama: 'Agus Salim',
      kodePegawai: 'PTG-018',
      peran: 'driver',
      polaMingguan: {
        HariKetersediaan.senin: {13, 14, 15, 16, 17},
        HariKetersediaan.selasa: {13, 14, 15, 16, 17},
        HariKetersediaan.rabu: {13, 14, 15, 16, 17},
        HariKetersediaan.kamis: {13, 14, 15, 16, 17},
        HariKetersediaan.jumat: {13, 14, 15, 16, 17},
        HariKetersediaan.sabtu: {8, 9, 10, 11},
        HariKetersediaan.minggu: <int>{},
      },
    ),
    _ProfilKandidatPreview(
      id: 3,
      nama: 'Dedi Kurniawan',
      kodePegawai: 'PTG-019',
      peran: 'driver',
      polaMingguan: {
        HariKetersediaan.senin: {8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.selasa: {8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.rabu: {8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.kamis: {8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.jumat: {8, 9, 10, 11, 12},
        HariKetersediaan.sabtu: <int>{},
        HariKetersediaan.minggu: <int>{},
      },
      jadwalBentrok: {
        HariKetersediaan.kamis: (
          jam: {13, 14},
          info: 'Bentrok dengan Jadwal #14 (GUB-000016 · 13.00–15.00 WIB).',
        ),
      },
    ),
    _ProfilKandidatPreview(
      id: 4,
      nama: 'Budi Santoso',
      kodePegawai: 'PTG-021',
      peran: 'petugas_angkut',
      polaMingguan: {
        HariKetersediaan.senin: {7, 8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.selasa: {7, 8, 9, 10, 11, 12},
        HariKetersediaan.rabu: {12, 13, 14, 15, 16},
        HariKetersediaan.kamis: {7, 8, 9, 10, 11, 12, 13, 14},
        HariKetersediaan.jumat: {7, 8, 9, 10, 11},
        HariKetersediaan.sabtu: <int>{},
        HariKetersediaan.minggu: {8, 9, 10, 11},
      },
    ),
    _ProfilKandidatPreview(
      id: 5,
      nama: 'Fajar Nugroho',
      kodePegawai: 'PTG-022',
      peran: 'petugas_angkut',
      polaMingguan: {
        HariKetersediaan.senin: {8, 9, 10, 11, 12, 13, 14, 15, 16},
        HariKetersediaan.selasa: {8, 9, 10, 11, 12, 13, 14, 15, 16},
        HariKetersediaan.rabu: {8, 9, 10, 11, 12, 13, 14, 15, 16},
        HariKetersediaan.kamis: {8, 9, 10, 11, 12, 13, 14, 15, 16},
        HariKetersediaan.jumat: {8, 9, 10, 11, 12, 13, 14, 15, 16},
        HariKetersediaan.sabtu: {8, 9, 10, 11},
        HariKetersediaan.minggu: <int>{},
      },
    ),
    _ProfilKandidatPreview(
      id: 6,
      nama: 'Hendra Wijaya',
      kodePegawai: 'PTG-025',
      peran: 'petugas_angkut',
      polaMingguan: {
        HariKetersediaan.senin: {7, 8, 9, 10, 11},
        HariKetersediaan.selasa: {7, 8, 9, 10, 11},
        HariKetersediaan.rabu: {7, 8, 9, 10, 11},
        HariKetersediaan.kamis: {7, 8, 9, 10, 11},
        HariKetersediaan.jumat: {7, 8, 9, 10, 11},
        HariKetersediaan.sabtu: <int>{},
        HariKetersediaan.minggu: <int>{},
      },
    ),
    _ProfilKandidatPreview(
      id: 7,
      nama: 'Taufik Hidayat',
      kodePegawai: 'PTG-027',
      peran: 'petugas_angkut',
      polaMingguan: {
        HariKetersediaan.senin: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.selasa: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.rabu: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.kamis: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.jumat: {8, 9, 10, 11, 12, 13, 14, 15},
        HariKetersediaan.sabtu: <int>{},
        HariKetersediaan.minggu: <int>{},
      },
      jadwalBentrok: {
        HariKetersediaan.kamis: (
          jam: {9, 10},
          info: 'Bentrok dengan Jadwal #11 (GUB-000014 · 09.00–11.00 WIB).',
        ),
      },
    ),
  ];

  // Sub-tab khusus Petugas (Beranda Tugas vs Menu Jadwal lengkap)
  bool _petugasBukaMenuJadwal = false;
  int _versiKetersediaan = 0;

  void _pindahLayar(_LayarPreview target, {bool bukaMenuJadwal = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _layarAktif = target;
      if (target == _LayarPreview.berandaPetugas) {
        _petugasBukaMenuJadwal = bukaMenuJadwal;
      }
    });
  }

  void _toggleTema() {
    try {
      final cubit = context.read<ThemeCubit>();
      final sedangGelap = Theme.of(context).brightness == Brightness.dark;
      cubit.ubahModeGelap(!sedangGelap);
    } catch (_) {}
  }

  void _tampilPesan(String pesan) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(pesan)));
  }

  void _simpanKetersediaanKandidat({
    required int kandidatId,
    required Map<HariKetersediaan, Set<int>> polaBaru,
    required String statusPendukungBaru,
    required String catatanBaru,
  }) {
    final target = _kandidatBersama.firstWhere((e) => e.id == kandidatId);
    setState(() {
      for (final h in HariKetersediaan.values) {
        target.polaMingguan[h] = Set<int>.of(polaBaru[h] ?? const <int>{});
      }
      target.statusPendukung = statusPendukungBaru;
      target.catatanPendukung = catatanBaru;
      _versiKetersediaan++;
    });
    _tampilPesan(
      'Pola ${target.nama} (${target.labelPeran}) disimpan dan langsung memengaruhi kandidat di Layar 4 (Buat Jadwal Admin).',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final lebar = MediaQuery.sizeOf(context).width;
    final desktop = lebar >= 1020;
    final gelap = tema.brightness == Brightness.dark;

    final raka = _kandidatBersama.firstWhere((e) => e.id == 1);
    final budi = _kandidatBersama.firstWhere((e) => e.id == 4);

    final kontenLayar = switch (_layarAktif) {
      _LayarPreview.berandaWarga => _PreviewBerandaWarga(
        desktop: desktop,
        onPesan: _tampilPesan,
      ),
      _LayarPreview.berandaPetugas => _PreviewBerandaPetugas(
        desktop: desktop,
        profilPetugas: raka,
        tampilMenuJadwal: _petugasBukaMenuJadwal,
        onUbahSubTampilan: (jadwal) =>
            setState(() => _petugasBukaMenuJadwal = jadwal),
        onBukaKetersediaan: () => _pindahLayar(_LayarPreview.ketersediaanSaya),
        onPesan: _tampilPesan,
      ),
      _LayarPreview.ketersediaanSaya => _PreviewKetersediaanSaya(
        desktop: desktop,
        profilDriver: raka,
        profilAngkut: budi,
        onSimpan: _simpanKetersediaanKandidat,
        onLanjutCekAdmin: () => _pindahLayar(_LayarPreview.buatJadwalAdmin),
      ),
      _LayarPreview.buatJadwalAdmin => _PreviewBuatJadwalAdmin(
        desktop: desktop,
        kandidat: _kandidatBersama,
        versiKetersediaan: _versiKetersediaan,
        onPesan: _tampilPesan,
      ),
    };

    return Scaffold(
      backgroundColor: tema.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BarSwitcherPreview(
              layarAktif: _layarAktif,
              gelap: gelap,
              desktop: desktop,
              onPilih: (l) => _pindahLayar(l),
              onToggleTema: _toggleTema,
            ),
            Expanded(
              child: desktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SidebarPreviewPeran(
                          layarAktif: _layarAktif,
                          petugasBukaJadwal: _petugasBukaMenuJadwal,
                          onPilihLayar: _pindahLayar,
                          onPesan: _tampilPesan,
                        ),
                        Expanded(child: kontenLayar),
                      ],
                    )
                  : kontenLayar,
            ),
            if (!desktop)
              _NavigasiBawahPreview(
                layarAktif: _layarAktif,
                petugasBukaJadwal: _petugasBukaMenuJadwal,
                onPilihLayar: _pindahLayar,
                onPesan: _tampilPesan,
              ),
          ],
        ),
      ),
    );
  }
}

class _BarSwitcherPreview extends StatelessWidget {
  const _BarSwitcherPreview({
    required this.layarAktif,
    required this.gelap,
    required this.desktop,
    required this.onPilih,
    required this.onToggleTema,
  });

  final _LayarPreview layarAktif;
  final bool gelap;
  final bool desktop;
  final ValueChanged<_LayarPreview> onPilih;
  final VoidCallback onToggleTema;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: gelap ? const Color(0xFF0A1224) : AppTheme.biruDalam,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 18 : 12,
              vertical: 6,
            ),
            child: Row(
              spacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.jinggaBara.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppTheme.jinggaBara.withValues(alpha: 0.65),
                    ),
                  ),
                  child: const Text(
                    'PREVIEW',
                    style: TextStyle(
                      color: Color(0xFFFFD6BF),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                if (desktop)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: 6,
                        children: [
                          for (final item in _LayarPreview.values)
                            _TombolTabPreview(
                              item: item,
                              aktif: item == layarAktif,
                              onTap: () => onPilih(item),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  const Expanded(
                    child: Text(
                      'Redesign GUB',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                IconButton(
                  key: const ValueKey('preview-toggle-tema'),
                  tooltip: gelap ? 'Mode terang' : 'Mode gelap',
                  onPressed: onToggleTema,
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                  ),
                  icon: Icon(
                    gelap ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    size: 17,
                  ),
                ),
              ],
            ),
          ),
          if (!desktop)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                children: [
                  for (final item in _LayarPreview.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _TombolTabPreview(
                        item: item,
                        aktif: item == layarAktif,
                        onTap: () => onPilih(item),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TombolTabPreview extends StatelessWidget {
  const _TombolTabPreview({
    required this.item,
    required this.aktif,
    required this.onTap,
  });

  final _LayarPreview item;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: ValueKey('tab-preview-${item.name}'),
      color: aktif ? Colors.white : Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Icon(
                item.ikon,
                size: 14,
                color: aktif ? AppTheme.biruKobalt : Colors.white,
              ),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: aktif ? AppTheme.biruDalam : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarPreviewPeran extends StatelessWidget {
  const _SidebarPreviewPeran({
    required this.layarAktif,
    required this.petugasBukaJadwal,
    required this.onPilihLayar,
    required this.onPesan,
  });

  final _LayarPreview layarAktif;
  final bool petugasBukaJadwal;
  final void Function(_LayarPreview, {bool bukaMenuJadwal}) onPilihLayar;
  final ValueChanged<String> onPesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    final menu = switch (layarAktif) {
      _LayarPreview.berandaWarga => [
        ('Beranda', Icons.home_rounded, true, () {}),
        ('Buat Laporan', Icons.add_a_photo_outlined, false, () => onPesan('Membuka alur Buat Laporan (3 foto + pin lokasi).')),
        ('Riwayat', Icons.receipt_long_outlined, false, () => onPesan('Membuka daftar Riwayat Laporan Warga.')),
        ('Notifikasi (2)', Icons.notifications_outlined, false, () => onPesan('Membuka Notifikasi Warga (2 belum dibaca).')),
      ],
      _LayarPreview.berandaPetugas || _LayarPreview.ketersediaanSaya => [
        (
          'Beranda',
          Icons.home_outlined,
          layarAktif == _LayarPreview.berandaPetugas && !petugasBukaJadwal,
          () => onPilihLayar(_LayarPreview.berandaPetugas, bukaMenuJadwal: false),
        ),
        (
          'Jadwal (4)',
          Icons.calendar_month_outlined,
          layarAktif == _LayarPreview.berandaPetugas && petugasBukaJadwal,
          () => onPilihLayar(_LayarPreview.berandaPetugas, bukaMenuJadwal: true),
        ),
        (
          'Ketersediaan Saya',
          Icons.event_available_outlined,
          layarAktif == _LayarPreview.ketersediaanSaya,
          () => onPilihLayar(_LayarPreview.ketersediaanSaya),
        ),
      ],
      _LayarPreview.buatJadwalAdmin => [
        ('Dashboard Admin', Icons.space_dashboard_outlined, false, () => onPesan('Membuka Dashboard Admin.')),
        ('Laporan Masuk', Icons.inbox_outlined, false, () => onPesan('Membuka antrean Laporan Masuk.')),
        ('Buat Jadwal', Icons.calendar_month_rounded, true, () {}),
        ('Daftar Jadwal', Icons.fact_check_outlined, false, () => onPesan('Membuka kalender Jadwal Admin.')),
      ],
    };

    return SizedBox(
      width: 236,
      child: Material(
        color: skema.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: skema.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: MerekGlow(ukuranLogo: 34, subjudul: 'Kota Bandung'),
              ),
              Divider(height: 1, color: skema.outlineVariant),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text(
                  'PORTAL ${layarAktif.peran.toUpperCase()}',
                  style: tema.textTheme.labelSmall?.copyWith(
                    color: skema.onSurfaceVariant,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (final (label, ikon, aktif, aksi) in menu)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Material(
                          color: aktif ? skema.primaryContainer : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: aksi,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                spacing: 10,
                                children: [
                                  Icon(
                                    ikon,
                                    size: 19,
                                    color: aktif
                                        ? skema.primary
                                        : skema.onSurfaceVariant,
                                  ),
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: tema.textTheme.labelLarge?.copyWith(
                                        color: aktif
                                            ? skema.onPrimaryContainer
                                            : skema.onSurface,
                                        fontWeight: aktif
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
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
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Preview lokal · perubahan pola di Layar 3 langsung terhubung ke Layar 4.',
                  style: tema.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigasiBawahPreview extends StatelessWidget {
  const _NavigasiBawahPreview({
    required this.layarAktif,
    required this.petugasBukaJadwal,
    required this.onPilihLayar,
    required this.onPesan,
  });

  final _LayarPreview layarAktif;
  final bool petugasBukaJadwal;
  final void Function(_LayarPreview, {bool bukaMenuJadwal}) onPilihLayar;
  final ValueChanged<String> onPesan;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final (destinations, selected, onTap) = switch (layarAktif) {
      _LayarPreview.berandaWarga => (
        const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: 'Lapor',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Badge(
              label: Text('2'),
              child: Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Icon(Icons.notifications),
            label: 'Notifikasi',
          ),
        ],
        0,
        (int i) {
          if (i == 1) onPesan('Aksi cepat: buka form Buat Laporan.');
          if (i == 2) onPesan('Membuka halaman Riwayat Laporan.');
          if (i == 3) onPesan('Membuka halaman Notifikasi (2 belum dibaca).');
        },
      ),
      _LayarPreview.berandaPetugas || _LayarPreview.ketersediaanSaya => (
        const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Jadwal',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_available_outlined),
            selectedIcon: Icon(Icons.event_available),
            label: 'Tersedia',
          ),
        ],
        layarAktif == _LayarPreview.ketersediaanSaya
            ? 2
            : (petugasBukaJadwal ? 1 : 0),
        (int i) {
          if (i == 0) {
            onPilihLayar(_LayarPreview.berandaPetugas, bukaMenuJadwal: false);
          } else if (i == 1) {
            onPilihLayar(_LayarPreview.berandaPetugas, bukaMenuJadwal: true);
          } else {
            onPilihLayar(_LayarPreview.ketersediaanSaya);
          }
        },
      ),
      _LayarPreview.buatJadwalAdmin => (
        const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            selectedIcon: Icon(Icons.inbox),
            label: 'Laporan',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Jadwal',
          ),
        ],
        2,
        (int i) {
          if (i == 0) onPesan('Membuka Dashboard Admin.');
          if (i == 1) onPesan('Membuka antrean Laporan Masuk.');
        },
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.surface,
        border: Border(top: BorderSide(color: skema.outlineVariant)),
      ),
      child: NavigationBar(
        height: 60,
        selectedIndex: selected,
        onDestinationSelected: onTap,
        destinations: destinations,
      ),
    );
  }
}

// ============================================================================
// 1. BERANDA WARGA — Aksi "Buat Laporan" paling cepat terlihat, area biru
//    ringkas, 3 pintasan utuh di 360px, ruang luas untuk perkembangan laporan,
//    dan 1 aksi "Balas Klarifikasi" yang jelas (tanpa duplikasi kartu).
// ============================================================================

class _ItemLaporanWarga {
  const _ItemLaporanWarga({
    required this.kode,
    required this.kategori,
    required this.lokasi,
    required this.waktu,
    required this.status,
    required this.grupFilter,
    required this.ringkas,
  });

  final String kode;
  final String kategori;
  final String lokasi;
  final String waktu;
  final String status;
  final String grupFilter; // berjalan | selesai
  final String ringkas;
}

class _PreviewBerandaWarga extends StatefulWidget {
  const _PreviewBerandaWarga({
    required this.desktop,
    required this.onPesan,
  });

  final bool desktop;
  final ValueChanged<String> onPesan;

  @override
  State<_PreviewBerandaWarga> createState() => _PreviewBerandaWargaState();
}

class _PreviewBerandaWargaState extends State<_PreviewBerandaWarga> {
  String _filter = 'semua';

  static const _laporanLain = <_ItemLaporanWarga>[
    _ItemLaporanWarga(
      kode: 'GUB-000016',
      kategori: 'Tumpukan Sampah Liar',
      lokasi: 'Jl. Cicendo No. 19, Cicendo',
      waktu: '29 Des · 14.10 WIB',
      status: 'Dijadwalkan',
      grupFilter: 'berjalan',
      ringkas: 'Dijadwalkan Kamis, 31 Des · 09.00–11.00 WIB.',
    ),
    _ItemLaporanWarga(
      kode: 'GUB-000015',
      kategori: 'Tumpukan Sampah Liar',
      lokasi: 'Jl. Riau No. 102, Bandung Wetan',
      waktu: '27 Des · 09.25 WIB',
      status: 'Selesai',
      grupFilter: 'selesai',
      ringkas: 'Foto after Disetujui Admin.',
    ),
    _ItemLaporanWarga(
      kode: 'GUB-000012',
      kategori: 'TPS Penuh / Meluber',
      lokasi: 'Jl. Cihampelas No. 88, Coblong',
      waktu: '24 Des · 11.05 WIB',
      status: 'Selesai',
      grupFilter: 'selesai',
      ringkas: 'Foto after VALID.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final terlihat = _filter == 'semua'
        ? _laporanLain
        : _laporanLain.where((e) => e.grupFilter == _filter).toList();

    // Strip atas biru RINGKAS + tombol Buat Laporan langsung terlihat paling atas
    final blokAksiUtama = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: gelap
                  ? const [Color(0xFF0E2366), Color(0xFF091642)]
                  : const [AppTheme.biruKobalt, AppTheme.biruDalam],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Halo, Annisa · Kota Bandung',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFFDCE8FF),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '5 laporan',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                // CTA Utama "Buat Laporan" — paling cepat terlihat
                Material(
                  key: const ValueKey('preview-warga-cta-buat-laporan'),
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => widget.onPesan(
                      'Membuka form Buat Laporan (3 foto + pin lokasi).',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        spacing: 10,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppTheme.biruKobalt,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.add_a_photo_rounded,
                              color: Colors.white,
                              size: 20,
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
                            color: AppTheme.biruKobalt,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // 3 pintasan cepat ala Gojek quick dock (ikon di atas teks -> 100% utuh di 360px!)
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: _PintasanWargaTile(
                key: const ValueKey('warga-quick-riwayat'),
                ikon: Icons.receipt_long_outlined,
                label: 'Riwayat',
                badge: '5',
                onTap: () => widget.onPesan('Membuka halaman Riwayat Laporan.'),
              ),
            ),
            Expanded(
              child: _PintasanWargaTile(
                key: const ValueKey('warga-quick-notifikasi'),
                ikon: Icons.notifications_outlined,
                label: 'Notifikasi',
                badge: '2',
                aksenHangat: true,
                onTap: () => widget.onPesan('Membuka Notifikasi (2 belum dibaca).'),
              ),
            ),
            Expanded(
              child: _PintasanWargaTile(
                key: const ValueKey('warga-quick-klarifikasi'),
                ikon: Icons.edit_note_rounded,
                label: 'Klarifikasi',
                badge: '1',
                aksenHangat: true,
                onTap: () => widget.onPesan(
                  'Membuka permintaan klarifikasi pada GUB-000017.',
                ),
              ),
            ),
          ],
        ),
      ],
    );

    // Satu kartu perhatian klarifikasi yang jelas — hanya 1 aksi "Balas Klarifikasi"
    final kartuKlarifikasi = Card(
      color: gelap ? const Color(0xFF3A2012) : AppTheme.jinggaLembut,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.jinggaBara.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                const Icon(
                  Icons.priority_high_rounded,
                  color: AppTheme.jinggaBara,
                  size: 18,
                ),
                Expanded(
                  child: Text(
                    'Permintaan Klarifikasi · GUB-000017',
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: gelap ? const Color(0xFFFFD6BF) : AppTheme.jinggaTeks,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Jl. Dipatiukur No. 64, Coblong — Admin meminta foto sudut lebar & patokan akses truk.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: gelap ? const Color(0xFFFFE5D6) : const Color(0xFF6E2705),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const ValueKey('warga-balas-klarifikasi'),
                onPressed: () => widget.onPesan(
                  'Membuka edit klarifikasi langsung pada Detail GUB-000017.',
                ),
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

    // Ruang utama untuk perkembangan laporan terakhir
    final kartuPerkembangan = Card(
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
                Text(
                  'Perkembangan Laporan Terakhir',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                _PillStatus(
                  teks: 'Sedang ditangani',
                  warnaLatar: gelap ? const Color(0xFF1D356F) : AppTheme.biruMuda,
                  warnaTeks: gelap ? const Color(0xFFBBD2FF) : AppTheme.biruKobalt,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  'Tumpukan Sampah Liar',
                  style: tema.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Jl. Braga No. 48, Sumur Bandung · Depan gerbang taman',
                  style: tema.textTheme.bodySmall,
                ),
              ],
            ),
            const _StepperProgresWarga(tahapAktif: 2),
            DecoratedBox(
              decoration: BoxDecoration(
                color: skema.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(Icons.local_shipping_outlined, size: 17, color: skema.primary),
                    Expanded(
                      child: Text(
                        'Tim Raka Pratama sedang menangani di lokasi (11.00–13.00 WIB).',
                        style: tema.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'GUB-000018 · Hari ini 08.15 WIB',
                    style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onPesan('Membuka Detail GUB-000018.'),
                  child: const Text('Lihat Detail →'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Daftar laporan lainnya (tidak mengulang GUB-000018 dan GUB-000017 di atas)
    final daftarLainnya = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Laporan Lainnya',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: () => widget.onPesan('Membuka semua Riwayat Laporan.'),
              child: const Text('Lihat Semua'),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('warga-filter-semua'),
                label: Text('Semua (${_laporanLain.length})'),
                selected: _filter == 'semua',
                onSelected: (_) => setState(() => _filter = 'semua'),
              ),
              ChoiceChip(
                key: const ValueKey('warga-filter-berjalan'),
                label: const Text('Berjalan (1)'),
                selected: _filter == 'berjalan',
                onSelected: (_) => setState(() => _filter = 'berjalan'),
              ),
              ChoiceChip(
                key: const ValueKey('warga-filter-selesai'),
                label: const Text('Selesai (2)'),
                selected: _filter == 'selesai',
                onSelected: (_) => setState(() => _filter = 'selesai'),
              ),
            ],
          ),
        ),
        for (final item in terlihat)
          Card(
            child: InkWell(
              onTap: () => widget.onPesan('Membuka Detail ${item.kode}.'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          item.kategori,
                          style: tema.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        _PillStatus(
                          teks: item.status,
                          warnaLatar: item.grupFilter == 'selesai'
                              ? (gelap ? const Color(0xFF17362A) : const Color(0xFFE4F6EC))
                              : (gelap ? const Color(0xFF1D356F) : AppTheme.biruMuda),
                          warnaTeks: item.grupFilter == 'selesai'
                              ? (gelap ? const Color(0xFF8CE0B5) : const Color(0xFF0E684B))
                              : (gelap ? const Color(0xFFBBD2FF) : AppTheme.biruKobalt),
                        ),
                      ],
                    ),
                    Text(item.lokasi, style: tema.textTheme.bodyMedium),
                    Text(item.ringkas, style: tema.textTheme.bodySmall),
                    Text(
                      '${item.kode} · ${item.waktu}',
                      style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(widget.desktop ? 22 : 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: widget.desktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 18,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: [blokAksiUtama, kartuKlarifikasi],
                      ),
                    ),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 16,
                        children: [kartuPerkembangan, daftarLainnya],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    blokAksiUtama,
                    kartuPerkembangan,
                    kartuKlarifikasi,
                    daftarLainnya,
                  ],
                ),
        ),
      ),
    );
  }
}

class _PintasanWargaTile extends StatelessWidget {
  const _PintasanWargaTile({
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

class _StepperProgresWarga extends StatelessWidget {
  const _StepperProgresWarga({required this.tahapAktif});
  final int tahapAktif;

  static const _label = ['Diterima', 'Dijadwalkan', 'Ditangani', 'Selesai'];

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < _label.length; i++)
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
                            : (i <= tahapAktif
                                  ? skema.primary
                                  : skema.outlineVariant),
                      ),
                    ),
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < tahapAktif
                            ? skema.primary
                            : i == tahapAktif
                            ? AppTheme.jinggaBara
                            : skema.surfaceContainerHigh,
                      ),
                      child: Icon(
                        i < tahapAktif
                            ? Icons.check
                            : i == tahapAktif
                            ? Icons.local_shipping
                            : Icons.circle,
                        size: i == tahapAktif ? 12 : 10,
                        color: i <= tahapAktif ? Colors.white : skema.outline,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == _label.length - 1
                            ? Colors.transparent
                            : (i < tahapAktif
                                  ? skema.primary
                                  : skema.outlineVariant),
                      ),
                    ),
                  ],
                ),
                Text(
                  _label[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i == tahapAktif
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: i == tahapAktif
                        ? skema.onSurface
                        : skema.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// 2. BERANDA PETUGAS — Fokus utama langsung "Tugas Berikutnya" di bagian atas,
//    profil & ketersediaan ringkas 1 baris, 1 tombol dominan sesuai tahap,
//    daftar lengkap & riwayat di menu Jadwal.
// ============================================================================

class _PreviewBerandaPetugas extends StatefulWidget {
  const _PreviewBerandaPetugas({
    required this.desktop,
    required this.profilPetugas,
    required this.tampilMenuJadwal,
    required this.onUbahSubTampilan,
    required this.onBukaKetersediaan,
    required this.onPesan,
  });

  final bool desktop;
  final _ProfilKandidatPreview profilPetugas;
  final bool tampilMenuJadwal;
  final ValueChanged<bool> onUbahSubTampilan;
  final VoidCallback onBukaKetersediaan;
  final ValueChanged<String> onPesan;

  @override
  State<_PreviewBerandaPetugas> createState() => _PreviewBerandaPetugasState();
}

class _PreviewBerandaPetugasState extends State<_PreviewBerandaPetugas> {
  // 0: Dijadwalkan -> 1: Sedang ditangani -> 2: Menunggu tinjauan Admin
  int _tahapAktif = 0;
  String _filterJadwal = 'semua';

  String get _statusTahap => switch (_tahapAktif) {
    0 => 'Dijadwalkan',
    1 => 'Sedang ditangani',
    _ => 'Menunggu tinjauan Admin',
  };

  String get _labelTombolUtama => switch (_tahapAktif) {
    0 => 'Mulai Penanganan',
    1 => 'Ambil & Kirim Foto After',
    _ => 'Lihat Bukti Terkirim',
  };

  IconData get _ikonTombolUtama => switch (_tahapAktif) {
    0 => Icons.play_arrow_rounded,
    1 => Icons.photo_camera_rounded,
    _ => Icons.verified_outlined,
  };

  void _jalankanTahap() {
    if (_tahapAktif == 0) {
      setState(() => _tahapAktif = 1);
      widget.onPesan(
        'Status berubah menjadi Sedang ditangani. Aksi berikutnya: Ambil & Kirim Foto After.',
      );
    } else if (_tahapAktif == 1) {
      setState(() => _tahapAktif = 2);
      widget.onPesan(
        'Bukti Foto After terkirim (simulasi). Menunggu tinjauan Admin.',
      );
    } else {
      widget.onPesan('Menampilkan bukti Foto After yang sudah dikirim.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    final polaRabu = _ringkasRentangJam(
      widget.profilPetugas.polaMingguan[HariKetersediaan.rabu] ?? const <int>{},
    );
    final statusTersediaRingkas =
        widget.profilPetugas.statusPendukung == 'pola_mingguan'
        ? 'Tersedia · $polaRabu'
        : (widget.profilPetugas.statusPendukung == 'cuti'
              ? 'Cuti'
              : 'Tidak tersedia');

    // Strip profil & status ketersediaan yang RINGKAS (tanpa blok biru tinggi)
    final barProfilRingkas = Card(
      color: skema.surface,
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.profilPetugas.nama,
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${widget.profilPetugas.labelPeran} · ${widget.profilPetugas.kodePegawai}',
                      style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: widget.onBukaKetersediaan,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: widget.profilPetugas.statusPendukung == 'pola_mingguan'
                      ? (gelap ? const Color(0xFF17362A) : const Color(0xFFE4F6EC))
                      : (gelap ? const Color(0xFF4B2410) : AppTheme.jinggaLembut),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Icon(
                      widget.profilPetugas.statusPendukung == 'pola_mingguan'
                          ? Icons.check_circle
                          : Icons.pause_circle,
                      size: 14,
                      color: widget.profilPetugas.statusPendukung == 'pola_mingguan'
                          ? (gelap
                                ? const Color(0xFF8CE0B5)
                                : const Color(0xFF0E684B))
                          : AppTheme.jinggaBara,
                    ),
                    Flexible(
                      child: Text(
                        '$statusTersediaRingkas · Ubah',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color:
                              widget.profilPetugas.statusPendukung ==
                                  'pola_mingguan'
                              ? (gelap
                                    ? const Color(0xFF8CE0B5)
                                    : const Color(0xFF0E684B))
                              : (gelap
                                    ? const Color(0xFFFFB48A)
                                    : AppTheme.jinggaTeks),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.tampilMenuJadwal) {
      return _buildMenuJadwalLengkap(context, barProfilRingkas);
    }

    // Fokus Utama Beranda Petugas: TUGAS BERIKUTNYA langsung di bagian atas
    final kartuTugasBerikutnya = Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: _tahapAktif == 1
              ? AppTheme.jinggaBara
              : skema.primary.withValues(alpha: 0.45),
          width: 1.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                _PillStatus(
                  teks: 'TUGAS BERIKUTNYA',
                  warnaLatar: gelap ? const Color(0xFF1D356F) : AppTheme.biruMuda,
                  warnaTeks: gelap ? const Color(0xFFBBD2FF) : AppTheme.biruKobalt,
                ),
                _PillStatus(
                  teks: _statusTahap,
                  warnaLatar: _tahapAktif == 0
                      ? (gelap ? const Color(0xFF1D356F) : AppTheme.biruMuda)
                      : (gelap ? const Color(0xFF4B2410) : AppTheme.jinggaLembut),
                  warnaTeks: _tahapAktif == 0
                      ? (gelap ? const Color(0xFFBBD2FF) : AppTheme.biruKobalt)
                      : (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks),
                ),
              ],
            ),
            // Jam sangat menonjol
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 8,
              children: [
                Icon(Icons.schedule_rounded, size: 22, color: skema.primary),
                Expanded(
                  child: Text(
                    'Hari ini · 11.00–13.00 WIB',
                    style: tema.textTheme.headlineSmall?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            // Alamat & patokan jelas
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
                        const Icon(
                          Icons.location_on_rounded,
                          size: 20,
                          color: AppTheme.biruKobalt,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 3,
                            children: [
                              Text(
                                'Jl. Braga No. 48, Kel. Braga, Sumur Bandung',
                                style: tema.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Patokan: Depan gerbang taman sudut simpang',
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
                        _PillStatus(
                          teks: 'Driver · Koordinator',
                          warnaLatar: skema.surface,
                          warnaTeks: skema.primary,
                          pakaiGaris: true,
                        ),
                        _PillStatus(
                          teks: 'Tim: Raka & Budi (2)',
                          warnaLatar: skema.surface,
                          warnaTeks: skema.onSurfaceVariant,
                          pakaiGaris: true,
                        ),
                        _PillStatus(
                          teks: 'Jadwal #12 · GUB-000018',
                          warnaLatar: skema.surface,
                          warnaTeks: skema.onSurfaceVariant,
                          pakaiGaris: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // SATU tombol dominan sesuai tahap penanganan
            FilledButton.icon(
              key: const ValueKey('preview-petugas-aksi-tahap'),
              onPressed: _jalankanTahap,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: _tahapAktif == 1
                    ? AppTheme.jinggaBara
                    : AppTheme.biruKobalt,
                foregroundColor: Colors.white,
              ),
              icon: Icon(_ikonTombolUtama),
              label: Text(_labelTombolUtama),
            ),
            // Tautan pendukung ringan (tidak bersaing dengan tombol utama)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => widget.onPesan(
                        'Membuka rute peta ke Jl. Braga No. 48.',
                      ),
                      icon: const Icon(Icons.map_outlined, size: 17),
                      label: const Text('Buka Peta'),
                    ),
                    TextButton.icon(
                      onPressed: () => widget.onPesan(
                        'Membuka Detail Jadwal #12 (foto awal & daftar tim).',
                      ),
                      icon: const Icon(Icons.info_outline, size: 17),
                      label: const Text('Detail'),
                    ),
                  ],
                ),
                if (_tahapAktif > 0)
                  TextButton.icon(
                    onPressed: () => setState(() => _tahapAktif = 0),
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reset tahap'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    // Akses ringkas ke menu Jadwal (daftar lengkap & riwayat ada di menu Jadwal)
    final tautanMenuJadwal = Card(
      color: skema.surfaceContainerLow,
      child: InkWell(
        key: const ValueKey('petugas-buka-menu-jadwal'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => widget.onUbahSubTampilan(true),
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
                      '2 jadwal mendatang (Kamis, 31 Des) · 1 penugasan selesai',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                'Buka Jadwal',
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

    return SingleChildScrollView(
      padding: EdgeInsets.all(widget.desktop ? 22 : 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: widget.desktop
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    barProfilRingkas,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 16,
                      children: [
                        Expanded(flex: 7, child: kartuTugasBerikutnya),
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              tautanMenuJadwal,
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 8,
                                    children: [
                                      Text(
                                        'Ringkasan Pekan Ini',
                                        style: tema.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      _BarisInfoRingkas(
                                        label: 'Aktif hari ini',
                                        nilai: '1 tugas (11.00 WIB)',
                                      ),
                                      _BarisInfoRingkas(
                                        label: 'Jadwal besok',
                                        nilai: '2 tugas (09.00 & 13.00)',
                                      ),
                                      _BarisInfoRingkas(
                                        label: 'Selesai pekan ini',
                                        nilai: '1 tugas (Disetujui Admin)',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    barProfilRingkas,
                    kartuTugasBerikutnya,
                    tautanMenuJadwal,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildMenuJadwalLengkap(
    BuildContext context,
    Widget barProfilRingkas,
  ) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final semua = [
      (
        'Jadwal #12',
        'GUB-000018',
        'Hari ini · 11.00–13.00 WIB',
        'Jl. Braga No. 48, Sumur Bandung',
        'Driver · Koordinator',
        _statusTahap,
        'aktif',
      ),
      (
        'Jadwal #13',
        'GUB-000019',
        'Kamis, 31 Des · 09.00–11.00 WIB',
        'Jl. Ir. H. Djuanda No. 112, Coblong',
        'Driver · Koordinator',
        'Dijadwalkan',
        'aktif',
      ),
      (
        'Jadwal #11',
        'GUB-000016',
        'Kamis, 31 Des · 13.00–15.00 WIB',
        'Jl. Cicendo No. 19, Cicendo',
        'Driver · Anggota',
        'Dijadwalkan',
        'aktif',
      ),
      (
        'Jadwal #10',
        'GUB-000003',
        'Rabu, 30 Des · 04.25 WIB',
        'Jl. Braga, Sumur Bandung',
        'Driver · Koordinator',
        'Selesai · Disetujui Admin',
        'selesai',
      ),
    ];

    final terlihat = _filterJadwal == 'semua'
        ? semua
        : semua.where((e) => e.$7 == _filterJadwal).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(widget.desktop ? 22 : 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              barProfilRingkas,
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Jadwal & Riwayat Penugasan',
                      style: tema.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => widget.onUbahSubTampilan(false),
                    icon: const Icon(Icons.arrow_back, size: 17),
                    label: const Text('Ke Beranda'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('Semua (${semua.length})'),
                    selected: _filterJadwal == 'semua',
                    onSelected: (_) => setState(() => _filterJadwal = 'semua'),
                  ),
                  ChoiceChip(
                    label: const Text('Aktif (3)'),
                    selected: _filterJadwal == 'aktif',
                    onSelected: (_) => setState(() => _filterJadwal = 'aktif'),
                  ),
                  ChoiceChip(
                    label: const Text('Selesai (1)'),
                    selected: _filterJadwal == 'selesai',
                    onSelected: (_) =>
                        setState(() => _filterJadwal = 'selesai'),
                  ),
                ],
              ),
              for (final item in terlihat)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              item.$3,
                              style: tema.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _PillStatus(
                              teks: item.$6,
                              warnaLatar: item.$7 == 'selesai'
                                  ? (gelap
                                        ? const Color(0xFF17362A)
                                        : const Color(0xFFE4F6EC))
                                  : (gelap
                                        ? const Color(0xFF1D356F)
                                        : AppTheme.biruMuda),
                              warnaTeks: item.$7 == 'selesai'
                                  ? (gelap
                                        ? const Color(0xFF8CE0B5)
                                        : const Color(0xFF0E684B))
                                  : (gelap
                                        ? const Color(0xFFBBD2FF)
                                        : AppTheme.biruKobalt),
                            ),
                          ],
                        ),
                        Text(item.$4, style: tema.textTheme.bodyMedium),
                        Text(
                          '${item.$1} · ${item.$2} · ${item.$5}',
                          style: tema.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: skema.onSurfaceVariant,
                          ),
                        ),
                      ],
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

class _BarisInfoRingkas extends StatelessWidget {
  const _BarisInfoRingkas({required this.label, required this.nilai});
  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(child: Text(label, style: tema.textTheme.bodySmall)),
        Flexible(
          child: Text(
            nilai,
            textAlign: TextAlign.right,
            style: tema.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: tema.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 3. KETERSEDIAAN SAYA — Senin–Minggu kelihatan semua tanpa terpotong di HP &
//    desktop (ringkasan jam per hari -> ketuk hari untuk membuka editor slot),
//    preset Pagi/Siang, Cuti & Tidak tersedia di bagian pendukung, serta
//    sinkron langsung dengan Layar 4 saat Simpan ditekan.
// ============================================================================

class _PreviewKetersediaanSaya extends StatefulWidget {
  const _PreviewKetersediaanSaya({
    required this.desktop,
    required this.profilDriver,
    required this.profilAngkut,
    required this.onSimpan,
    required this.onLanjutCekAdmin,
  });

  final bool desktop;
  final _ProfilKandidatPreview profilDriver;
  final _ProfilKandidatPreview profilAngkut;
  final void Function({
    required int kandidatId,
    required Map<HariKetersediaan, Set<int>> polaBaru,
    required String statusPendukungBaru,
    required String catatanBaru,
  }) onSimpan;
  final VoidCallback onLanjutCekAdmin;

  @override
  State<_PreviewKetersediaanSaya> createState() =>
      _PreviewKetersediaanSayaState();
}

class _PreviewKetersediaanSayaState extends State<_PreviewKetersediaanSaya> {
  bool _pilihDriver = true;
  HariKetersediaan _hariDipilih = HariKetersediaan.kamis;
  late Map<HariKetersediaan, Set<int>> _draftPola;
  late String _draftStatusPendukung;
  final TextEditingController _catatanCtrl = TextEditingController();
  bool _adaPerubahan = false;

  _ProfilKandidatPreview get _profilAktif =>
      _pilihDriver ? widget.profilDriver : widget.profilAngkut;

  @override
  void initState() {
    super.initState();
    _muatDraftDariProfil();
  }

  void _muatDraftDariProfil() {
    final p = _profilAktif;
    _draftPola = {
      for (final h in HariKetersediaan.values)
        h: Set<int>.of(p.polaMingguan[h] ?? const <int>{}),
    };
    _draftStatusPendukung = p.statusPendukung;
    _catatanCtrl.text = p.catatanPendukung;
    _adaPerubahan = false;
  }

  @override
  void dispose() {
    _catatanCtrl.dispose();
    super.dispose();
  }

  void _gantiPeranPreview(bool jadiDriver) {
    if (_pilihDriver == jadiDriver) return;
    setState(() {
      _pilihDriver = jadiDriver;
      _muatDraftDariProfil();
    });
  }

  void _toggleJam(int jam) {
    setState(() {
      final set = _draftPola[_hariDipilih]!;
      if (!set.remove(jam)) set.add(jam);
      _adaPerubahan = true;
    });
  }

  void _terapkanPreset(Set<int> jam) {
    setState(() {
      _draftPola[_hariDipilih] = Set<int>.of(jam);
      _adaPerubahan = true;
    });
  }

  void _simpan() {
    widget.onSimpan(
      kandidatId: _profilAktif.id,
      polaBaru: _draftPola,
      statusPendukungBaru: _draftStatusPendukung,
      catatanBaru: _catatanCtrl.text.trim(),
    );
    setState(() => _adaPerubahan = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final slotHari = _draftPola[_hariDipilih]!;
    final totalJam = _draftPola.values.fold<int>(0, (s, e) => s + e.length);
    final totalHari = _draftPola.values.where((e) => e.isNotEmpty).length;

    // Header ringkas tanpa blok biru tinggi
    final headerRingkas = Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      'Ketersediaan Saya',
                      style: tema.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${_profilAktif.nama} · ${_profilAktif.labelPeran} · $totalHari hari aktif ($totalJam jam/minggu)',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
                _PillStatus(
                  teks: switch (_draftStatusPendukung) {
                    'cuti' => 'Cuti',
                    'tidak_tersedia' => 'Tidak tersedia',
                    _ => 'Pola Aktif',
                  },
                  warnaLatar: _draftStatusPendukung == 'pola_mingguan'
                      ? (gelap ? const Color(0xFF17362A) : const Color(0xFFE4F6EC))
                      : (gelap ? const Color(0xFF4B2410) : AppTheme.jinggaLembut),
                  warnaTeks: _draftStatusPendukung == 'pola_mingguan'
                      ? (gelap ? const Color(0xFF8CE0B5) : const Color(0xFF0E684B))
                      : (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks),
                ),
              ],
            ),
            // Switch peran khusus preview + catatan aturan aplikasi asli
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  key: const ValueKey('ketersediaan-peran-driver'),
                  label: const Text('Driver · Raka'),
                  selected: _pilihDriver,
                  onSelected: (_) => _gantiPeranPreview(true),
                ),
                ChoiceChip(
                  key: const ValueKey('ketersediaan-peran-angkut'),
                  label: const Text('Petugas Angkut · Budi'),
                  selected: !_pilihDriver,
                  onSelected: (_) => _gantiPeranPreview(false),
                ),
                Text(
                  'Preview saja — di aplikasi, tiap akun hanya mengatur miliknya sendiri.',
                  style: tema.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Panel daftar 7 hari Senin–Minggu (SEMUA terlihat sekaligus sebagai ringkasan
    // jam per hari, dan ketuk hari untuk membuka editor slot!)
    final daftarTujuhHari = Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pola Mingguan (Senin–Minggu)',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  'Ketuk hari untuk ubah jam',
                  style: tema.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: skema.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            for (final hari in HariKetersediaan.values)
              _BarisHariKetersediaan(
                key: ValueKey('hari-ketersediaan-${hari.name}'),
                hari: hari,
                ringkasanJam: _ringkasRentangJam(_draftPola[hari]!),
                jumlahJam: _draftPola[hari]!.length,
                dipilih: hari == _hariDipilih,
                onTap: () => setState(() => _hariDipilih = hari),
              ),
          ],
        ),
      ),
    );

    // Panel editor slot jam untuk hari yang sedang dipilih
    final panelEditorSlot = Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: skema.primary.withValues(alpha: 0.45)),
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
              runSpacing: 4,
              children: [
                Text(
                  'Atur Jam · ${_hariDipilih.nama}',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  slotHari.isEmpty
                      ? 'Libur'
                      : '${_ringkasRentangJam(slotHari)} WIB (${slotHari.length} jam)',
                  style: tema.textTheme.labelLarge?.copyWith(
                    color: skema.primary,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  key: const ValueKey('preset-pagi'),
                  label: const Text('Pagi 08–12'),
                  onPressed: () => _terapkanPreset({8, 9, 10, 11}),
                ),
                ActionChip(
                  key: const ValueKey('preset-siang'),
                  label: const Text('Siang 12–17'),
                  onPressed: () => _terapkanPreset({12, 13, 14, 15, 16}),
                ),
                ActionChip(
                  key: const ValueKey('preset-penuh'),
                  label: const Text('Penuh 08–16'),
                  onPressed: () =>
                      _terapkanPreset({8, 9, 10, 11, 12, 13, 14, 15}),
                ),
                ActionChip(
                  key: const ValueKey('preset-libur'),
                  label: const Text('Liburkan'),
                  onPressed: () => _terapkanPreset(<int>{}),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final jam in SlotKetersediaan.daftarJamOperasional)
                  _ChipJamSlot(
                    key: ValueKey('slot-jam-$jam'),
                    jam: jam,
                    dipilih: slotHari.contains(jam),
                    onTap: () => _toggleJam(jam),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    // Pengaturan pendukung (Cuti & Tidak tersedia) — bukan pengganti pola mingguan
    final panelPendukung = Card(
      color: skema.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 6,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 17,
                  color: _draftStatusPendukung == 'pola_mingguan'
                      ? skema.onSurfaceVariant
                      : AppTheme.jinggaBara,
                ),
                Expanded(
                  child: Text(
                    'Pengaturan Pendukung (Cuti / Tidak Tersedia)',
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Gunakan hanya jika Anda berhalangan di luar pola mingguan. Jadwal yang sudah ada tetap berjalan.',
              style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Ikuti Pola Mingguan'),
                  selected: _draftStatusPendukung == 'pola_mingguan',
                  onSelected: (_) => setState(() {
                    _draftStatusPendukung = 'pola_mingguan';
                    _adaPerubahan = true;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Cuti'),
                  selected: _draftStatusPendukung == 'cuti',
                  onSelected: (_) => setState(() {
                    _draftStatusPendukung = 'cuti';
                    _adaPerubahan = true;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Tidak tersedia'),
                  selected: _draftStatusPendukung == 'tidak_tersedia',
                  onSelected: (_) => setState(() {
                    _draftStatusPendukung = 'tidak_tersedia';
                    _adaPerubahan = true;
                  }),
                ),
              ],
            ),
            if (_draftStatusPendukung != 'pola_mingguan')
              TextField(
                controller: _catatanCtrl,
                maxLines: 2,
                maxLength: 255,
                onChanged: (_) => setState(() => _adaPerubahan = true),
                decoration: const InputDecoration(
                  labelText: 'Catatan singkat (opsional)',
                  hintText: 'Contoh: Cuti tahunan s.d. 3 Januari',
                ),
              ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              widget.desktop ? 22 : 14,
              widget.desktop ? 18 : 12,
              widget.desktop ? 22 : 14,
              28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1060),
                child: widget.desktop
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: [
                          headerRingkas,
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 16,
                            children: [
                              Expanded(flex: 5, child: daftarTujuhHari),
                              Expanded(
                                flex: 6,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 14,
                                  children: [panelEditorSlot, panelPendukung],
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          headerRingkas,
                          daftarTujuhHari,
                          panelEditorSlot,
                          panelPendukung,
                        ],
                      ),
              ),
            ),
          ),
        ),
        // Sticky save bar (berada di luar scroll sehingga tidak menutupi konten)
        Material(
          color: skema.surface,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: skema.outlineVariant)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1060),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: Text(
                          _adaPerubahan
                              ? 'Perubahan ${_profilAktif.nama} belum disimpan ($totalJam jam/minggu).'
                              : '${_profilAktif.nama} · $totalHari hari aktif ($totalJam jam/minggu).',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: _adaPerubahan
                                ? (gelap
                                      ? const Color(0xFFFFB48A)
                                      : AppTheme.jinggaTeks)
                                : skema.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (widget.desktop)
                        OutlinedButton(
                          onPressed: widget.onLanjutCekAdmin,
                          child: const Text('Cek di Buat Jadwal →'),
                        ),
                      FilledButton.icon(
                        key: const ValueKey('preview-simpan-ketersediaan'),
                        onPressed: _simpan,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Simpan'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BarisHariKetersediaan extends StatelessWidget {
  const _BarisHariKetersediaan({
    super.key,
    required this.hari,
    required this.ringkasanJam,
    required this.jumlahJam,
    required this.dipilih,
    required this.onTap,
  });

  final HariKetersediaan hari;
  final String ringkasanJam;
  final int jumlahJam;
  final bool dipilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Material(
      color: dipilih ? skema.primaryContainer : skema.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(
          color: dipilih ? skema.primary : skema.outlineVariant,
          width: dipilih ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            spacing: 10,
            children: [
              SizedBox(
                width: 60,
                child: Text(
                  hari.nama,
                  style: tema.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: dipilih ? skema.onPrimaryContainer : skema.onSurface,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  jumlahJam == 0 ? 'Libur' : '$ringkasanJam WIB',
                  softWrap: true,
                  style: tema.textTheme.bodySmall?.copyWith(
                    height: 1.3,
                    fontWeight: jumlahJam == 0
                        ? FontWeight.w500
                        : FontWeight.w700,
                    color: dipilih
                        ? skema.onPrimaryContainer
                        : (jumlahJam == 0
                              ? skema.onSurfaceVariant
                              : skema.onSurface),
                  ),
                ),
              ),
              Text(
                jumlahJam == 0 ? '0 jam' : '$jumlahJam jam',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: dipilih ? skema.primary : skema.onSurfaceVariant,
                ),
              ),
              Icon(
                dipilih ? Icons.edit_rounded : Icons.chevron_right,
                size: 17,
                color: dipilih ? skema.primary : skema.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipJamSlot extends StatelessWidget {
  const _ChipJamSlot({
    super.key,
    required this.jam,
    required this.dipilih,
    required this.onTap,
  });

  final int jam;
  final bool dipilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return Material(
      color: dipilih ? skema.primaryContainer : skema.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: dipilih ? skema.primary : skema.outlineVariant,
          width: dipilih ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Icon(
                dipilih ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 14,
                color: dipilih ? skema.primary : skema.onSurfaceVariant,
              ),
              Text(
                SlotKetersediaan.labelRentang(jam),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: dipilih ? FontWeight.w800 : FontWeight.w600,
                  color: dipilih ? skema.onPrimaryContainer : skema.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 4. BUAT JADWAL ADMIN — Langkah 1 Tanggal & Jam WIB terasa nyata di puncak,
//    Langkah 2 kandidat Driver & Petugas Angkut dengan alasan konkret,
//    evaluasi ulang tim + peringatan SIAPA yang perlu diganti saat waktu diubah,
//    dan tombol Buat Jadwal tidak menutupi kandidat terakhir.
// ============================================================================

class _PreviewBuatJadwalAdmin extends StatefulWidget {
  const _PreviewBuatJadwalAdmin({
    required this.desktop,
    required this.kandidat,
    required this.versiKetersediaan,
    required this.onPesan,
  });

  final bool desktop;
  final List<_ProfilKandidatPreview> kandidat;
  final int versiKetersediaan;
  final ValueChanged<String> onPesan;

  @override
  State<_PreviewBuatJadwalAdmin> createState() =>
      _PreviewBuatJadwalAdminState();
}

class _PreviewBuatJadwalAdminState extends State<_PreviewBuatJadwalAdmin> {
  HariKetersediaan _hariDipilih = HariKetersediaan.kamis;
  String _labelTanggal = 'Kamis, 31 Des 2026';
  int _jamMulai = 9;
  int _jamSelesai = 11;
  String _filter = 'semua';

  // Tim terpilih — dipertahankan saat waktu berubah agar Admin langsung melihat
  // SIAPA anggota yang tidak lagi cocok dan perlu diganti!
  final Set<int> _anggotaTerpilih = <int>{1, 4}; // Raka (Driver) + Budi (Angkut)
  int? _koordinatorId = 4;

  static const _pilihanTanggal = [
    (HariKetersediaan.rabu, 'Rab, 30 Des', 'Rabu, 30 Des 2026'),
    (HariKetersediaan.kamis, 'Kam, 31 Des', 'Kamis, 31 Des 2026'),
    (HariKetersediaan.jumat, 'Jum, 1 Jan', 'Jumat, 1 Jan 2027'),
  ];

  void _ubahTanggal(HariKetersediaan hari, String labelLengkap) {
    setState(() {
      _hariDipilih = hari;
      _labelTanggal = labelLengkap;
    });
  }

  void _ubahJam(int mulai, int selesai) {
    setState(() {
      _jamMulai = mulai;
      _jamSelesai = selesai;
    });
  }

  void _toggleKandidat(_ProfilKandidatPreview k) {
    setState(() {
      if (!_anggotaTerpilih.remove(k.id)) {
        if (k.adalahDriver) {
          _anggotaTerpilih.removeWhere((id) {
            final item = widget.kandidat.firstWhere((e) => e.id == id);
            return item.adalahDriver;
          });
        }
        _anggotaTerpilih.add(k.id);
        _koordinatorId ??= k.id;
      } else if (_koordinatorId == k.id) {
        _koordinatorId = _anggotaTerpilih.isEmpty
            ? null
            : _anggotaTerpilih.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    final evalMap = {
      for (final k in widget.kandidat)
        k.id: k.evaluasi(_hariDipilih, _jamMulai, _jamSelesai),
    };

    // Evaluasi ulang tim yang sedang dipilih terhadap slot waktu aktif
    final anggotaPerluDiganti = [
      for (final id in _anggotaTerpilih)
        if (evalMap[id]!.status != _StatusKandidatPreview.tersedia)
          widget.kandidat.firstWhere((e) => e.id == id),
    ];
    final anggotaValid = [
      for (final id in _anggotaTerpilih)
        if (evalMap[id]!.status == _StatusKandidatPreview.tersedia)
          widget.kandidat.firstWhere((e) => e.id == id),
    ];

    final driverValid = anggotaValid.where((e) => e.adalahDriver).length;
    final angkutValid = anggotaValid.where((e) => !e.adalahDriver).length;
    final koorValid =
        _koordinatorId != null &&
        anggotaValid.any((e) => e.id == _koordinatorId);
    final timSiapSimpan =
        anggotaPerluDiganti.isEmpty &&
        driverValid == 1 &&
        angkutValid >= 1 &&
        koorValid;

    final jmlTersedia = evalMap.values
        .where((e) => e.status == _StatusKandidatPreview.tersedia)
        .length;
    final jmlKurang = evalMap.values
        .where(
          (e) =>
              e.status == _StatusKandidatPreview.jamKurang ||
              e.status == _StatusKandidatPreview.tidakTersedia,
        )
        .length;
    final jmlBentrok = evalMap.values
        .where((e) => e.status == _StatusKandidatPreview.bentrok)
        .length;

    bool lolosFilter(_ProfilKandidatPreview k) {
      final st = evalMap[k.id]!.status;
      return switch (_filter) {
        'tersedia' => st == _StatusKandidatPreview.tersedia,
        'jamKurang' =>
          st == _StatusKandidatPreview.jamKurang ||
              st == _StatusKandidatPreview.tidakTersedia,
        'bentrok' => st == _StatusKandidatPreview.bentrok,
        _ => true,
      };
    }

    final listDriver = widget.kandidat
        .where((k) => k.adalahDriver && lolosFilter(k))
        .toList();
    final listAngkut = widget.kandidat
        .where((k) => !k.adalahDriver && lolosFilter(k))
        .toList();

    final rentangWib =
        '${SlotKetersediaan.formatJamTampil(_jamMulai)}–${SlotKetersediaan.formatJamTampil(_jamSelesai)} WIB';

    // Strip ringkas target laporan (BUKAN blok biru besar)
    final headerTarget = Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          spacing: 10,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: skema.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.assignment_turned_in_outlined,
                color: skema.primary,
                size: 19,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    'Buat Jadwal · GUB-000019',
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Tumpukan Sampah Liar · Jl. Ir. H. Djuanda No. 112, Coblong',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            _PillStatus(
              teks: 'Diterima',
              warnaLatar: gelap ? const Color(0xFF1D356F) : AppTheme.biruMuda,
              warnaTeks: gelap ? const Color(0xFFBBD2FF) : AppTheme.biruKobalt,
            ),
          ],
        ),
      ),
    );

    // LANGKAH 1 — Pilih Tanggal & Jam WIB terlebih dahulu
    final kartuLangkah1 = Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: skema.primary.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                const _BadgeLangkah(nomor: '1'),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pilih Tanggal & Jam Penugasan (WIB)',
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Tentukan waktu dulu; ketersediaan & konflik tim otomatis dihitung ulang.',
                        style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Pilih hari/tanggal
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (hari, pendek, panjang) in _pilihanTanggal)
                  ChoiceChip(
                    key: ValueKey('jadwal-tgl-${hari.name}'),
                    label: Text(pendek),
                    selected: _hariDipilih == hari,
                    onSelected: (_) => _ubahTanggal(hari, panjang),
                  ),
              ],
            ),
            // Pilih Jam Mulai & Jam Selesai (dropdown nyata)
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('dropdown-jam-mulai'),
                    initialValue: _jamMulai,
                    decoration: const InputDecoration(
                      labelText: 'Jam Mulai (WIB)',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      for (var j = 7; j <= 16; j++)
                        DropdownMenuItem(
                          value: j,
                          child: Text(SlotKetersediaan.formatJamTampil(j)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      final selesaiBaru = _jamSelesai <= v ? v + 2 : _jamSelesai;
                      _ubahJam(v, selesaiBaru.clamp(v + 1, 19));
                    },
                  ),
                ),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('dropdown-jam-selesai'),
                    initialValue: _jamSelesai,
                    decoration: const InputDecoration(
                      labelText: 'Jam Selesai (WIB)',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      for (var j = _jamMulai + 1; j <= 19; j++)
                        DropdownMenuItem(
                          value: j,
                          child: Text(SlotKetersediaan.formatJamTampil(j)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) _ubahJam(_jamMulai, v);
                    },
                  ),
                ),
              ],
            ),
            // Preset cepat untuk memudahkan pengujian perubahan slot
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  key: const ValueKey('slot-09-11'),
                  label: const Text('09.00–11.00'),
                  onPressed: () => _ubahJam(9, 11),
                ),
                ActionChip(
                  key: const ValueKey('slot-11-13'),
                  label: const Text('11.00–13.00'),
                  onPressed: () => _ubahJam(11, 13),
                ),
                ActionChip(
                  key: const ValueKey('slot-13-15'),
                  label: const Text('13.00–15.00'),
                  onPressed: () => _ubahJam(13, 15),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Peringatan evaluasi ulang tim (muncul jika waktu diubah & ada anggota terpilih
    // yang tidak lagi tersedia pada slot baru)
    final peringatanGantiTim = anggotaPerluDiganti.isEmpty
        ? null
        : Card(
            key: const ValueKey('peringatan-ganti-tim'),
            color: gelap ? const Color(0xFF422112) : AppTheme.jinggaLembut,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppTheme.jinggaBara, width: 1.4),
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
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppTheme.jinggaBara,
                        size: 20,
                      ),
                      Expanded(
                        child: Text(
                          '${anggotaPerluDiganti.length} anggota terpilih perlu diganti untuk slot $rentangWib',
                          style: tema.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: gelap
                                ? const Color(0xFFFFD6BF)
                                : AppTheme.jinggaTeks,
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final p in anggotaPerluDiganti)
                    Text(
                      '• ${p.nama} (${p.labelPeran}) — ${evalMap[p.id]!.alasan}',
                      style: tema.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: gelap
                            ? const Color(0xFFFFE5D6)
                            : const Color(0xFF742704),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      key: const ValueKey('lepas-anggota-tidak-cocok'),
                      onPressed: () {
                        setState(() {
                          for (final p in anggotaPerluDiganti) {
                            _anggotaTerpilih.remove(p.id);
                            if (_koordinatorId == p.id) {
                              _koordinatorId = anggotaValid.isEmpty
                                  ? null
                                  : anggotaValid.first.id;
                            }
                          }
                        });
                      },
                      icon: const Icon(Icons.person_remove_outlined, size: 16),
                      label: const Text('Lepas yang tidak cocok'),
                    ),
                  ),
                ],
              ),
            ),
          );

    // LANGKAH 2 — Kandidat Driver & Petugas Angkut
    final kartuLangkah2 = Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                const _BadgeLangkah(nomor: '2'),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kandidat untuk $_labelTanggal · $rentangWib',
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Syarat: 1 Driver, min. 1 Petugas Angkut, dan 1 Koordinator dari tim terpilih.',
                        style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ?peringatanGantiTim,
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _PillSyaratTim(
                  label: 'Driver: $driverValid/1',
                  terpenuhi: driverValid == 1,
                ),
                _PillSyaratTim(
                  label: 'Petugas Angkut: $angkutValid (min 1)',
                  terpenuhi: angkutValid >= 1,
                ),
                _PillSyaratTim(
                  label: koorValid
                      ? 'Koordinator: ${widget.kandidat.firstWhere((e) => e.id == _koordinatorId).nama}'
                      : 'Koordinator: belum valid',
                  terpenuhi: koorValid,
                ),
              ],
            ),
            // Filter bergaya Shopee
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('Semua (${widget.kandidat.length})'),
                    selected: _filter == 'semua',
                    onSelected: (_) => setState(() => _filter = 'semua'),
                  ),
                  ChoiceChip(
                    label: Text('Tersedia ($jmlTersedia)'),
                    selected: _filter == 'tersedia',
                    onSelected: (_) => setState(() => _filter = 'tersedia'),
                  ),
                  ChoiceChip(
                    label: Text('Jam tidak mencakup ($jmlKurang)'),
                    selected: _filter == 'jamKurang',
                    onSelected: (_) => setState(() => _filter = 'jamKurang'),
                  ),
                  ChoiceChip(
                    label: Text('Bentrok ($jmlBentrok)'),
                    selected: _filter == 'bentrok',
                    onSelected: (_) => setState(() => _filter = 'bentrok'),
                  ),
                ],
              ),
            ),
            if (listDriver.isNotEmpty) ...[
              Text(
                'Kandidat Driver (pilih tepat 1)',
                style: tema.textTheme.titleSmall?.copyWith(
                  color: skema.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              for (final k in listDriver)
                _KartuKandidatAdmin(
                  kandidat: k,
                  eval: evalMap[k.id]!,
                  dipilih: _anggotaTerpilih.contains(k.id),
                  koordinator: _koordinatorId == k.id,
                  onToggle: () => _toggleKandidat(k),
                  onJadikanKoordinator: () =>
                      setState(() => _koordinatorId = k.id),
                ),
            ],
            if (listAngkut.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Kandidat Petugas Angkut (pilih minimal 1)',
                style: tema.textTheme.titleSmall?.copyWith(
                  color: skema.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              for (final k in listAngkut)
                _KartuKandidatAdmin(
                  kandidat: k,
                  eval: evalMap[k.id]!,
                  dipilih: _anggotaTerpilih.contains(k.id),
                  koordinator: _koordinatorId == k.id,
                  onToggle: () => _toggleKandidat(k),
                  onJadikanKoordinator: () =>
                      setState(() => _koordinatorId = k.id),
                ),
            ],
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              widget.desktop ? 22 : 14,
              widget.desktop ? 18 : 12,
              widget.desktop ? 22 : 14,
              32, // ruang aman ekstra agar kandidat terakhir tidak pernah terpotong
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: widget.desktop
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [headerTarget, kartuLangkah1],
                            ),
                          ),
                          Expanded(flex: 7, child: kartuLangkah2),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          headerTarget,
                          kartuLangkah1,
                          kartuLangkah2,
                        ],
                      ),
              ),
            ),
          ),
        ),
        // Sticky bar di LUAR Expanded -> tombol Buat Jadwal TIDAK menutupi kandidat terakhir
        Material(
          color: skema.surface,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: skema.outlineVariant)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: Text(
                          timSiapSimpan
                              ? '${anggotaValid.length} petugas siap · $rentangWib'
                              : anggotaPerluDiganti.isNotEmpty
                              ? 'Ganti ${anggotaPerluDiganti.length} anggota yang tidak cocok terlebih dahulu.'
                              : 'Lengkapi 1 Driver, min. 1 Petugas Angkut & 1 Koordinator.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: timSiapSimpan
                                ? (gelap
                                      ? const Color(0xFF8CE0B5)
                                      : const Color(0xFF0E684B))
                                : (anggotaPerluDiganti.isNotEmpty
                                      ? AppTheme.jinggaTeks
                                      : skema.onSurfaceVariant),
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('preview-simpan-jadwal-admin'),
                        onPressed: timSiapSimpan
                            ? () {
                                final koor = widget.kandidat
                                    .firstWhere((e) => e.id == _koordinatorId)
                                    .nama;
                                widget.onPesan(
                                  'Simulasi jadwal dibuat: $_labelTanggal $rentangWib · Koordinator: $koor.',
                                );
                              }
                            : null,
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Buat Jadwal'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _KartuKandidatAdmin extends StatelessWidget {
  const _KartuKandidatAdmin({
    required this.kandidat,
    required this.eval,
    required this.dipilih,
    required this.koordinator,
    required this.onToggle,
    required this.onJadikanKoordinator,
  });

  final _ProfilKandidatPreview kandidat;
  final ({
    _StatusKandidatPreview status,
    String alasan,
    String ringkasanHari,
  }) eval;
  final bool dipilih;
  final bool koordinator;
  final VoidCallback onToggle;
  final VoidCallback onJadikanKoordinator;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final bisaDipilih = eval.status == _StatusKandidatPreview.tersedia;
    final terpilihTapiInvalid = dipilih && !bisaDipilih;

    final (labelStatus, warnaLatar, warnaTeks) = switch (eval.status) {
      _StatusKandidatPreview.tersedia => (
        'Tersedia',
        gelap ? const Color(0xFF17362A) : const Color(0xFFE4F6EC),
        gelap ? const Color(0xFF8CE0B5) : const Color(0xFF0E684B),
      ),
      _StatusKandidatPreview.jamKurang => (
        'Jam tidak mencakup',
        gelap ? const Color(0xFF28344B) : const Color(0xFFEDF2FA),
        gelap ? const Color(0xFFC2D0E8) : const Color(0xFF475775),
      ),
      _StatusKandidatPreview.tidakTersedia => (
        'Tidak tersedia',
        gelap ? const Color(0xFF4B2410) : AppTheme.jinggaLembut,
        gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks,
      ),
      _StatusKandidatPreview.bentrok => (
        'Bentrok jadwal',
        gelap ? const Color(0xFF4F2217) : const Color(0xFFFDECEB),
        gelap ? const Color(0xFFFFB4A9) : const Color(0xFFB42318),
      ),
    };

    return Material(
      key: ValueKey('kandidat-admin-${kandidat.id}'),
      color: terpilihTapiInvalid
          ? (gelap ? const Color(0xFF422112) : AppTheme.jinggaLembut)
          : dipilih
          ? skema.primaryContainer.withValues(alpha: 0.5)
          : bisaDipilih
          ? skema.surface
          : skema.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: terpilihTapiInvalid
              ? AppTheme.jinggaBara
              : dipilih
              ? skema.primary
              : skema.outlineVariant,
          width: (dipilih || terpilihTapiInvalid) ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: (bisaDipilih || terpilihTapiInvalid) ? onToggle : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  terpilihTapiInvalid
                      ? Icons.error_outline_rounded
                      : dipilih
                      ? Icons.check_box_rounded
                      : bisaDipilih
                      ? Icons.check_box_outline_blank_rounded
                      : Icons.block_rounded,
                  size: 20,
                  color: terpilihTapiInvalid
                      ? AppTheme.jinggaBara
                      : dipilih
                      ? skema.primary
                      : bisaDipilih
                      ? skema.onSurfaceVariant
                      : warnaTeks,
                ),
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
                          kandidat.nama,
                          style: tema.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: (bisaDipilih || terpilihTapiInvalid)
                                ? skema.onSurface
                                : skema.onSurfaceVariant,
                          ),
                        ),
                        _PillStatus(
                          teks: terpilihTapiInvalid
                              ? 'Perlu diganti'
                              : labelStatus,
                          warnaLatar: terpilihTapiInvalid
                              ? AppTheme.jinggaBara
                              : warnaLatar,
                          warnaTeks: terpilihTapiInvalid
                              ? Colors.white
                              : warnaTeks,
                        ),
                        if (koordinator && !terpilihTapiInvalid)
                          const _PillStatus(
                            teks: '★ Koordinator',
                            warnaLatar: AppTheme.jinggaLembut,
                            warnaTeks: AppTheme.jinggaTeks,
                          ),
                      ],
                    ),
                    Text(
                      '${kandidat.kodePegawai} · ${eval.ringkasanHari}',
                      style: tema.textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                    Text(
                      eval.alasan,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: (terpilihTapiInvalid ||
                                eval.status == _StatusKandidatPreview.bentrok)
                            ? warnaTeks
                            : skema.onSurfaceVariant,
                        fontWeight: (terpilihTapiInvalid ||
                                eval.status == _StatusKandidatPreview.bentrok)
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (dipilih && bisaDipilih && !koordinator)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: OutlinedButton.icon(
                          onPressed: onJadikanKoordinator,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          icon: const Icon(Icons.star_outline, size: 15),
                          label: const Text(
                            'Jadikan Koordinator',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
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

// ============================================================================
// KOMPONEN KECIL BERSAMA
// ============================================================================

class _PillStatus extends StatelessWidget {
  const _PillStatus({
    required this.teks,
    required this.warnaLatar,
    required this.warnaTeks,
    this.pakaiGaris = false,
  });

  final String teks;
  final Color warnaLatar;
  final Color warnaTeks;
  final bool pakaiGaris;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: warnaLatar,
        borderRadius: BorderRadius.circular(999),
        border: pakaiGaris
            ? Border.all(color: Theme.of(context).colorScheme.outlineVariant)
            : null,
      ),
      child: Text(
        teks,
        style: TextStyle(
          color: warnaTeks,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _BadgeLangkah extends StatelessWidget {
  const _BadgeLangkah({required this.nomor});
  final String nomor;

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: skema.primary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        nomor,
        style: TextStyle(
          color: skema.onPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PillSyaratTim extends StatelessWidget {
  const _PillSyaratTim({required this.label, required this.terpenuhi});
  final String label;
  final bool terpenuhi;

  @override
  Widget build(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: terpenuhi
            ? (gelap ? const Color(0xFF17362A) : const Color(0xFFE4F6EC))
            : (gelap ? const Color(0xFF3E2212) : AppTheme.jinggaLembut),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(
            terpenuhi ? Icons.check_circle : Icons.info_outline,
            size: 14,
            color: terpenuhi
                ? (gelap ? const Color(0xFF8CE0B5) : const Color(0xFF0E684B))
                : (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks),
          ),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: terpenuhi
                    ? (gelap ? const Color(0xFF8CE0B5) : const Color(0xFF0E684B))
                    : (gelap ? const Color(0xFFFFB48A) : AppTheme.jinggaTeks),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
