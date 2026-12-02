import 'dart:typed_data';

import 'unduh_foto_bukti_stub.dart'
    if (dart.library.js_interop) 'unduh_foto_bukti_web.dart'
    as impl;

/// Hasil operasi penyimpanan/unduhan file foto bukti berstempel.
typedef HasilSimpanUnduhan = ({String namaBerkas, String? jalurFile});

/// Kontrak pengunduh berkas agar bisa diganti saat pengujian.
typedef PengunduhBerkasFoto =
    Future<HasilSimpanUnduhan> Function({
      required Uint8List bytes,
      required String namaBerkas,
      String mimeType,
    });

/// Mengunduh file foto bukti berstempel ke perangkat pengguna
/// (browser download pada Web, file sementara pada platform non-web).
Future<HasilSimpanUnduhan> unduhBerkasFoto({
  required Uint8List bytes,
  required String namaBerkas,
  String mimeType = 'image/png',
}) => impl.unduhBerkasFotoImpl(
  bytes: bytes,
  namaBerkas: namaBerkas,
  mimeType: mimeType,
);
