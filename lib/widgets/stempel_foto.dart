import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/foto_laporan.dart';
import '../services/pembuat_foto_berstempel.dart';
import '../services/unduh_foto_bukti.dart';
import '../theme/app_theme.dart';
import 'kerangka_warga.dart' show waktuWibWarga;

/// Baris keterangan pengambilan foto. Dipakai untuk stempel di pratinjau,
/// detail laporan, dan generator file gambar berstempel saat diunduh.
class KeteranganFoto {
  const KeteranganFoto({
    required this.sumber,
    required this.waktu,
    required this.koordinat,
    required this.keterangan,
    required this.lokasiTersedia,
    required this.dariKamera,
    required this.alamatTersedia,
  });

  final String sumber;
  final String waktu;
  final String koordinat;
  final String keterangan;
  final bool lokasiTersedia;
  final bool dariKamera;
  final bool alamatTersedia;

  factory KeteranganFoto.dari(FotoLaporan foto) {
    final data = foto.metadata;
    if (data == null) {
      return const KeteranganFoto(
        sumber: 'Foto laporan lama',
        waktu: 'Waktu pengambilan tidak tercatat',
        koordinat: 'Lokasi pengambilan belum tersedia',
        keterangan: 'Keterangan lokasi tidak tersedia',
        lokasiTersedia: false,
        dariKamera: false,
        alamatTersedia: false,
      );
    }
    if (data.asal == AsalFoto.galeri) {
      return const KeteranganFoto(
        sumber: 'Galeri',
        waktu: 'Waktu pengambilan tidak tercatat (foto galeri)',
        koordinat: 'Lokasi pengambilan belum tersedia',
        keterangan: 'Keterangan lokasi tidak tersedia',
        lokasiTersedia: false,
        dariKamera: false,
        alamatTersedia: false,
      );
    }
    final akurasi = data.akurasiMeter;
    final alamat = data.keteranganLokasi?.trim();
    final alamatAda = data.lokasiTersedia && alamat != null && alamat.isNotEmpty;
    return KeteranganFoto(
      sumber: 'Kamera',
      waktu: data.diambilAtUtc == null
          ? 'Waktu pengambilan tidak tercatat'
          : waktuWibWarga(data.diambilAtUtc!),
      koordinat: data.lokasiTersedia
          ? '${data.latitude!.toStringAsFixed(6)}, '
                '${data.longitude!.toStringAsFixed(6)}'
                '${akurasi == null ? '' : ' (±${akurasi.round()} m)'}'
          : 'Lokasi pengambilan belum tersedia',
      keterangan: alamatAda ? alamat : 'Keterangan lokasi tidak tersedia',
      lokasiTersedia: data.lokasiTersedia,
      dariKamera: true,
      alamatTersedia: alamatAda,
    );
  }

  /// Menghasilkan baris teks metadata sebenarnya untuk panel stempel bawah
  /// (baik tampilan UI maupun file gambar PNG hasil unduhan).
  ///
  /// - Tidak pernah memakai waktu unggah sebagai waktu pengambilan.
  /// - Tidak pernah memakai pin sampah sebagai GPS kamera.
  /// - Jika [kodeLaporan] kosong/null (mis. draf Warga sebelum disimpan),
  ///   nomor GUB tidak ditampilkan.
  List<String> barisStempel({String? kodeLaporan, bool lengkap = true}) {
    final kode = kodeLaporan?.trim() ?? '';
    final punyaKode = kode.isNotEmpty;

    if (!dariKamera) {
      return <String>[
        punyaKode ? '$kode · $sumber' : sumber,
        waktu,
        if (lengkap) koordinat,
      ];
    }

    final barisUtama = punyaKode ? '$kode · $waktu' : waktu;
    if (!lokasiTersedia) {
      return <String>[barisUtama, 'Lokasi pengambilan belum tersedia'];
    }

    return <String>[
      barisUtama,
      koordinat,
      if (lengkap && alamatTersedia) keterangan,
    ];
  }
}

/// Foto bukti dengan panel metadata gelap berteks terang di BAWAH bidang foto
/// (di luar gambar) agar seluruh area bukti tetap terlihat utuh tanpa tertutup.
///
/// Teks panjang otomatis turun baris tanpa terpotong pada foto potret maupun
/// lanskap. Berkas foto asli pada [FotoLaporan.dataFoto] tetap tanpa stempel
/// untuk analisis Google Cloud Vision dan pemeriksaan kemiripan foto.
class FotoBuktiBerstempel extends StatelessWidget {
  const FotoBuktiBerstempel({
    super.key,
    required this.foto,
    this.kodeLaporan,
    this.tinggi,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.lengkap,
  });

  final FotoLaporan foto;

