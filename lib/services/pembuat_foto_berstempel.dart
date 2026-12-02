import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/foto_laporan.dart';
import '../widgets/stempel_foto.dart';

/// Hasil pembuatan file gambar PNG berstempel yang siap diunduh.
class HasilFotoBerstempel {
  const HasilFotoBerstempel({
    required this.bytesPng,
    required this.namaBerkas,
    required this.lebar,
    required this.tinggi,
    required this.tinggiFoto,
    required this.tinggiPanel,
    required this.barisMetadata,
  });

  final Uint8List bytesPng;
  final String namaBerkas;
  final int lebar;
  final int tinggi;
  final int tinggiFoto;
  final int tinggiPanel;
  final List<String> barisMetadata;
}

/// Menghasilkan satu file gambar PNG baru yang menggabungkan foto asli di atas
/// dan panel metadata gelap berteks terang di bawahnya (di luar bidang foto).
///
/// Dipanggil hanya saat pengguna mengunduh foto bukti; byte asli pada
/// [FotoLaporan.dataFoto] tetap tidak berubah (tanpa stempel) untuk Google
/// Cloud Vision dan pemeriksaan kemiripan foto.
class PembuatFotoBerstempel {
  PembuatFotoBerstempel._();

  static const ui.Color _warnaBingkaiFoto = ui.Color(0xFF0A1220);
  static const ui.Color _warnaPanelGelap = ui.Color(0xFF0E1726);
  static const ui.Color _warnaAksenBiru = ui.Color(0xFF002DBA);
  static const ui.Color _warnaAksenJingga = ui.Color(0xFFFD691F);
  static const ui.Color _warnaTeksUtama = ui.Color(0xFFFFFFFF);
  static const ui.Color _warnaTeksSekunder = ui.Color(0xFFD6E2F5);

  static String buatNamaBerkas({
    required FotoLaporan foto,
    String? kodeLaporan,
    String? labelTambahan,
  }) {
    final bersihKode = (kodeLaporan ?? '')
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final slot = foto.metadata?.slot;
    final bagian = <String>[
      'bukti',
      if (bersihKode.isNotEmpty) bersihKode,
      if (labelTambahan != null && labelTambahan.trim().isNotEmpty)
        labelTambahan.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
      else if (slot != null)
        'slot$slot',
    ];
    return '${bagian.join('_')}.png';
  }

  /// Membuat citra PNG berstempel dengan panel metadata berada di bawah foto.
  static Future<HasilFotoBerstempel> buat({
    required FotoLaporan foto,
    String? kodeLaporan,
    String? labelTambahan,
  }) async {
    final info = KeteranganFoto.dari(foto);
    final baris = info.barisStempel(kodeLaporan: kodeLaporan, lengkap: true);

    final bytesAsli = Uint8List.fromList(foto.dataFoto);
    final codec = await ui.instantiateImageCodec(bytesAsli);
    final frame = await codec.getNextFrame();
    final gambarAsli = frame.image;

    try {
      final lebarFoto = gambarAsli.width;
      final tinggiFoto = gambarAsli.height;

      // Pastikan lebar kanvas minimal 480 px agar teks stempel tetap mudah
      // dibaca pada foto kecil, tanpa mengubah proporsi foto asli.
      final lebarKanvas = math.max(lebarFoto, 480);
      final padX = (lebarKanvas * 0.032).clamp(16.0, 42.0);
      final padY = (lebarKanvas * 0.024).clamp(14.0, 32.0);
      final ukuranJudul = (lebarKanvas * 0.028).clamp(14.0, 30.0);
      final ukuranIsi = (lebarKanvas * 0.023).clamp(12.5, 24.0);
      final jarakBaris = (lebarKanvas * 0.011).clamp(6.0, 14.0);
      final lebarTeks = (lebarKanvas - padX * 2).clamp(200.0, double.infinity);

      final paragraf = <ui.Paragraph>[];
      var tinggiTeksTotal = 0.0;

      for (var i = 0; i < baris.length; i++) {
        final utama = i == 0;
        final builder = ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.left,
            fontSize: utama ? ukuranJudul : ukuranIsi,
            fontWeight: utama ? ui.FontWeight.w700 : ui.FontWeight.w500,
            height: 1.35,
          ),
        )
          ..pushStyle(
            ui.TextStyle(
              color: utama ? _warnaTeksUtama : _warnaTeksSekunder,
              fontSize: utama ? ukuranJudul : ukuranIsi,
              fontWeight: utama ? ui.FontWeight.w700 : ui.FontWeight.w500,
              height: 1.35,
            ),
          )
          ..addText(baris[i]);

        final p = builder.build()
          ..layout(ui.ParagraphConstraints(width: lebarTeks));
        paragraf.add(p);
        tinggiTeksTotal += p.height;
        if (i + 1 < baris.length) {
          tinggiTeksTotal += jarakBaris;
        }
      }

