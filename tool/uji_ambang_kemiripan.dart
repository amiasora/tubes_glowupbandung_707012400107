// Eksperimen penentuan ambang kemiripan foto (dHash 64 bit).
//
// Jalankan:
//   dart run tool/uji_ambang_kemiripan.dart "C:\Windows\Web\Wallpaper" [folder]
//
// Algoritma hash disalin dari lib/services/pemroses_foto_native.dart agar
// hasilnya sama dengan yang dipakai aplikasi: citra diubah ke 9x8 (rata-rata),
// grayscale, lalu 64 bit perbandingan piksel bertetangga.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

List<bool> dhash(img.Image gambar) {
  final kecil = img.grayscale(
    img.copyResize(
      gambar,
      width: 9,
      height: 8,
      interpolation: img.Interpolation.average,
    ),
  );
  return [
    for (var y = 0; y < 8; y++)
      for (var x = 0; x < 8; x++)
        kecil.getPixel(x, y).r > kecil.getPixel(x + 1, y).r,
  ];
}

int jarak(List<bool> a, List<bool> b) {
  var n = 0;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) n++;
  }
  return n;
}

img.Image lewatJpeg(img.Image g, int kualitas) =>
    img.decodeJpg(img.encodeJpg(g, quality: kualitas))!;

img.Image potong(img.Image g, double skala, double gx, double gy) {
  final w = (g.width * skala).round();
  final h = (g.height * skala).round();
  final x = ((g.width - w) * gx).round();
  final y = ((g.height - h) * gy).round();
  return img.copyCrop(g, x: x, y: y, width: w, height: h);
}

class Statistik {
  final nilai = <int>[];
  void tambah(int n) => nilai.add(n);
  String get ringkas {
    final urut = [...nilai]..sort();
    final rata = nilai.reduce((a, b) => a + b) / nilai.length;
    return 'n=${nilai.length} min=${urut.first} median=${urut[urut.length ~/ 2]} '
        'rata2=${rata.toStringAsFixed(1)} maks=${urut.last}';
  }
}

void main(List<String> argumen) {
  final akar = Directory(argumen.isEmpty ? r'C:\Windows\Web\Wallpaper' : argumen[0]);
  final berkas = akar
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.jpg'))
      .where((f) => f.lengthSync() > 300000)
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final asli = <img.Image>[];
  for (final f in berkas.take(5)) {
    final g = img.decodeJpg(f.readAsBytesSync());
    if (g == null) continue;
    // Skala seperti hasil kamera ponsel yang sudah dikompres aplikasi.
    asli.add(img.copyResize(g, width: 640, interpolation: img.Interpolation.average));
  }
  stdout.writeln('${asli.length} foto dasar');

  final salinan = <String, Statistik>{
    'JPEG ulang q=40 + 50% ukuran': Statistik(),
    'JPEG ulang q=20': Statistik(),
    'diperkecil 640 px + JPEG q=60': Statistik(),
    'kecerahan +12%': Statistik(),
    'sedikit tergeser (2% tepi)': Statistik(),
  };
  final sudut = <String, Statistik>{
    'geser kamera 10% (skala 90%)': Statistik(),
    'geser kamera 20% (skala 80%)': Statistik(),
    'zoom detail (skala 50%)': Statistik(),
    'putar 8 derajat + potong': Statistik(),
    'kiri vs kanan (skala 70%)': Statistik(),
  };
  final berbeda = Statistik();

  for (final g in asli) {
    final h = dhash(g);
    salinan['JPEG ulang q=40 + 50% ukuran']!.tambah(
      jarak(h, dhash(lewatJpeg(img.copyResize(g, width: g.width ~/ 2), 40))),
    );
    salinan['JPEG ulang q=20']!.tambah(jarak(h, dhash(lewatJpeg(g, 20))));
    salinan['diperkecil 640 px + JPEG q=60']!.tambah(
      jarak(h, dhash(lewatJpeg(img.copyResize(g, width: 640), 60))),
    );
    salinan['kecerahan +12%']!.tambah(
      jarak(h, dhash(img.adjustColor(img.Image.from(g), brightness: 1.12))),
    );
    salinan['sedikit tergeser (2% tepi)']!.tambah(
      jarak(h, dhash(potong(g, .96, .5, .5))),
    );

    sudut['geser kamera 10% (skala 90%)']!.tambah(
      jarak(dhash(potong(g, .9, 0, .5)), dhash(potong(g, .9, 1, .5))),
    );
    sudut['geser kamera 20% (skala 80%)']!.tambah(
      jarak(dhash(potong(g, .8, 0, .5)), dhash(potong(g, .8, 1, .5))),
    );
    sudut['zoom detail (skala 50%)']!.tambah(
      jarak(h, dhash(potong(g, .5, .5, .5))),
    );
    final putar = img.copyRotate(g, angle: 8, interpolation: img.Interpolation.average);
    sudut['putar 8 derajat + potong']!.tambah(
      jarak(h, dhash(potong(putar, .75, .5, .5))),
    );
    sudut['kiri vs kanan (skala 70%)']!.tambah(
      jarak(dhash(potong(g, .7, 0, .3)), dhash(potong(g, .7, 1, .7))),
    );
  }
  for (var i = 0; i < asli.length; i++) {
    for (var j = i + 1; j < asli.length; j++) {
      berbeda.tambah(jarak(dhash(asli[i]), dhash(asli[j])));
    }
  }

  stdout.writeln('\n== Salinan (harus terdeteksi mirip) ==');
  salinan.forEach((k, v) => stdout.writeln('$k: ${v.ringkas}'));
  stdout.writeln('\n== Sudut/jarak berbeda, objek sama (harus lolos) ==');
  sudut.forEach((k, v) => stdout.writeln('$k: ${v.ringkas}'));
  stdout.writeln('\n== Foto berbeda sama sekali ==');
  stdout.writeln(berbeda.ringkas);

  final maksSalinan = salinan.values.expand((s) => s.nilai).reduce(math.max);
  final minSudut = sudut.values.expand((s) => s.nilai).reduce(math.min);
  stdout.writeln('\nMaks jarak salinan  : $maksSalinan');
  stdout.writeln('Min jarak sudut beda: $minSudut');
  stdout.writeln('Ambang aman berada di antara keduanya.');
}
