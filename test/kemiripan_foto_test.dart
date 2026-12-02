import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';

/// Membuat citra uji bergaya adegan luar ruang (langit, bangunan, trotoar, dan
/// tumpukan sampah) dari tiga sudut berbeda agar dHash dapat diuji secara
/// realistis tanpa bergantung pada berkas eksternal.
img.Image _buatAdegan({
  required int lebar,
  required int tinggi,
  required double sudut,
  required double zoom,
  int geserX = 0,
}) {
  final gambar = img.Image(width: lebar, height: tinggi);
  for (var y = 0; y < tinggi; y++) {
    final ny = y / tinggi;
    for (var x = 0; x < lebar; x++) {
      final nx = ((x + geserX) / lebar - 0.5) / zoom + 0.5;
      int r, g, b;

      if (ny < 0.35 + 0.08 * math.sin((nx + sudut) * math.pi)) {
        // Langit & siluet bangunan kota
        final blok = ((nx * 7 + sudut * 3).floor()).abs() % 3;
        final batasAtap = 0.22 + blok * 0.05;
        if (ny < batasAtap) {
          r = (145 + ny * 80).round();
          g = (185 + ny * 50).round();
          b = (230 - ny * 20).round();
        } else {
          r = 90 + blok * 25;
          g = 98 + blok * 20;
          b = 112 + blok * 15;
        }
      } else if (ny < 0.62) {
        // Trotoar & tepi jalan dengan tekstur batu
        final pola = (((nx * 18).floor() + (ny * 12).floor()) % 2 == 0) ? 14 : 0;
        r = 128 + pola;
        g = 126 + pola;
        b = 122 + pola;
      } else {
        // Aspal jalan
        r = 62;
        g = 66;
        b = 72;
      }

      // Tumpukan sampah (kantong hitam, plastik biru, kardus cokelat, botol hijau)
      final pusatX = 0.52 - sudut * 0.22;
      final pusatY = 0.66 - (zoom - 1.0) * 0.08;
      final dx = (nx - pusatX) / (0.26 * zoom);
      final dy = (ny - pusatY) / (0.18 * zoom);
      if (dx * dx + dy * dy < 1.0) {
        final sektor = ((dx * 4).floor() + (dy * 3).floor()).abs() % 4;
        switch (sektor) {
          case 0:
            r = 28;
            g = 32;
            b = 38;
          case 1:
            r = 45;
            g = 110;
            b = 205;
          case 2:
            r = 175;
            g = 132;
            b = 82;
          default:
            r = 215;
            g = 218;
            b = 210;
        }
      }

      gambar.setPixelRgb(
        x,
        y,
        r.clamp(0, 255),
        g.clamp(0, 255),
        b.clamp(0, 255),
      );
    }
  }
  return gambar;
}

