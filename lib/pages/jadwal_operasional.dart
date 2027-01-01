import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../db/database_helper.dart';
import '../models/foto_laporan.dart';
import '../models/jadwal_pengangkutan.dart';
import '../models/ketersediaan_petugas.dart';
import '../models/penanganan_laporan.dart';
import '../services/layanan_foto.dart';
import '../services/sesi_akun.dart';
import '../widgets/kerangka_warga.dart';
import '../widgets/stempel_foto.dart';
import 'penugasan_petugas_api.dart';
import 'pilih_lokasi_laporan.dart';
import 'selesai_pengangkutan.dart';

String _hari(DateTime wib) => const [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
][wib.weekday - 1];

String _jam(TimeOfDay jam) =>
    '${jam.hour.toString().padLeft(2, '0')}.${jam.minute.toString().padLeft(2, '0')}';

String _waktuJadwal(JadwalPengangkutan jadwal) {
  final mulai = jadwal.mulaiUtc.toUtc().add(const Duration(hours: 7));
  final selesai = jadwal.selesaiUtc.toUtc().add(const Duration(hours: 7));
  return '${_hari(mulai)}, ${tanggalWarga(mulai)} · '
      '${_jam(TimeOfDay.fromDateTime(mulai))}–${_jam(TimeOfDay.fromDateTime(selesai))} WIB';
}

String _rentangJamWib(DateTime mulaiUtc, DateTime selesaiUtc) {
  final mulai = mulaiUtc.toUtc().add(const Duration(hours: 7));
  final selesai = selesaiUtc.toUtc().add(const Duration(hours: 7));
  return '${_jam(TimeOfDay.fromDateTime(mulai))}–${_jam(TimeOfDay.fromDateTime(selesai))} WIB';
}

class JadwalAdmin extends StatefulWidget {
  const JadwalAdmin({
    super.key,
    required this.akun,
    required this.idLaporan,
    required this.kodeLaporan,
    required this.versiLaporan,
    this.tanggalAwal,
    this.mulaiAwal,
    this.selesaiAwal,
  });

  final AkunAktif akun;
  final int idLaporan;
  final String kodeLaporan;
  final int versiLaporan;
  final DateTime? tanggalAwal;
  final TimeOfDay? mulaiAwal;
  final TimeOfDay? selesaiAwal;

  @override
  State<JadwalAdmin> createState() => _JadwalAdminState();
}

class _JadwalAdminState extends State<JadwalAdmin> {
  final _db = DatabaseHelper.instance;
  final _catatan = TextEditingController();
  final _tim = <int>{};
  late Future<DetailJadwalAktifAdmin?> _detailJadwal;
  DetailJadwalAktifAdmin? _jadwalAktif;

  DateTime? _tanggal;
  TimeOfDay? _mulai;
  TimeOfDay? _selesai;
  int? _koordinator;
  String? _galat;
  bool _simpanAktif = false;
  bool _ubah = false;

  HasilKandidatJadwal? _hasilKandidat;
  bool _memuatKandidat = false;
  String? _galatKandidat;
  int _urutanKandidat = 0;

  @override
  void initState() {
    super.initState();
    _tanggal = widget.tanggalAwal;
    _mulai = widget.mulaiAwal;
    _selesai = widget.selesaiAwal;
    _detailJadwal = _muat();
  }