  /// Nomor laporan GUB (kosongkan/null saat masih draf Warga sebelum disimpan).
  final String? kodeLaporan;

  /// Tinggi opsional area foto saja (panel metadata selalu berada di bawahnya).
  final double? tinggi;
  final BoxFit fit;
  final int? cacheWidth;

  /// Paksa stempel lengkap/ringkas. Null: ditentukan lebar yang tersedia.
  final bool? lengkap;

  @override
  Widget build(BuildContext context) {
    final info = KeteranganFoto.dari(foto);
    final penuh = lengkap ?? MediaQuery.sizeOf(context).width >= 360;
    final baris = info.barisStempel(
      kodeLaporan: kodeLaporan,
      lengkap: penuh,
    );
    final gayaJudul = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
      height: 1.35,
      fontSize: penuh ? 12.5 : 11.5,
    );
    final gayaIsi = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: const Color(0xFFD6E2F5),
      height: 1.35,
      fontSize: penuh ? 12 : 11,
    );
    final labelSemantik = [
      if ((kodeLaporan ?? '').trim().isNotEmpty)
        'Foto bukti ${kodeLaporan!.trim()}.'
      else
        'Pratinjau foto bukti.',
      ...baris,
    ].join(' ');

    final gambar = ColoredBox(
      color: const Color(0xFF0A1220),
      child: SizedBox(
        width: double.infinity,
        height: tinggi,
        child: Image.memory(
          Uint8List.fromList(foto.dataFoto),
          fit: fit,
          cacheWidth: cacheWidth,
          excludeFromSemantics: true,
          errorBuilder: (_, error, stackTrace) => const SizedBox(
            height: 140,
            child: Center(
              child: Text(
                'Pratinjau tidak tersedia',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      image: true,
      label: labelSemantik,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          gambar,
          // Garis aksen tipis pemisah antara bidang foto dan panel metadata.
          SizedBox(
            height: 3,
            child: Row(
              children: const [
                Expanded(
                  flex: 2,
                  child: ColoredBox(color: AppTheme.jinggaBara),
                ),
                Expanded(
                  flex: 12,
                  child: ColoredBox(color: AppTheme.biruKobalt),
                ),
              ],
            ),
          ),
          // Panel metadata gelap di luar bidang foto; teks otomatis turun baris.
          ColoredBox(
            color: const Color(0xFF0E1726),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: penuh ? 12 : 10,
                vertical: penuh ? 10 : 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  for (var i = 0; i < baris.length; i++)
                    Text(
                      baris[i],
                      softWrap: true,
                      style: i == 0 ? gayaJudul : gayaIsi,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tombol bersama "Unduh Foto Bukti" yang menghasilkan satu file PNG berstempel
/// (foto di atas + panel metadata gelap di bawah) tepat saat ditekan.
class TombolUnduhFotoBukti extends StatefulWidget {
  const TombolUnduhFotoBukti({
    super.key,
    required this.foto,
    required this.kodeLaporan,
    this.labelTambahan,
    this.pengunduh,
  });

  final FotoLaporan foto;
  final String kodeLaporan;
  final String? labelTambahan;
  final PengunduhBerkasFoto? pengunduh;

  @override
  State<TombolUnduhFotoBukti> createState() => _TombolUnduhFotoBuktiState();
}

class _TombolUnduhFotoBuktiState extends State<TombolUnduhFotoBukti> {
  bool _mengunduh = false;

  Future<void> _unduh() async {
    if (_mengunduh) return;
    setState(() => _mengunduh = true);
    try {
      final hasil = await PembuatFotoBerstempel.buat(
        foto: widget.foto,
        kodeLaporan: widget.kodeLaporan,
        labelTambahan: widget.labelTambahan,
      );
      final simpan = await (widget.pengunduh ?? unduhBerkasFoto)(
        bytes: hasil.bytesPng,
        namaBerkas: hasil.namaBerkas,
        mimeType: 'image/png',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            simpan.jalurFile == null
                ? 'Foto bukti berstempel diunduh (${simpan.namaBerkas}).'
                : 'Foto bukti berstempel disimpan: ${simpan.namaBerkas}.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto bukti belum dapat diunduh. Coba lagi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _mengunduh = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    return FilledButton.icon(
      key: const ValueKey('unduh-foto-bukti'),
      style: FilledButton.styleFrom(
        backgroundColor: skema.primary,
        foregroundColor: skema.onPrimary,
        iconColor: skema.onPrimary,
      ),
      onPressed: _mengunduh ? null : _unduh,
      icon: _mengunduh
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.download_outlined, size: 18),
      label: Text(_mengunduh ? 'Menyiapkan…' : 'Unduh Foto Bukti'),
    );
  }
}