void main() {
  test(
    'deteksi foto identik dan salinan dikompresi ulang lewat dHash 64-bit',
    () async {
      final adegan = _buatAdegan(lebar: 480, tinggi: 360, sudut: 0.0, zoom: 1.0);
      final asliJpg = Uint8List.fromList(img.encodeJpg(adegan, quality: 92));
      final kompresUlang = Uint8List.fromList(
        img.encodeJpg(
          img.copyResize(adegan, width: 320),
          quality: 35,
        ),
      );
      final kecerahan = Uint8List.fromList(
        img.encodeJpg(
          img.adjustColor(img.Image.from(adegan), brightness: 1.12),
          quality: 60,
        ),
      );

      final foto1 = await PemeriksaanFoto.siapkan(
        namaBerkas: 'asli.jpg',
        bytes: asliJpg,
      );
      final fotoIdentik = await PemeriksaanFoto.siapkan(
        namaBerkas: 'identik.jpg',
        bytes: asliJpg,
      );
      final fotoKompres = await PemeriksaanFoto.siapkan(
        namaBerkas: 'kompres.jpg',
        bytes: kompresUlang,
      );
      final fotoCerah = await PemeriksaanFoto.siapkan(
        namaBerkas: 'cerah.jpg',
        bytes: kecerahan,
      );

      expect(foto1.hash, isNot(fotoKompres.hash));

      final hasilIdentik = await PemeriksaanFoto.bandingkan([
        foto1,
        fotoIdentik,
      ]);
      expect(hasilIdentik.single.identik, isTrue);
      expect(PemeriksaanFoto.terlaluMirip(hasilIdentik.single), isTrue);

      final hasilSalinan = await PemeriksaanFoto.bandingkan([
        foto1,
        fotoKompres,
        fotoCerah,
      ]);
      for (final pasangan in hasilSalinan) {
        expect(
          pasangan.jarakPola,
          lessThanOrEqualTo(PemeriksaanFoto.ambangMiripBit),
          reason:
              'Salinan terkompresi/cerah harus terdeteksi (jarak=${pasangan.jarakPola})',
        );
        expect(PemeriksaanFoto.terlaluMirip(pasangan), isTrue);
      }
    },
  );

  test(
    'tiga jepretan objek sampah yang sama dari jarak/sudut berbeda tetap lolos',
    () async {
      // Slot 1: area dari jarak jauh
      final jauh = _buatAdegan(lebar: 480, tinggi: 360, sudut: 0.0, zoom: 1.0);
      // Slot 2: sudut lain dari samping
      final samping = _buatAdegan(
        lebar: 480,
        tinggi: 360,
        sudut: 0.9,
        zoom: 1.15,
        geserX: 70,
      );
      // Slot 3: detail sampah dari dekat
      final detail = _buatAdegan(
        lebar: 480,
        tinggi: 360,
        sudut: -0.7,
        zoom: 2.2,
        geserX: -40,
      );

      final foto1 = await PemeriksaanFoto.siapkan(
        namaBerkas: 'jauh.jpg',
        bytes: Uint8List.fromList(img.encodeJpg(jauh, quality: 88)),
      );
      final foto2 = await PemeriksaanFoto.siapkan(
        namaBerkas: 'samping.jpg',
        bytes: Uint8List.fromList(img.encodeJpg(samping, quality: 88)),
      );
      final foto3 = await PemeriksaanFoto.siapkan(
        namaBerkas: 'detail.jpg',
        bytes: Uint8List.fromList(img.encodeJpg(detail, quality: 88)),
      );

      final pasangan = await PemeriksaanFoto.bandingkan([foto1, foto2, foto3]);
      expect(pasangan.length, 3);
      for (final item in pasangan) {
        expect(item.identik, isFalse);
        expect(
          item.jarakPola,
          greaterThan(PemeriksaanFoto.ambangMiripBit),
          reason:
              'Pasangan ${item.pertama}-${item.kedua} dari sudut berbeda '
              'seharusnya tidak dianggap mirip (jarak=${item.jarakPola})',
        );
        expect(PemeriksaanFoto.terlaluMirip(item), isFalse);
      }
    },
  );

  test(
    'foto kamera > 2 MB tetap dikompres di bawah 2 MB walau memiliki EXIF',
    () async {
      final besar = img.Image(width: 2000, height: 1500);
      final acak = math.Random(42);
      for (var y = 0; y < besar.height; y += 2) {
        for (var x = 0; x < besar.width; x += 2) {
          final r = acak.nextInt(256);
          final g = acak.nextInt(256);
          final b = acak.nextInt(256);
          besar.setPixelRgb(x, y, r, g, b);
          besar.setPixelRgb(x + 1, y, r, g, b);
          besar.setPixelRgb(x, y + 1, r, g, b);
          besar.setPixelRgb(x + 1, y + 1, r, g, b);
        }
      }
      besar.exif.exifIfd[0x9003] = '2026:12:01 10:15:00';
      final bytesBesar = Uint8List.fromList(img.encodeJpg(besar, quality: 97));
      expect(bytesBesar.length, greaterThan(FotoLaporan.maksimumUkuranByte));
      expect(bytesBesar.length, lessThanOrEqualTo(12 * 1000 * 1000));

      final siap = await PemeriksaanFoto.siapkan(
        namaBerkas: 'kamera_besar.jpg',
        bytes: bytesBesar,
        batasMasukanByte: 12 * 1000 * 1000,
      );
      expect(siap.ukuranByte, lessThanOrEqualTo(FotoLaporan.maksimumUkuranByte));
    },
  );
}
