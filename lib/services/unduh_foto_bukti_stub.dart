import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'unduh_foto_bukti.dart';

/// Implementasi penyimpanan file foto bukti berstempel pada platform non-web.
Future<HasilSimpanUnduhan> unduhBerkasFotoImpl({
  required Uint8List bytes,
  required String namaBerkas,
  String mimeType = 'image/png',
}) async {
  final dir = await Directory.systemTemp.createTemp('gub_bukti_');
  final berkas = File(p.join(dir.path, namaBerkas));
  await berkas.writeAsBytes(bytes, flush: true);
  return (namaBerkas: namaBerkas, jalurFile: berkas.path);
}