      const tinggiGarisAksen = 4.0;
      final tinggiPanel = (tinggiGarisAksen + padY * 2 + tinggiTeksTotal).ceil();
      final tinggiKanvas = tinggiFoto + tinggiPanel;

      final perekam = ui.PictureRecorder();
      final kanvas = ui.Canvas(
        perekam,
        ui.Rect.fromLTWH(0, 0, lebarKanvas.toDouble(), tinggiKanvas.toDouble()),
      );

      // 1. Latar area foto (terlihat hanya jika foto asli lebih sempit dari 480 px).
      kanvas.drawRect(
        ui.Rect.fromLTWH(0, 0, lebarKanvas.toDouble(), tinggiFoto.toDouble()),
        ui.Paint()..color = _warnaBingkaiFoto,
      );

      // 2. Gambar foto asli utuh di bagian atas tanpa tertutup stempel.
      final geserX = (lebarKanvas - lebarFoto) / 2.0;
      kanvas.drawImageRect(
        gambarAsli,
        ui.Rect.fromLTWH(0, 0, lebarFoto.toDouble(), tinggiFoto.toDouble()),
        ui.Rect.fromLTWH(geserX, 0, lebarFoto.toDouble(), tinggiFoto.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );

      // 3. Panel metadata gelap di bawah bidang foto.
      final awalPanelY = tinggiFoto.toDouble();
      kanvas.drawRect(
        ui.Rect.fromLTWH(
          0,
          awalPanelY,
          lebarKanvas.toDouble(),
          tinggiPanel.toDouble(),
        ),
        ui.Paint()..color = _warnaPanelGelap,
      );

      // 4. Garis aksen biru kobalt + ujung jingga di batas atas panel metadata.
      kanvas.drawRect(
        ui.Rect.fromLTWH(0, awalPanelY, lebarKanvas.toDouble(), tinggiGarisAksen),
        ui.Paint()..color = _warnaAksenBiru,
      );
      kanvas.drawRect(
        ui.Rect.fromLTWH(
          0,
          awalPanelY,
          (lebarKanvas * 0.14).clamp(48.0, 140.0),
          tinggiGarisAksen,
        ),
        ui.Paint()..color = _warnaAksenJingga,
      );

      // 5. Render setiap baris metadata terbungkus (wrapped) secara utuh.
      var posisiY = awalPanelY + tinggiGarisAksen + padY;
      for (var i = 0; i < paragraf.length; i++) {
        kanvas.drawParagraph(paragraf[i], ui.Offset(padX, posisiY));
        posisiY += paragraf[i].height + jarakBaris;
      }

      final gambar = perekam.endRecording();
      final hasilImg = await gambar.toImage(lebarKanvas, tinggiKanvas);
      try {
        final byteData = await hasilImg.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData == null) {
          throw StateError('Gagal mengodekan gambar bukti berstempel ke PNG.');
        }
        return HasilFotoBerstempel(
          bytesPng: byteData.buffer.asUint8List(),
          namaBerkas: buatNamaBerkas(
            foto: foto,
            kodeLaporan: kodeLaporan,
            labelTambahan: labelTambahan,
          ),
          lebar: lebarKanvas,
          tinggi: tinggiKanvas,
          tinggiFoto: tinggiFoto,
          tinggiPanel: tinggiPanel,
          barisMetadata: List<String>.unmodifiable(baris),
        );
      } finally {
        hasilImg.dispose();
        gambar.dispose();
      }
    } finally {
      gambarAsli.dispose();
      codec.dispose();
    }
  }
}