  Future<DetailJadwalAktifAdmin?> _muat() async {
    final detail = await _db.ambilDetailJadwalAktifAdmin(
      idAdmin: widget.akun.id,
      idLaporan: widget.idLaporan,
    );
    _jadwalAktif = detail;
    if (detail == null && _rentangWaktuValid) {
      await _muatKandidat(idJadwalDikecualikan: null);
    }
    return detail;
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  DateTime? get _mulaiUtc {
    final tanggal = _tanggal;
    final mulai = _mulai;
    if (tanggal == null || mulai == null) return null;
    return DateTime.utc(
      tanggal.year,
      tanggal.month,
      tanggal.day,
      mulai.hour,
      mulai.minute,
    ).subtract(const Duration(hours: 7));
  }

  DateTime? get _selesaiUtc {
    final tanggal = _tanggal;
    final selesai = _selesai;
    if (tanggal == null || selesai == null) return null;
    return DateTime.utc(
      tanggal.year,
      tanggal.month,
      tanggal.day,
      selesai.hour,
      selesai.minute,
    ).subtract(const Duration(hours: 7));
  }

  bool get _rentangWaktuValid {
    final mulai = _mulaiUtc;
    final selesai = _selesaiUtc;
    return mulai != null && selesai != null && selesai.isAfter(mulai);
  }

  bool get _rentangTerbalik {
    final mulai = _mulai;
    final selesai = _selesai;
    if (mulai == null || selesai == null) return false;
    final menitMulai = mulai.hour * 60 + mulai.minute;
    final menitSelesai = selesai.hour * 60 + selesai.minute;
    return menitSelesai <= menitMulai;
  }

  List<TimeOfDay> _daftarJamPilihan(bool untukMulai) {
    final daftar = <TimeOfDay>[
      for (final jam in SlotKetersediaan.daftarJamOperasional)
        TimeOfDay(hour: untukMulai ? jam : jam + 1, minute: 0),
    ];
    final aktif = untukMulai ? _mulai : _selesai;
    if (aktif != null && !daftar.contains(aktif)) {
      daftar.add(aktif);
      daftar.sort(
        (a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
      );
    }
    return daftar;
  }

  void _mulaiJadwalkanUlang(DetailJadwalAktifAdmin detail) {
    final mulaiWib = detail.jadwal.mulaiUtc.toUtc().add(
      const Duration(hours: 7),
    );
    final selesaiWib = detail.jadwal.selesaiUtc.toUtc().add(
      const Duration(hours: 7),
    );
    setState(() {
      _ubah = true;
      _galat = null;
      _tanggal = DateTime(mulaiWib.year, mulaiWib.month, mulaiWib.day);
      _mulai = TimeOfDay(hour: mulaiWib.hour, minute: mulaiWib.minute);
      _selesai = TimeOfDay(hour: selesaiWib.hour, minute: selesaiWib.minute);
      _tim
        ..clear()
        ..addAll(detail.tim.map((a) => a.idPetugas));
      _koordinator = detail.idKoordinator;
      _catatan.text = detail.catatan;
    });
    _muatKandidat(idJadwalDikecualikan: detail.jadwal.id);
  }

  Future<void> _muatKandidat({int? idJadwalDikecualikan}) async {
    final mulaiUtc = _mulaiUtc;
    final selesaiUtc = _selesaiUtc;
    if (mulaiUtc == null || selesaiUtc == null || !selesaiUtc.isAfter(mulaiUtc)) {
      if (mounted) {
        setState(() {
          _hasilKandidat = null;
          _memuatKandidat = false;
          _galatKandidat = null;
        });
      }
      return;
    }

    final urutan = ++_urutanKandidat;
    if (mounted) {
      setState(() {
        _memuatKandidat = true;
        _galatKandidat = null;
      });
    }
    try {
      final hasil = await _db.ambilKandidatPetugasJadwal(
        idAdmin: widget.akun.id,
        mulai: mulaiUtc,
        selesai: selesaiUtc,
        idJadwalDikecualikan: idJadwalDikecualikan,
      );
      if (!mounted || urutan != _urutanKandidat) return;
      setState(() {
        _hasilKandidat = hasil;
        _memuatKandidat = false;
        _galatKandidat = null;
      });
    } on GalatJadwal catch (e) {
      if (!mounted || urutan != _urutanKandidat) return;
      setState(() {
        _hasilKandidat = null;
        _memuatKandidat = false;
        _galatKandidat = e.pesan;
      });
    } catch (_) {
      if (!mounted || urutan != _urutanKandidat) return;
      setState(() {
        _hasilKandidat = null;
        _memuatKandidat = false;
        _galatKandidat = 'Daftar ketersediaan petugas belum dapat dimuat.';
      });
    }
  }

  List<KandidatPetugasJadwal> _pilihanTidakValid(HasilKandidatJadwal? hasil) {
    if (hasil == null || _tim.isEmpty) return const [];
    final peta = {for (final k in hasil.kandidat) k.idPetugas: k};
    return [
      for (final id in _tim)
        if (peta[id] != null && !peta[id]!.bisaDipilih) peta[id]!,
    ];
  }

  Future<void> _pilihTanggal(int? idJadwalDiganti) async {
    final wib = DateTime.now().toUtc().add(const Duration(hours: 7));
    final hariIni = DateTime(wib.year, wib.month, wib.day);
    final terpilih = _tanggal;
    final tanggal = await showDatePicker(
      context: context,
      initialDate: terpilih == null || terpilih.isBefore(hariIni)
          ? hariIni
          : terpilih,
      currentDate: hariIni,
      firstDate: hariIni,
      lastDate: DateTime(hariIni.year + 2, 12, 31),
      helpText: 'Tanggal pengangkutan (WIB)',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || tanggal == null) return;
    setState(() {
      _tanggal = tanggal;
      _galat = null;
    });
    await _muatKandidat(idJadwalDikecualikan: idJadwalDiganti);
  }

  Future<void> _ubahJam(
    bool mulai,
    TimeOfDay? nilai,
    int? idJadwalDiganti,
  ) async {
    if (nilai == null) return;
    setState(() {
      if (mulai) {
        _mulai = nilai;
      } else {
        _selesai = nilai;
      }
      _galat = null;
    });
    await _muatKandidat(idJadwalDikecualikan: idJadwalDiganti);
  }

  Future<void> _bukaAturPeran(
    int? idJadwalDiganti, {
    int? fokusIdPetugas,
  }) async {
    if (_simpanAktif) return;
    final berubah = await tampilkanDialogPeranPetugas(
      context,
      akun: widget.akun,
      fokusIdPetugas: fokusIdPetugas,
    );
    if (!mounted || berubah != true) return;
    if (idJadwalDiganti != null) {
      final detailBaru = await _db.ambilDetailJadwalAktifAdmin(
        idAdmin: widget.akun.id,
        idLaporan: widget.idLaporan,
      );
      if (mounted) {
        setState(() {
          _jadwalAktif = detailBaru;
          _detailJadwal = Future.value(detailBaru);
        });
      }
    }
    await _muatKandidat(idJadwalDikecualikan: idJadwalDiganti);
  }

  void _ubahPilihanDriver(
    KandidatPetugasJadwal orang,
    bool? nilai,
    HasilKandidatJadwal hasil,
  ) {
    setState(() {
      if (nilai == true && orang.bisaDipilih) {
        final driverLain = hasil.daftarDriver
            .where((k) => k.idPetugas != orang.idPetugas)
            .map((k) => k.idPetugas)
            .toSet();
        _tim.removeAll(driverLain);
        if (_koordinator != null && driverLain.contains(_koordinator)) {
          _koordinator = null;
        }
        _tim.add(orang.idPetugas);
      } else if (nilai == false) {
        _tim.remove(orang.idPetugas);
        if (_koordinator == orang.idPetugas) {
          _koordinator = null;
        }
      }
      _galat = null;
    });
  }

  String _alasanTidakValid(KandidatPetugasJadwal k) {
    if (k.peranBelumDiatur && k.status != StatusKandidatPetugas.tersedia) {
      return 'Peran belum diatur, ${k.status.label}';
    }
    if (k.peranBelumDiatur) return 'Peran belum diatur';
    return k.status.label;
  }

  Future<void> _simpan(int? idJadwalDiganti) async {
    if (_simpanAktif || !identical(SesiAkun.aktif, widget.akun)) return;
    final mulaiUtc = _mulaiUtc;
    final selesaiUtc = _selesaiUtc;
    final koordinator = _koordinator;
    if (mulaiUtc == null || selesaiUtc == null) {
      setState(
        () => _galat = 'Pilih tanggal, jam mulai, dan perkiraan selesai.',
      );
      return;
    }
    if (!selesaiUtc.isAfter(mulaiUtc)) {
      setState(() => _galat = 'Perkiraan selesai harus setelah jam mulai.');
      return;
    }

    final hasil = _hasilKandidat;
    final tidakValid = _pilihanTidakValid(hasil);
    if (tidakValid.isNotEmpty) {
      final nama = tidakValid
          .map((k) => '${k.nama} (${_alasanTidakValid(k)})')
          .join(', ');
      setState(
        () => _galat =
            'Ada pilihan tim yang tidak valid untuk waktu ini: $nama. '
            'Lengkapi peran petugas, hapus pilihan tidak valid, atau ubah '
            'tanggal/jam pengangkutan.',
      );
      return;
    }

    if (hasil != null) {
      final peta = {for (final k in hasil.kandidat) k.idPetugas: k};
      final jumlahDriver = _tim
          .where(
            (id) => peta[id]?.peranOperasional == PeranOperasionalPetugas.driver,
          )
          .length;
      final jumlahAngkut = _tim
          .where(
            (id) =>
                peta[id]?.peranOperasional ==
                PeranOperasionalPetugas.petugasAngkut,
          )
          .length;
      if (jumlahDriver != 1) {
        setState(
          () => _galat = jumlahDriver == 0
              ? 'Tim pengangkutan wajib memiliki tepat 1 Driver.'
              : 'Tim pengangkutan hanya boleh memiliki 1 Driver '
                    '(terpilih $jumlahDriver Driver).',
        );
        return;
      }
      if (jumlahAngkut < 1) {
        setState(
          () => _galat =
              'Tim pengangkutan wajib memiliki minimal 1 Petugas Angkut.',
        );
        return;
      }
    }

    if (_tim.isEmpty || koordinator == null || !_tim.contains(koordinator)) {
      setState(
        () => _galat =
            'Tetapkan satu Koordinator penyelesaian dari tim terpilih.',
      );
      return;
    }

    setState(() {
      _simpanAktif = true;
      _galat = null;
    });
    try {
      await _db.simpanJadwalPengangkutan(
        idAdmin: widget.akun.id,
        idLaporan: widget.idLaporan,
        versiLaporan: widget.versiLaporan,
        idJadwalDiganti: idJadwalDiganti,
        mulai: mulaiUtc,
        selesai: selesaiUtc,
        idTim: _tim,
        idKoordinator: koordinator,
        catatan: _catatan.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on GalatJadwal catch (e) {
      if (mounted) {
        setState(() => _galat = e.pesan);
        await _muatKandidat(idJadwalDikecualikan: idJadwalDiganti);
      }
    } on Exception {
      if (mounted) {
        setState(() => _galat = 'Jadwal belum bisa disimpan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _simpanAktif = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_simpanAktif,
    child: KerangkaPeran(
      peran: PeranAkun.admin,
      ruteAktif: '/admin/jadwal',
      menu: const {'/': 'Dashboard', '/admin/laporan': 'Daftar Laporan'},
      navigasiAktif: !_simpanAktif,
      child: FutureBuilder<DetailJadwalAktifAdmin?>(
        future: _detailJadwal,
        builder: (context, snapshot) {
          final detail = snapshot.data ?? _jadwalAktif;
          final jadwal = detail?.jadwal;
          return KontenWarga(
            maxLebar: 980,
            children: [
              JudulHalamanWarga(
                judul: jadwal == null
                    ? 'Jadwalkan Pengangkutan'
                    : 'Jadwal Pengangkutan',
                deskripsi: widget.kodeLaporan,
              ),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator()
              else if (snapshot.hasError) ...[
                const Text('Data jadwal belum dapat dimuat.'),
                OutlinedButton(
                  onPressed: () {
                    final data = _muat();
                    setState(() {
                      _detailJadwal = data;
                    });
                  },
                  child: const Text('Muat ulang'),
                ),
              ] else ...[
                if (detail != null)
                  _KartuJadwal(
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LabelGlow(detail.jadwal.status),
                          Text(
                            _waktuJadwal(detail.jadwal),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      if (detail.tim.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final anggota in detail.tim)
                              LabelGlow(
                                '${anggota.nama} · ${anggota.labelPeranOperasional} · ${anggota.peranTugas}',
                                icon: anggota.peranTugas == 'Koordinator'
                                    ? Icons.star_outline
                                    : Icons.person_outline,
                              ),
                          ],
                        ),
                      if (detail.catatan.isNotEmpty) Text(detail.catatan),
                      if (detail.jadwal.status == 'Terjadwal' && !_ubah)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () => _mulaiJadwalkanUlang(detail),
                            icon: const Icon(Icons.edit_calendar_outlined),
                            label: const Text('Jadwalkan ulang'),
                          ),
                        ),
                      if (_ubah)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: _simpanAktif
                                ? null
                                : () => setState(() {
                                    _ubah = false;
                                    _galat = null;
                                  }),
                            child: const Text('Batal jadwalkan ulang'),
                          ),
                        ),
                    ],
                  ),
                if (jadwal == null || _ubah) ..._form(jadwal?.id),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _simpanAktif
                      ? null
                      : () => Navigator.maybePop(context),
                  child: const Text('Kembali'),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  List<Widget> _form(int? idJadwalDiganti) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final tanggal = _tanggal;
    final mulai = _mulai;
    final selesai = _selesai;
    final hasil = _hasilKandidat;
    final kandidat = hasil?.kandidat ?? const <KandidatPetugasJadwal>[];
    final petaKandidat = {for (final k in kandidat) k.idPetugas: k};
    final tidakValid = _pilihanTidakValid(hasil);

    final tersedia = kandidat
        .where((k) => k.status == StatusKandidatPetugas.tersedia)
        .length;
    final sebagian = kandidat
        .where((k) => k.status == StatusKandidatPetugas.tersediaSebagian)
        .length;
    final belumIsi = kandidat
        .where((k) => k.status == StatusKandidatPetugas.belumMengisiSlot)
        .length;
    final bentrok = kandidat
        .where((k) => k.status == StatusKandidatPetugas.bentrok)
        .length;

    return [
      _KartuJadwal(
        children: [
          Text(
            '1 · Tanggal dan rentang waktu pengangkutan (WIB)',
            style: tema.textTheme.titleMedium,
          ),
          Text(
            'Ketersediaan petugas dibaca dari pola mingguan berdasarkan hari '
            'WIB pada tanggal terpilih. Petugas harus memiliki seluruh slot '
            '1 jam sepanjang durasi.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          KisiGlow(
            kolomMaksimal: 3,
            lebarMinimum: 210,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('pilih-tanggal-jadwal'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  alignment: Alignment.centerLeft,
                ),
                onPressed: _simpanAktif
                    ? null
                    : () => _pilihTanggal(idJadwalDiganti),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  tanggal == null
                      ? 'Pilih tanggal (WIB)'
                      : '${_hari(tanggal)}, ${tanggalWarga(tanggal)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownButtonFormField<TimeOfDay>(
                key: ValueKey('pilih-jam-mulai-${mulai?.hour}-${mulai?.minute}'),
                initialValue: mulai,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Jam mulai (WIB)',
                  prefixIcon: Icon(Icons.schedule),
                ),
                items: [
                  for (final jam in _daftarJamPilihan(true))
                    DropdownMenuItem(
                      value: jam,
                      child: Text('${_jam(jam)} WIB'),
                    ),
                ],
                onChanged: _simpanAktif
                    ? null
                    : (jam) => _ubahJam(true, jam, idJadwalDiganti),
              ),
              DropdownButtonFormField<TimeOfDay>(
                key: ValueKey(
                  'pilih-jam-selesai-${selesai?.hour}-${selesai?.minute}',
                ),
                initialValue: selesai,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Perkiraan selesai (WIB)',
                  prefixIcon: Icon(Icons.schedule_outlined),
                ),
                items: [
                  for (final jam in _daftarJamPilihan(false))
                    DropdownMenuItem(
                      value: jam,
                      child: Text('${_jam(jam)} WIB'),
                    ),
                ],
                onChanged: _simpanAktif
                    ? null
                    : (jam) => _ubahJam(false, jam, idJadwalDiganti),
              ),
            ],
          ),
          if (_rentangTerbalik)
            _KotakPeringatanJadwal(
              ikon: Icons.error_outline,
              warnaLatar: skema.errorContainer,
              warnaTeks: skema.onErrorContainer,
              pesan: 'Perkiraan selesai harus setelah jam mulai.',
            )
          else if (hasil != null)
            _KotakPeringatanJadwal(
              ikon: Icons.event_available_outlined,
              warnaLatar: skema.primaryContainer.withValues(alpha: 0.45),
              warnaTeks: skema.onSurface,
              pesan:
                  'Hari ${hasil.kebutuhan.hari.nama} (WIB) · Membutuhkan '
                  '${hasil.kebutuhan.labelSlot.length} slot: '
                  '${hasil.kebutuhan.labelSlot.join(', ')}',
            ),
        ],
      ),
      _KartuJadwal(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                '2 · Pilih tim: Driver & Petugas Angkut',
                style: tema.textTheme.titleMedium,
              ),
              OutlinedButton.icon(
                key: const ValueKey('buka-atur-peran-petugas'),
                onPressed: _simpanAktif
                    ? null
                    : () => _bukaAturPeran(idJadwalDiganti),
                icon: const Icon(Icons.badge_outlined, size: 18),
                label: const Text('Atur peran petugas'),
              ),
            ],
          ),
          Text(
            'Syarat tim: tepat 1 Driver, minimal 1 Petugas Angkut, dan tepat '
            '1 Koordinator penyelesaian dari tim terpilih.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          if (!_rentangWaktuValid)
            Text(
              'Pilih tanggal, jam mulai, dan perkiraan selesai yang valid '
              'untuk menampilkan kandidat Driver, Petugas Angkut, slot, dan '
              'bentrok jadwal.',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            )
          else if (_memuatKandidat)
            const LinearProgressIndicator(
              semanticsLabel: 'Memeriksa ketersediaan petugas',
            )
          else if (_galatKandidat case final pesan?) ...[
            _KotakPeringatanJadwal(
              ikon: Icons.error_outline,
              warnaLatar: skema.errorContainer,
              warnaTeks: skema.onErrorContainer,
              pesan: pesan,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () =>
                    _muatKandidat(idJadwalDikecualikan: idJadwalDiganti),
                child: const Text('Coba muat ulang kandidat'),
              ),
            ),
          ] else if (kandidat.isEmpty)
            const Text('Belum ada petugas aktif.')
          else ...[
            () {
              final driverDipilih = _tim
                  .where(
                    (id) =>
                        petaKandidat[id]?.peranOperasional ==
                        PeranOperasionalPetugas.driver,
                  )
                  .length;
              final angkutDipilih = _tim
                  .where(
                    (id) =>
                        petaKandidat[id]?.peranOperasional ==
                        PeranOperasionalPetugas.petugasAngkut,
                  )
                  .length;
              final belumDiaturDipilih = _tim
                  .where((id) => petaKandidat[id]?.peranBelumDiatur == true)
                  .length;
              final masalahKomposisiLama = <String>[
                if (belumDiaturDipilih > 0)
                  '$belumDiaturDipilih anggota perannya belum diatur',
                if (driverDipilih != 1)
                  driverDipilih == 0
                      ? 'belum ada Driver terpilih'
                      : 'terpilih $driverDipilih Driver (harus tepat 1)',
                if (angkutDipilih < 1) 'belum ada Petugas Angkut terpilih',
              ];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LabelGlow(
                        'Driver: $driverDipilih/1',
                        icon: Icons.directions_car_outlined,
                      ),
                      LabelGlow(
                        'Petugas Angkut: $angkutDipilih (min. 1)',
                        icon: Icons.groups_outlined,
                      ),
                    ],
                  ),
                  Text(
                    'Ringkasan kandidat · $tersedia tersedia'
                    '${sebagian > 0 ? ' · $sebagian sebagian' : ''}'
                    ' · $belumIsi belum mengisi slot'
                    ' · $bentrok bentrok',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                  if (idJadwalDiganti != null &&
                      masalahKomposisiLama.isNotEmpty)
                    _KotakPeringatanJadwal(
                      ikon: Icons.info_outline,
                      warnaLatar: skema.secondaryContainer,
                      warnaTeks: skema.onSecondaryContainer,
                      pesan:
                          'Komposisi jadwal lama perlu dilengkapi sebelum '
                          'disimpan ulang: ${masalahKomposisiLama.join('; ')}. '
                          'Pastikan peran petugas sudah diatur serta memilih '
                          'tepat 1 Driver dan minimal 1 Petugas Angkut.',
                    ),
                  if (tidakValid.isNotEmpty)
                    _KotakPeringatanJadwal(
                      ikon: Icons.warning_amber_rounded,
                      warnaLatar: skema.errorContainer,
                      warnaTeks: skema.onErrorContainer,
                      pesan:
                          '${tidakValid.length} petugas terpilih tidak valid '
                          'untuk waktu ini (${tidakValid.map((k) => '${k.nama}: ${_alasanTidakValid(k)}').join('; ')}). '
                          'Lengkapi peran, hapus dari tim, atau ubah waktu '
                          'pengangkutan.',
                      aksi: OutlinedButton(
                        onPressed: _simpanAktif
                            ? null
                            : () {
                                final hapus = {
                                  for (final k in tidakValid) k.idPetugas,
                                };
                                setState(() {
                                  _tim.removeAll(hapus);
                                  if (_koordinator != null &&
                                      hapus.contains(_koordinator)) {
                                    _koordinator = null;
                                  }
                                  _galat = null;
                                });
                              },
                        child: const Text('Hapus pilihan tidak valid'),
                      ),
                    ),
                  _JudulKelompokKandidat(
                    ikon: Icons.directions_car_outlined,
                    judul: 'Driver (pilih tepat 1)',
                    jumlah: hasil!.daftarDriver.length,
                  ),
                  if (hasil.daftarDriver.isEmpty)
                    Text(
                      'Belum ada petugas dengan peran Driver. Gunakan tombol '
                      'Atur peran petugas untuk menetapkan peran.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final orang in hasil.daftarDriver)
                      _KartuKandidatPetugas(
                        key: ValueKey('kandidat-petugas-${orang.idPetugas}'),
                        kandidat: orang,
                        hariWib: hasil.kebutuhan.hari,
                        dipilih: _tim.contains(orang.idPetugas),
                        nonaktif: _simpanAktif,
                        onUbah: (nilai) =>
                            _ubahPilihanDriver(orang, nilai, hasil),
                      ),
                  _JudulKelompokKandidat(
                    ikon: Icons.groups_outlined,
                    judul: 'Petugas Angkut (pilih minimal 1)',
                    jumlah: hasil.daftarPetugasAngkut.length,
                  ),
                  if (hasil.daftarPetugasAngkut.isEmpty)
                    Text(
                      'Belum ada petugas dengan peran Petugas Angkut. Gunakan '
                      'tombol Atur peran petugas untuk menetapkan peran.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final orang in hasil.daftarPetugasAngkut)
                      _KartuKandidatPetugas(
                        key: ValueKey('kandidat-petugas-${orang.idPetugas}'),
                        kandidat: orang,
                        hariWib: hasil.kebutuhan.hari,
                        dipilih: _tim.contains(orang.idPetugas),
                        nonaktif: _simpanAktif,
                        onUbah: (nilai) {
                          setState(() {
                            if (nilai == true && orang.bisaDipilih) {
                              _tim.add(orang.idPetugas);
                            } else if (nilai == false) {
                              _tim.remove(orang.idPetugas);
                              if (_koordinator == orang.idPetugas) {
                                _koordinator = null;
                              }
                            }
                            _galat = null;
                          });
                        },
                      ),
                  if (hasil.daftarBelumDiatur.isNotEmpty) ...[
                    _JudulKelompokKandidat(
                      ikon: Icons.help_outline,
                      judul: 'Peran Belum Diatur (lengkapi sebelum dipilih)',
                      jumlah: hasil.daftarBelumDiatur.length,
                    ),
                    for (final orang in hasil.daftarBelumDiatur)
                      _KartuKandidatPetugas(
                        key: ValueKey('kandidat-petugas-${orang.idPetugas}'),
                        kandidat: orang,
                        hariWib: hasil.kebutuhan.hari,
                        dipilih: _tim.contains(orang.idPetugas),
                        nonaktif: _simpanAktif,
                        onAturPeran: () => _bukaAturPeran(
                          idJadwalDiganti,
                          fokusIdPetugas: orang.idPetugas,
                        ),
                        onUbah: (nilai) {
                          if (nilai == false) {
                            setState(() {
                              _tim.remove(orang.idPetugas);
                              if (_koordinator == orang.idPetugas) {
                                _koordinator = null;
                              }
                              _galat = null;
                            });
                          }
                        },
                      ),
                  ],
                ],
              );
            }(),
          ],
        ],
      ),
      _KartuJadwal(
        children: [
          Text(
            '3 · Koordinator, ringkasan tim & simpan',
            style: tema.textTheme.titleMedium,
          ),
          Text(
            'Koordinator bertanggung jawab menyelesaikan pengangkutan dan '
            'dapat dipilih dari Driver maupun Petugas Angkut dalam tim.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          DropdownButtonFormField<int>(
            key: ValueKey(
              'koordinator-$_koordinator-${_tim.length}-${tidakValid.length}',
            ),
            initialValue: _tim.contains(_koordinator) ? _koordinator : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Koordinator penyelesaian',
            ),
            items: [
              for (final id in _tim)
                if (petaKandidat[id] case final orang?)
                  DropdownMenuItem(
                    value: orang.idPetugas,
                    child: Text(
                      orang.bisaDipilih
                          ? '${orang.nama} (${orang.kodePegawai} · ${orang.labelPeranOperasional})'
                          : '${orang.nama} (${orang.kodePegawai} · ${_alasanTidakValid(orang)})',
                    ),
                  ),
            ],
            onChanged: _simpanAktif || _tim.isEmpty || !_rentangWaktuValid
                ? null
                : (id) => setState(() {
                    _koordinator = id;
                    _galat = null;
                  }),
          ),
          TextField(
            controller: _catatan,
            enabled: !_simpanAktif,
            maxLines: 3,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Catatan tugas (opsional)',
            ),
          ),
          if (_rentangWaktuValid && tanggal != null && mulai != null && selesai != null)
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
                  spacing: 4,
                  children: [
                    Text(
                      'Ringkasan penjadwalan',
                      style: tema.textTheme.titleSmall,
                    ),
                    Text(
                      '${_hari(tanggal)}, ${tanggalWarga(tanggal)} · ${_jam(mulai)}–${_jam(selesai)} WIB',
                      style: tema.textTheme.bodySmall,
                    ),
                    Text(
                      _tim.isEmpty
                          ? 'Tim: belum ada petugas dipilih'
                          : 'Tim (${_tim.length}): ${_tim.map((id) => petaKandidat[id]?.nama).whereType<String>().join(', ')}',
                      style: tema.textTheme.bodySmall,
                    ),
                    Text(
                      'Koordinator: ${petaKandidat[_koordinator]?.nama ?? 'Belum dipilih'}',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          if (_galat case final pesan?)
            _KotakPeringatanJadwal(
              ikon: Icons.error_outline,
              warnaLatar: skema.errorContainer,
              warnaTeks: skema.onErrorContainer,
              pesan: pesan,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('simpan-jadwal-admin'),
              style: FilledButton.styleFrom(minimumSize: const Size(200, 48)),
              onPressed: _simpanAktif || _memuatKandidat
                  ? null
                  : () => _simpan(idJadwalDiganti),
              icon: const Icon(Icons.save_outlined),
              label: Text(
                _simpanAktif
                    ? 'Menyimpan…'
                    : idJadwalDiganti == null
                    ? 'Simpan Jadwal'
                    : 'Simpan Jadwal Baru',
              ),
            ),
          ),
        ],
      ),
    ];
  }
}

class _JudulKelompokKandidat extends StatelessWidget {
  const _JudulKelompokKandidat({
    required this.ikon,
    required this.judul,
    required this.jumlah,
  });

  final IconData ikon;
  final String judul;
  final int jumlah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Row(
      spacing: 8,
      children: [
        Icon(ikon, size: 18, color: skema.primary),
        Expanded(
          child: Text(
            '$judul ($jumlah)',
            style: tema.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _KartuKandidatPetugas extends StatelessWidget {
  const _KartuKandidatPetugas({
    super.key,
    required this.kandidat,
    required this.hariWib,
    required this.dipilih,
    required this.nonaktif,
    required this.onUbah,
    this.onAturPeran,
  });

  final KandidatPetugasJadwal kandidat;
  final HariKetersediaan hariWib;
  final bool dipilih;
  final bool nonaktif;
  final ValueChanged<bool?> onUbah;
  final VoidCallback? onAturPeran;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;
    final tidakValidTerpilih = dipilih && !kandidat.bisaDipilih;

    final (warnaBadgeLatar, warnaBadgeTeks, ikonStatus) = switch (kandidat.status) {
      StatusKandidatPetugas.tersedia => (
        gelap ? const Color(0xFF1F4236) : const Color(0xFFDCF6EB),
        gelap ? const Color(0xFFA7F0D3) : const Color(0xFF0E684B),
        Icons.check_circle_outline,
      ),
      StatusKandidatPetugas.tersediaSebagian => (
        gelap ? const Color(0xFF483A26) : const Color(0xFFFFF0CF),
        gelap ? const Color(0xFFFFDEA1) : const Color(0xFF75501C),
        Icons.timelapse_outlined,
      ),
      StatusKandidatPetugas.belumMengisiSlot => (
        skema.surfaceContainerHigh,
        skema.onSurfaceVariant,
        Icons.event_busy_outlined,
      ),
      StatusKandidatPetugas.bentrok => (
        skema.errorContainer,
        skema.onErrorContainer,
        Icons.warning_amber_outlined,
      ),
    };

    final warnaBorder = tidakValidTerpilih
        ? skema.error
        : dipilih
        ? skema.primary
        : skema.outlineVariant;

    final slotTeks = kandidat.slotHariIni.isNotEmpty
        ? 'Slot ${hariWib.nama}: '
              '${kandidat.slotHariIni.map((s) => s.label).join(', ')}'
        : kandidat.totalSlotMingguan == 0
        ? 'Belum mengisi slot ketersediaan mingguan.'
        : 'Belum mengisi slot untuk hari ${hariWib.nama}.';

    final bisaInteraksi = !nonaktif && (kandidat.bisaDipilih || dipilih);

    return Material(
      color: tidakValidTerpilih
          ? skema.errorContainer.withValues(alpha: 0.22)
          : dipilih
          ? skema.primaryContainer.withValues(alpha: 0.22)
          : skema.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: warnaBorder,
          width: (dipilih || tidakValidTerpilih) ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: CheckboxListTile(
        value: dipilih,
        onChanged: bisaInteraksi ? onUbah : null,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        title: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${kandidat.nama} · ${kandidat.kodePegawai}',
              style: tema.textTheme.titleSmall,
            ),
            if (kandidat.peranBelumDiatur)
              const LabelGlow('Belum diatur', icon: Icons.help_outline),
            DecoratedBox(
              decoration: BoxDecoration(
                color: warnaBadgeLatar,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(ikonStatus, size: 13, color: warnaBadgeTeks),
                    Flexible(
                      child: Text(
                        kandidat.status.label,
                        style: TextStyle(
                          color: warnaBadgeTeks,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (tidakValidTerpilih)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: skema.error,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  child: Text(
                    'Pilihan tidak valid',
                    style: TextStyle(
                      color: skema.onError,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(slotTeks, style: tema.textTheme.bodySmall),
              if (kandidat.peranBelumDiatur) ...[
                Text(
                  'Peran operasional belum diatur. Tetapkan sebagai Driver '
                  'atau Petugas Angkut sebelum memilih petugas ini.',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: skema.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onAturPeran != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: ValueKey('atur-peran-${kandidat.idPetugas}'),
                      onPressed: nonaktif ? null : onAturPeran,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Atur peran'),
                    ),
                  ),
              ],
              if (kandidat.status == StatusKandidatPetugas.tersediaSebagian &&
                  kandidat.slotKurang.isNotEmpty)
                Text(
                  'Slot belum tersedia: '
                  '${kandidat.slotKurang.map(SlotKetersediaan.labelRentang).join(', ')}',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: warnaBadgeTeks,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              for (final bentrok in kandidat.bentrok)
                Text(
                  'Bentrok dengan ${bentrok.kodeLaporan} '
                  '(${_rentangJamWib(bentrok.mulaiUtc, bentrok.selesaiUtc)} · '
                  '${bentrok.status})',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: skema.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Membuka dialog ringkas bagi Admin untuk menetapkan atau memperbarui peran
/// operasional (`Driver` / `Petugas Angkut` / `Belum diatur`) pada data master
/// petugas. Mengembalikan `true` jika ada perubahan yang tersimpan.
Future<bool> tampilkanDialogPeranPetugas(
  BuildContext context, {
  required AkunAktif akun,
  int? fokusIdPetugas,
}) async {
  final berubah = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _DialogPeranPetugas(akun: akun, fokusIdPetugas: fokusIdPetugas),
  );
  return berubah == true;
}

class _DialogPeranPetugas extends StatefulWidget {
  const _DialogPeranPetugas({required this.akun, this.fokusIdPetugas});

  final AkunAktif akun;
  final int? fokusIdPetugas;

  @override
  State<_DialogPeranPetugas> createState() => _DialogPeranPetugasState();
}

class _DialogPeranPetugasState extends State<_DialogPeranPetugas> {
  final _db = DatabaseHelper.instance;
  List<PetugasOperasional> _daftar = const [];
  final _menyimpan = <int>{};
  final _tersimpan = <int>{};
  bool _memuat = true;
  bool _adaPerubahan = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final daftar = await _db.ambilDaftarPetugasOperasional(widget.akun.id);
      if (!mounted) return;
      setState(() {
        _daftar = daftar;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = 'Daftar petugas belum dapat dimuat.';
      });
    }
  }

  Future<void> _ubahPeran(
    PetugasOperasional petugas,
    PeranOperasionalPetugas? peranBaru,
  ) async {
    if (_menyimpan.contains(petugas.idPetugas) ||
        !identical(SesiAkun.aktif, widget.akun)) {
      return;
    }
    setState(() {
      _menyimpan.add(petugas.idPetugas);
      _tersimpan.remove(petugas.idPetugas);
      _galat = null;
    });
    try {
      final diperbarui = await _db.perbaruiPeranOperasionalPetugas(
        idAdmin: widget.akun.id,
        idPetugas: petugas.idPetugas,
        peranOperasional: peranBaru,
      );
      if (!mounted) return;
      setState(() {
        _daftar = [
          for (final item in _daftar)
            if (item.idPetugas == diperbarui.idPetugas) diperbarui else item,
        ];
        _menyimpan.remove(petugas.idPetugas);
        _tersimpan.add(petugas.idPetugas);
        _adaPerubahan = true;
      });
    } on GalatJadwal catch (e) {
      if (!mounted) return;
      setState(() {
        _menyimpan.remove(petugas.idPetugas);
        _galat = e.pesan;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _menyimpan.remove(petugas.idPetugas);
        _galat = 'Peran petugas belum dapat disimpan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return AlertDialog(
      title: const Text('Peran Operasional Petugas'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                'Tetapkan peran operasional tiap petugas sebagai Driver atau '
                'Petugas Angkut. Perubahan peran tidak mengubah slot '
                'ketersediaan maupun jadwal yang sudah tersimpan.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.onSurfaceVariant,
                ),
              ),
              if (_galat case final pesan?)
                _KotakPeringatanJadwal(
                  ikon: Icons.error_outline,
                  warnaLatar: skema.errorContainer,
                  warnaTeks: skema.onErrorContainer,
                  pesan: pesan,
                ),
              if (_memuat)
                const LinearProgressIndicator()
              else if (_daftar.isEmpty)
                const Text('Belum ada petugas aktif.')
              else
                for (final petugas in _daftar)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.fokusIdPetugas == petugas.idPetugas
                          ? skema.primaryContainer.withValues(alpha: 0.25)
                          : skema.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.fokusIdPetugas == petugas.idPetugas
                            ? skema.primary
                            : skema.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${petugas.nama} · ${petugas.kodePegawai}',
                              style: tema.textTheme.titleSmall,
                            ),
                            if (_tersimpan.contains(petugas.idPetugas))
                              const LabelGlow(
                                'Tersimpan',
                                icon: Icons.check_circle_outline,
                              ),
                          ],
                        ),
                        DropdownButtonFormField<PeranOperasionalPetugas?>(
                          key: ValueKey(
                            'peran-petugas-${petugas.idPetugas}-${petugas.peranOperasional?.name ?? "null"}',
                          ),
                          initialValue: petugas.peranOperasional,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Peran operasional',
                          ),
                          items: const [
                            DropdownMenuItem<PeranOperasionalPetugas?>(
                              value: null,
                              child: Text('Belum diatur'),
                            ),
                            DropdownMenuItem<PeranOperasionalPetugas?>(
                              value: PeranOperasionalPetugas.driver,
                              child: Text('Driver'),
                            ),
                            DropdownMenuItem<PeranOperasionalPetugas?>(
                              value: PeranOperasionalPetugas.petugasAngkut,
                              child: Text('Petugas Angkut'),
                            ),
                          ],
                          onChanged: _menyimpan.contains(petugas.idPetugas)
                              ? null
                              : (nilai) => _ubahPeran(petugas, nilai),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: _menyimpan.isNotEmpty
              ? null
              : () => Navigator.of(context).pop(_adaPerubahan),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}

class _KotakPeringatanJadwal extends StatelessWidget {
  const _KotakPeringatanJadwal({
    required this.ikon,
    required this.warnaLatar,
    required this.warnaTeks,
    required this.pesan,
    this.aksi,
  });

  final IconData ikon;
  final Color warnaLatar;
  final Color warnaTeks;
  final String pesan;
  final Widget? aksi;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Icon(ikon, size: 19, color: warnaTeks),
                Expanded(
                  child: Text(
                    pesan,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: warnaTeks,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            ?aksi,
          ],
        ),
      ),
    );
  }
}
class DashboardPetugas extends StatefulWidget {
  const DashboardPetugas({super.key, required this.akun, this.rute = '/'});

  final AkunAktif akun;
  final String rute;

  @override
  State<DashboardPetugas> createState() => _DashboardPetugasState();
}

class _DashboardPetugasState extends State<DashboardPetugas> {
  Future<List<PenugasanPetugas>>? _daftar;

  bool get _modeApi => widget.akun.modeApi;

  @override
  void initState() {
    super.initState();
    if (!_modeApi) {
      _daftar = _ambil();
    }
  }

  Future<List<PenugasanPetugas>> _ambil() =>
      DatabaseHelper.instance.ambilPenugasanPetugas(widget.akun.id);

  void _muatUlang() {
    if (_modeApi) return;
    final daftar = _ambil();
    setState(() {
      _daftar = daftar;
    });
  }

  Future<void> _buka(int idJadwal) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _DetailPenugasan(akun: widget.akun, idJadwal: idJadwal),
      ),
    );
    if (mounted) _muatUlang();
  }

  @override
  Widget build(BuildContext context) {
    if (_modeApi) {
      if (widget.rute != '/petugas/notifikasi') {
        return HalamanPenugasanPetugasApi(
          akun: widget.akun,
          rute: widget.rute,
        );
      }
      return KerangkaPeran(
        peran: PeranAkun.petugas,
        ruteAktif: widget.rute,
        menu: const {
          '/': 'Dashboard',
          '/petugas/jadwal': 'Jadwal Pengangkutan',
          '/petugas/ketersediaan': 'Ketersediaan Saya',
          '/petugas/notifikasi': 'Notifikasi',
        },
        child: KontenWarga(
          children: [
            JudulHalamanWarga(
              judul: 'Notifikasi Penugasan',
              deskripsi:
                  'Halo, ${widget.akun.nama}. Sesi akun Petugas terhubung ke server API.',
            ),
            KeadaanGlow(
              judul: 'Notifikasi Petugas API berada di tahap lanjutan',
              pesan:
                  'Notifikasi dan ketersediaan Petugas API akan ditambahkan pada tahap berikutnya. '
                  'Buka Jadwal Pengangkutan untuk melihat daftar penugasan Anda.',
              icon: Icons.notifications_none,
              aksi: FilledButton.icon(
                onPressed: () =>
                    Navigator.pushNamed<void>(context, '/petugas/jadwal'),
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Buka Jadwal Pengangkutan'),
              ),
            ),
          ],
        ),
      );
    }

    return KerangkaPeran(
    peran: PeranAkun.petugas,
    ruteAktif: widget.rute,
    menu: const {'/': 'Dashboard'},
    onKembali: () async => _muatUlang(),
    child: FutureBuilder<List<PenugasanPetugas>>(
      future: _daftar,
      builder: (context, snapshot) {
        final jadwal = snapshot.data ?? const <PenugasanPetugas>[];
        final baru = jadwal.where((tugas) => tugas.belumDibaca).length;
        final aktif = jadwal
            .where((tugas) => tugas.jadwal.status != 'Selesai')
            .length;
        final notifikasi = widget.rute == '/petugas/notifikasi';
        final dashboard = widget.rute == '/';
        final tema = Theme.of(context);
        return KontenWarga(
          children: [
            JudulHalamanWarga(
              judul: dashboard
                  ? 'Dashboard Petugas'
                  : notifikasi
                  ? 'Notifikasi Penugasan'
                  : 'Jadwal Pengangkutan',
              deskripsi: dashboard
                  ? 'Halo, ${widget.akun.nama}. Pantau jadwal pengangkutan dan atur slot ketersediaan Anda.'
                  : notifikasi
                  ? 'Buka penugasan untuk membaca pemberitahuannya.'
                  : 'Waktu, lokasi, dan status pekerjaan yang ditugaskan kepada Anda.',
              aksi: dashboard
                  ? FilledButton.icon(
                      onPressed: () => Navigator.pushNamed<void>(
                        context,
                        '/petugas/ketersediaan',
                      ),
                      icon: const Icon(Icons.event_available_outlined),
                      label: const Text('Ketersediaan Saya'),
                    )
                  : null,
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(semanticsLabel: 'Memuat jadwal')
            else if (snapshot.hasError)
              KeadaanGlow(
                judul: 'Jadwal belum dapat dimuat',
                pesan: 'Muat ulang untuk mencoba kembali.',
                icon: Icons.error_outline,
                aksi: OutlinedButton(
                  onPressed: _muatUlang,
                  child: const Text('Muat ulang'),
                ),
              )
            else ...[
              if (dashboard) ...[
                KisiGlow(
                  lebarMinimum: 142,
                  children: [
                    KartuRingkasanGlow(
                      label: 'Tugas aktif',
                      angka: aktif,
                      icon: Icons.local_shipping_outlined,
                      onTap: () async {
                        await Navigator.pushNamed<void>(
                          context,
                          '/petugas/jadwal',
                        );
                        if (mounted) _muatUlang();
                      },
                    ),
                    KartuRingkasanGlow(
                      label: 'Selesai',
                      angka: jadwal.length - aktif,
                      icon: Icons.task_alt,
                      onTap: () async {
                        await Navigator.pushNamed<void>(
                          context,
                          '/petugas/jadwal',
                        );
                        if (mounted) _muatUlang();
                      },
                    ),
                    KartuRingkasanGlow(
                      label: 'Belum dibaca',
                      angka: baru,
                      icon: Icons.notifications_outlined,
                      aksenJingga: true,
                      onTap: () async {
                        await Navigator.pushNamed<void>(
                          context,
                          '/petugas/notifikasi',
                        );
                        if (mounted) _muatUlang();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text('Jadwal Pengangkutan', style: tema.textTheme.titleLarge),
                const SizedBox(height: 12),
              ],
              if (jadwal.isEmpty)
                KeadaanGlow(
                  judul: notifikasi
                      ? 'Belum ada notifikasi penugasan'
                      : 'Belum ada penugasan',
                  pesan: 'Penugasan akan muncul setelah Admin menetapkan jadwal untuk Anda.',
                  icon: notifikasi
                      ? Icons.notifications_none
                      : Icons.event_busy_outlined,
                )
              else
                KisiGlow(
                  kolomMaksimal: 2,
                  lebarMinimum: 375,
                  children: [
                    for (final tugas in jadwal)
                      _kartuTugas(context, tugas, notifikasi),
                  ],
                ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: snapshot.connectionState == ConnectionState.waiting
                    ? null
                    : _muatUlang,
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang jadwal'),
              ),
            ),
          ],
        );
      },
    ),
  );
  }

  Widget _kartuTugas(
    BuildContext context,
    PenugasanPetugas tugas,
    bool notifikasi,
  ) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final aksiBerikutnya = switch (tugas.jadwal.status) {
      'Terjadwal' => 'Tindakan berikutnya: Check-in saat tiba di lokasi',
      'Dikerjakan' =>
        tugas.peranTugas == 'Koordinator'
            ? 'Tindakan berikutnya: Catat progres atau selesaikan pengangkutan'
            : 'Tindakan berikutnya: Catat progres pengangkutan',
      _ => 'Pengangkutan telah selesai',
    };
    return PanelGlow(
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
                tugas.kodeLaporan,
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              LabelGlow(tugas.jadwal.status),
              if (tugas.belumDibaca) const LabelGlow('Belum dibaca'),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                _waktuJadwal(tugas.jadwal),
                style: tema.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${tugas.kecamatan} · ${tugas.lokasi}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.bodySmall,
              ),
              Text(
                'Peran tim: ${tugas.peranTugas} · $aksiBerikutnya',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: skema.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Divider(height: 1),
          FilledButton.tonalIcon(
            onPressed: () => _buka(tugas.jadwal.id),
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: Text(notifikasi ? 'Buka penugasan' : 'Lihat detail'),
          ),
        ],
      ),
    );
  }
}

class _DetailPenugasan extends StatefulWidget {
  const _DetailPenugasan({required this.akun, required this.idJadwal});

  final AkunAktif akun;
  final int idJadwal;

  @override
  State<_DetailPenugasan> createState() => _DetailPenugasanState();
}

class _DetailPenugasanState extends State<_DetailPenugasan> {
  late var _detail = _ambil();
  bool _checkInAktif = false;

  Future<
    ({
      PenugasanPetugas tugas,
      List<Map<String, Object?>> tim,
      List<AktivitasPengangkutan> aktivitas,
    })?
  >
  _ambil() => DatabaseHelper.instance.bukaPenugasanPetugas(
    idPetugas: widget.akun.id,
    idJadwal: widget.idJadwal,
  );

  Future<void> _checkIn() async {
    if (_checkInAktif || !identical(SesiAkun.aktif, widget.akun)) return;
    setState(() => _checkInAktif = true);
    var pesan = 'Check-in tersimpan. Pengangkutan sedang dikerjakan.';
    try {
      await DatabaseHelper.instance.simpanAktivitasPengangkutan(
        idJadwal: widget.idJadwal,
        idPetugas: widget.akun.id,
        tahap: TahapPengangkutan.mulai,
        kunciKirim: 'check-in',
      );
    } on GalatJadwal catch (e) {
      pesan = e.pesan;
    } catch (_) {
      pesan = 'Check-in belum tersimpan. Coba lagi.';
    }
    if (!mounted) return;
    setState(() {
      _checkInAktif = false;
      _detail = _ambil();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  Future<void> _bukaForm(TahapPengangkutan tahap) async {
    final tersimpan = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FormAktivitas(
        akun: widget.akun,
        idJadwal: widget.idJadwal,
        tahap: tahap,
      ),
    );
    if (!mounted) return;
    final detail = _ambil();
    setState(() {
      _detail = detail;
    });
    if (tersimpan == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Aktivitas tersimpan.')));
    }
  }

  Future<void> _bukaSelesaikan(PenugasanPetugas tugas) async {
    final selesai = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => HalamanSelesaiPengangkutan(
          akun: widget.akun,
          idJadwal: widget.idJadwal,
          kodeLaporan: tugas.kodeLaporan,
          lokasiTugas: '${tugas.kecamatan} · ${tugas.lokasi}',
        ),
      ),
    );
    if (!mounted) return;
    final detail = _ambil();
    setState(() {
      _detail = detail;
    });
    if (selesai == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengangkutan selesai dan bukti foto tersimpan.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => KerangkaPeran(
    peran: PeranAkun.petugas,
    ruteAktif: '/petugas/jadwal',
    menu: const {'/': 'Dashboard'},
    child: FutureBuilder(
      future: _detail,
      builder: (context, snapshot) {
        final detail = snapshot.data;
        final tugas = detail?.tugas;
        return KontenWarga(
          children: [
            JudulHalamanWarga(
              judul: 'Detail Penugasan',
              deskripsi: tugas?.kodeLaporan,
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator()
            else if (snapshot.hasError)
              const Text(
                'Detail penugasan belum dapat dimuat. Kembali dan buka lagi.',
              )
            else if (detail == null || tugas == null)
              const Text(
                'Jadwal ini sudah berubah atau tidak ditugaskan kepada akun Anda.',
              )
            else ...[
              LayoutBuilder(
                builder: (context, batas) {
                  final kartuTindakan = _KartuJadwal(
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LabelGlow(tugas.jadwal.status),
                          LabelGlow(
                            tugas.peranTugas,
                            icon: tugas.peranTugas == 'Koordinator'
                                ? Icons.star_outline
                                : Icons.person_outline,
                          ),
                        ],
                      ),
                      Text(
                        _waktuJadwal(tugas.jadwal),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (tugas.jadwal.status == 'Terjadwal')
                            FilledButton.icon(
                              onPressed: _checkInAktif ? null : _checkIn,
                              icon: const Icon(Icons.play_arrow),
                              label: Text(
                                _checkInAktif
                                    ? 'Menyimpan…'
                                    : TahapPengangkutan.mulai.aksi,
                              ),
                            ),
                          if (tugas.jadwal.status == 'Dikerjakan') ...[
                            FilledButton.icon(
                              onPressed: () =>
                                  _bukaForm(TahapPengangkutan.tanggapan),
                              icon: const Icon(Icons.image_outlined),
                              label: Text(TahapPengangkutan.tanggapan.aksi),
                            ),
                            if (tugas.peranTugas == 'Koordinator')
                              OutlinedButton.icon(
                                onPressed: () => _bukaSelesaikan(tugas),
                                icon: const Icon(Icons.task_alt),
                                label: Text(TahapPengangkutan.selesai.aksi),
                              ),
                          ],
                        ],
                      ),
                    ],
                  );
                  final kartuLokasi = _KartuJadwal(
                    children: [
                      Text(
                        'Lokasi pengangkutan',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      SelectableText('${tugas.kecamatan} · ${tugas.lokasi}'),
                      SizedBox(
                        height: batas.maxWidth < 760 ? 224 : 300,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: PetaLaporan(
                            pusatAwal: LatLng(tugas.latitude, tugas.longitude),
                            titik: LatLng(tugas.latitude, tugas.longitude),
                          ),
                        ),
                      ),
                      SelectableText(
                        '${tugas.latitude.toStringAsFixed(6)}, '
                        '${tugas.longitude.toStringAsFixed(6)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      SelectableText(tugas.deskripsi),
                    ],
                  );
                  final kartuTim = _KartuJadwal(
                    children: [
                      Text(
                        'Tim penugasan',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final orang in detail.tim)
                        Text('${orang['peran_tugas']} · ${orang['nama']}'),
                      if (tugas.catatan.isNotEmpty)
                        SelectableText('Catatan tugas · ${tugas.catatan}'),
                    ],
                  );
                  if (batas.maxWidth >= 920) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 18,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              kartuLokasi,
                              for (final aktivitas in detail.aktivitas)
                                KartuAktivitasPengangkutan(
                                  aktivitas: aktivitas,
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [kartuTindakan, kartuTim],
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      kartuTindakan,
                      kartuLokasi,
                      kartuTim,
                      for (final aktivitas in detail.aktivitas)
                        KartuAktivitasPengangkutan(aktivitas: aktivitas),
                    ],
                  );
                },
              ),
            ],
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Kembali ke jadwal'),
            ),
          ],
        );
      },
    ),
  );
}
class _FormAktivitas extends StatefulWidget {
  const _FormAktivitas({
    required this.akun,
    required this.idJadwal,
    required this.tahap,
  });

  final AkunAktif akun;
  final int idJadwal;
  final TahapPengangkutan tahap;

  @override
  State<_FormAktivitas> createState() => _FormAktivitasState();
}

class _FormAktivitasState extends State<_FormAktivitas> {
  final _catatan = TextEditingController();
  final _foto = <FotoLaporan>[];
  final _kunci =
      '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
  bool _sibuk = false;
  String? _galat;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _tambahFoto() async {
    if (_sibuk || _foto.length >= 3) return;
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final hasil = await const LayananFoto().pilihFoto(
        kapasitasTersisa: 3 - _foto.length,
      );
      if (mounted) setState(() => _foto.addAll(hasil));
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _galat = 'Foto belum dapat dibuka. Pilih ulang berkas.');
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _simpan() async {
    if (_sibuk || !identical(SesiAkun.aktif, widget.akun)) return;
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      await DatabaseHelper.instance.simpanAktivitasPengangkutan(
        idJadwal: widget.idJadwal,
        idPetugas: widget.akun.id,
        tahap: widget.tahap,
        catatan: _catatan.text,
        kunciKirim: _kunci,
        foto: _foto,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on GalatJadwal catch (e) {
      if (mounted) setState(() => _galat = e.pesan);
    } catch (_) {
      if (mounted) {
        setState(() => _galat = 'Perubahan belum tersimpan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selesai = widget.tahap == TahapPengangkutan.selesai;
    final tanggapan = widget.tahap == TahapPengangkutan.tanggapan;
    return PopScope(
      canPop: !_sibuk,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.tahap.aksi),
        content: SizedBox(
          width: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                selesai
                    ? 'Tambahkan 1–3 foto bukti penyelesaian, masing-masing maksimal 2 MB.'
                    : 'Tambahkan 1–3 foto kondisi pengangkutan saat ini, masing-masing maksimal 2 MB.',
              ),
              for (var i = 0; i < _foto.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_foto[i].namaBerkas),
                  trailing: IconButton(
                    onPressed: _sibuk
                        ? null
                        : () => setState(() => _foto.removeAt(i)),
                    tooltip: 'Hapus foto',
                    icon: const Icon(Icons.close),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _sibuk || _foto.length >= 3 ? null : _tambahFoto,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                  selesai ? 'Tambah foto bukti' : 'Tambah foto progres',
                ),
              ),
              TextField(
                controller: _catatan,
                enabled: !_sibuk,
                maxLength: 2000,
                maxLines: selesai ? 4 : 2,
                decoration: InputDecoration(
                  labelText: tanggapan
                      ? 'Keterangan foto (opsional)'
                      : 'Catatan penyelesaian',
                ),
              ),
              if (_galat case final pesan?)
                Text(
                  pesan,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sibuk ? null : () => Navigator.maybePop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _sibuk ? null : _simpan,
            child: Text(
              _sibuk
                  ? 'Memproses…'
                  : tanggapan
                  ? 'Kirim Foto Progres'
                  : 'Simpan',
            ),
          ),
        ],
      ),
    );
  }
}

class KartuAktivitasPengangkutan extends StatelessWidget {
  const KartuAktivitasPengangkutan({super.key, required this.aktivitas});

  final AktivitasPengangkutan aktivitas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final fotoProgres = aktivitas.fotoProgres;
    final judul = fotoProgres ? 'Foto progres' : aktivitas.tahap;
    return _KartuJadwal(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            CircleAvatar(
              radius: 19,
              foregroundColor: tema.colorScheme.onPrimaryContainer,
              backgroundColor: tema.colorScheme.primaryContainer,
              child: Icon(
                fotoProgres
                    ? Icons.photo_camera_outlined
                    : Icons.check_circle_outline,
                size: 19,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    '$judul · ${aktivitas.petugas}',
                    style: tema.textTheme.titleMedium,
                  ),
                  Text(
                    waktuWibWarga(aktivitas.waktuUtc),
                    style: tema.textTheme.bodySmall,
                  ),
                  if (aktivitas.catatan.trim().isNotEmpty)
                    SelectableText(aktivitas.catatan),
                ],
              ),
            ),
          ],
        ),
        if (aktivitas.foto.isNotEmpty)
          KisiGlow(
            lebarMinimum: aktivitas.buktiSelesai ? 240 : 170,
            children: [
              for (final foto in aktivitas.foto)
                _kartuFotoAktivitas(context, foto),
            ],
          ),
      ],
    );
  }

  Widget _kartuFotoAktivitas(
    BuildContext context,
    FotoAktivitasPengangkutan foto,
  ) {
    final tema = Theme.of(context);
    final berstempel = aktivitas.buktiSelesai && foto.detail != null;
    final info = berstempel ? KeteranganFoto.dari(foto.detail!) : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _lihatFoto(context, foto),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (berstempel)
              FotoBuktiBerstempel(
                foto: foto.detail!,
                kodeLaporan: aktivitas.kodeLaporan,
                tinggi: 196,
                cacheWidth: 640,
              )
            else
              Image.memory(
                Uint8List.fromList(foto.bytes),
                height: 116,
                fit: BoxFit.cover,
                cacheWidth: 360,
                semanticLabel: foto.nama,
                errorBuilder: (_, error, stackTrace) => const SizedBox(
                  height: 116,
                  child: Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      const Icon(Icons.zoom_in_outlined, size: 19),
                      Expanded(
                        child: Text(
                          berstempel ? 'Bukti Selesai Pengangkutan' : foto.nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: berstempel ? tema.textTheme.titleSmall : null,
                        ),
                      ),
                    ],
                  ),
                  if (info != null) ...[
                    Text(info.waktu, style: tema.textTheme.bodySmall),
                    Text(info.koordinat, style: tema.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _lihatFoto(BuildContext context, FotoAktivitasPengangkutan foto) {
    final berstempel = aktivitas.buktiSelesai && foto.detail != null;
    final info = berstempel ? KeteranganFoto.dari(foto.detail!) : null;
    showDialog<void>(
      context: context,
      builder: (context) {
        final ukuran = MediaQuery.sizeOf(context);
        final tema = Theme.of(context);
        return AlertDialog(
          title: Text(
            aktivitas.fotoProgres
                ? 'Foto Progres Pengangkutan'
                : 'Bukti Penyelesaian · ${aktivitas.kodeLaporan}',
          ),
          content: SizedBox(
            width: (ukuran.width - 48).clamp(260, 680).toDouble(),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  if (berstempel)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: InteractiveViewer(
                        child: FotoBuktiBerstempel(
                          foto: foto.detail!,
                          kodeLaporan: aktivitas.kodeLaporan,
                          tinggi: (ukuran.height * .42)
                              .clamp(200, 380)
                              .toDouble(),
                          fit: BoxFit.contain,
                          lengkap: true,
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: (ukuran.height * .48).clamp(180, 420).toDouble(),
                      child: InteractiveViewer(
                        child: Image.memory(
                          Uint8List.fromList(foto.bytes),
                          fit: BoxFit.contain,
                          errorBuilder: (_, error, stackTrace) => const Center(
                            child: Text('Foto tidak dapat ditampilkan.'),
                          ),
                        ),
                      ),
                    ),
                  if (info != null) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        LabelGlow(info.sumber),
                        LabelGlow(aktivitas.kodeLaporan, icon: Icons.tag),
                      ],
                    ),
                    Text(
                      'Waktu pengambilan: ${info.waktu}',
                      style: tema.textTheme.bodySmall,
                    ),
                    Text(
                      'Koordinat pengambilan: ${info.koordinat}',
                      style: tema.textTheme.bodySmall,
                    ),
                    Text(
                      'Keterangan lokasi: ${info.keterangan}',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (berstempel)
              TombolUnduhFotoBukti(
                foto: foto.detail!,
                kodeLaporan: aktivitas.kodeLaporan,
                labelTambahan: 'selesai',
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }
}

class _KartuJadwal extends StatelessWidget {
  const _KartuJadwal({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      ),
    ),
  );
}