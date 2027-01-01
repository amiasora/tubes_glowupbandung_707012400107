import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:tubes_glowupbandung_707012400107/config/api_config.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/models/titik_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/verifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/klarifikasi_warga.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _buatJpg(int seed) {
  final g = img.Image(width: 120, height: 90);
  for (var y = 0; y < 90; y++) {
    for (var x = 0; x < 120; x++) {
      final v = ((math.sin((x + seed * 15) / 7.0) + 1) * 120).round();
      g.setPixelRgb(x, y, v % 256, (255 - v) % 256, (x + y + seed * 40) % 256);
    }
  }
  return Uint8List.fromList(img.encodeJpg(g, quality: 85));
}

class _LayananFotoMock extends LayananFoto {
  const _LayananFotoMock(this.hasil);
  final List<FotoLaporan> hasil;

  @override
  Future<List<FotoLaporan>> pilihFoto({int kapasitasTersisa = 3}) async =>
      hasil.take(kapasitasTersisa).toList(growable: false);
}

Map<String, Object?> _buatDetailLaporanJson({
  required String kode,
  required int versi,
  required String status,
  bool adaBalasanBelumDitinjau = false,
  bool menungguBalasanWarga = false,
  Map<String, Object?>? keputusanTerakhir,
  Map<String, Object?>? permintaanAktif,
  List<Map<String, Object?>> riwayatVerifikasi = const [],
  List<Map<String, Object?>> klarifikasi = const [],
  double lat = -6.917474,
  double lon = 107.609810,
  String kecamatan = 'Sumur Bandung',
  String patokan = 'Depan Braga Citywalk',
  String alamat = 'Braga, Kec. Sumur Bandung, Kota Bandung',
}) => {
  'data': {
    'id': 5,
    'kode_laporan': kode,
    'versi': versi,
    'status': status,
    'kategori_id': 6,
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'deskripsi': 'Tumpukan sampah uji Tahap 5B.',
    'pelapor': {'id': 1, 'name': 'Warga Demo GUB'},
    'lokasi': {
      'latitude': lat,
      'longitude': lon,
      'kecamatan': kecamatan,
      'patokan': patokan,
      'alamat': alamat,
      'metode_lokasi': 'peta',
      'waktu_konfirmasi_lokasi_utc': '2026-12-15T10:00:00Z',
    },
    'created_at': '2026-12-15T10:05:00Z',
    'ada_balasan_belum_ditinjau': adaBalasanBelumDitinjau,
    'menunggu_balasan_warga': menungguBalasanWarga,
    'keputusan_terakhir': keputusanTerakhir,
    'permintaan_klarifikasi_aktif': permintaanAktif,
    'riwayat_verifikasi': riwayatVerifikasi,
    'klarifikasi': klarifikasi,
    'jenis_sampah': [
      {'id': 10, 'nama': 'Plastik', 'aktif': true},
    ],
    'foto': [
      {
        'slot': 1,
        'original_name': 'awal1.jpg',
        'mime_type': 'image/jpeg',
        'url': '/api/media/$kode/1',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 2,
        'original_name': 'awal2.jpg',
        'mime_type': 'image/jpeg',
        'url': '/api/media/$kode/2',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 3,
        'original_name': 'awal3.jpg',
        'mime_type': 'image/jpeg',
        'url': '/api/media/$kode/3',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
    ],
  },
};

void main() {
  setUp(() {
    SesiAkun.keluar();
    GubApiConfig.resetBaseUrl();
  });

  tearDown(() {
    SesiAkun.keluar();
    GubApiConfig.resetBaseUrl();
  });

  test(
    'Admin: antrean Baru vs balasan_belum_ditinjau=1, 3 keputusan, dan 409 muat ulang tanpa kirim ulang otomatis',
    () async {
      final fotoBytes = _buatJpg(1);
      final verifikasiPayloads = <Map<String, dynamic>>[];
      var jumlahPostVerifikasi = 0;
      var jumlahGetDetail = 0;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/laporan') {
          expect(req.headers['Authorization'], 'Bearer token-admin-5b');
          if (req.url.queryParameters['balasan_belum_ditinjau'] == '1') {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'id': 5,
                    'kode_laporan': 'GUB-000005',
                    'status': 'Menunggu klarifikasi',
                    'kategori_nama_snapshot': 'Tumpukan sampah',
                    'lokasi': {
                      'kecamatan': 'Sumur Bandung',
                      'patokan': 'Depan Braga',
                    },
                    'created_at': '2026-12-15T10:05:00Z',
                    'ada_balasan_belum_ditinjau': true,
                    'menunggu_balasan_warga': false,
                    'versi': 2,
                  },
                  // Laporan yang masih menunggu jawaban Warga tidak boleh lolos ke balasan siap ditinjau
                  {
                    'id': 6,
                    'kode_laporan': 'GUB-000006',
                    'status': 'Menunggu klarifikasi',
                    'kategori_nama_snapshot': 'Tumpukan sampah',
                    'lokasi': {
                      'kecamatan': 'Coblong',
                      'patokan': 'Dekat Dago',
                    },
                    'created_at': '2026-12-15T10:06:00Z',
                    'ada_balasan_belum_ditinjau': false,
                    'menunggu_balasan_warga': true,
                    'versi': 2,
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          expect(req.url.queryParameters['status'], 'Baru');
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 5,
                  'kode_laporan': 'GUB-000005',
                  'status': 'Baru',
                  'kategori_nama_snapshot': 'Tumpukan sampah',
                  'lokasi': {'kecamatan': 'Sumur Bandung', 'patokan': 'Braga'},
                  'created_at': '2026-12-15T10:05:00Z',
                  'versi': 1,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path == '/api/admin/laporan/GUB-000005' &&
            req.method == 'GET') {
          jumlahGetDetail++;
          return http.Response(
            jsonEncode(
              _buatDetailLaporanJson(
                kode: 'GUB-000005',
                versi: jumlahGetDetail == 1 ? 1 : 3,
                status: 'Baru',
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path == '/api/admin/laporan/GUB-000005/verifikasi' &&
            req.method == 'POST') {
          jumlahPostVerifikasi++;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          verifikasiPayloads.add(body);

          if (jumlahPostVerifikasi == 1) {
            // Simulasi 409 stale_version
            return http.Response(
              jsonEncode({
                'conflict_code': 'stale_version',
                'message': 'Versi laporan sudah berubah.',
              }),
              409,
              headers: {'content-type': 'application/json'},
            );
          }

          final hasil = body['hasil'] as String;
          final statusBaru = switch (hasil) {
            'Sesuai' => 'Diterima',
            'Tidak sesuai' => 'Ditolak',
            _ => 'Menunggu klarifikasi',
          };
          return http.Response(
            jsonEncode(
              _buatDetailLaporanJson(
                kode: 'GUB-000005',
                versi: (body['versi'] as int) + 1,
                status: statusBaru,
                menungguBalasanWarga: statusBaru == 'Menunggu klarifikasi',
                permintaanAktif: statusBaru == 'Menunggu klarifikasi'
                    ? {
                        'id': 77,
                        'status': 'menunggu_balasan',
                        'kebutuhan_klarifikasi': body['kebutuhan_klarifikasi'],
                      }
                    : null,
                keputusanTerakhir: {
                  'id': 77,
                  'hasil': hasil,
                  'catatan': body['catatan'] ?? '',
                  'kebutuhan_klarifikasi': body['kebutuhan_klarifikasi'],
                  'terapkan_usulan_lokasi': body['terapkan_usulan_lokasi'],
                  'nama_admin': 'Admin Demo GUB',
                  'diperiksa_at_utc': '2026-12-15T11:00:00Z',
                },
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path.startsWith('/api/media/')) {
          return http.Response.bytes(fotoBytes, 200);
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final cubit = AdminLaporanCubit(apiService: api);

      // Daftar Baru & Balasan siap ditinjau
      await cubit.muatDaftar(token: 'token-admin-5b', status: 'Baru');
      expect(cubit.state.daftar.map((e) => e.kodeLaporan), ['GUB-000005']);

      await cubit.muatBalasanBelumDitinjau(token: 'token-admin-5b');
      expect(cubit.state.daftarBalasan.map((e) => e.kodeLaporan), [
        'GUB-000005',
      ]); // GUB-000006 tersaring karena menunggu_balasan_warga=true

      // Muat detail versi 1 -> simpan memicu 409 stale_version -> muat ulang ke versi 3 tanpa auto-resubmit
      await cubit.muatDetail(
        token: 'token-admin-5b',
        kodeLaporan: 'GUB-000005',
      );
      expect(cubit.state.detail?.versi, 1);

      final gagalKonflik = await cubit.simpanVerifikasi(
        token: 'token-admin-5b',
        kodeLaporan: 'GUB-000005',
        versi: 1,
        hasil: HasilVerifikasi.tidakSesuai,
        catatan: 'Foto bukan sampah publik.',
        terapkanUsulanLokasi: true, // Harus dipaksa false saat bukan Sesuai
      );
      expect(gagalKonflik, isFalse);
      expect(jumlahPostVerifikasi, 1); // Tidak pernah kirim ulang otomatis!
      expect(cubit.state.conflictCodeSimpan, 'stale_version');
      expect(cubit.state.detail?.versi, 3); // Detail sudah dimuat ulang
      expect(verifikasiPayloads.first['terapkan_usulan_lokasi'], isFalse);

      // Simpan Belum dapat dipastikan dengan versi terbaru 3 -> 200
      final suksesKlarifikasi = await cubit.simpanVerifikasi(
        token: 'token-admin-5b',
        kodeLaporan: 'GUB-000005',
        versi: 3,
        hasil: HasilVerifikasi.belumDapatDipastikan,
        catatan: 'Perlu foto jarak dekat & koreksi pin.',
        kebutuhanKlarifikasi: 'Mohon kirim foto papan jalan dan koreksi pin.',
        terapkanUsulanLokasi: true, // Harus dipaksa false
      );
      expect(suksesKlarifikasi, isTrue);
      expect(verifikasiPayloads.last['versi'], 3);
      expect(verifikasiPayloads.last['hasil'], 'Belum dapat dipastikan');
      expect(
        verifikasiPayloads.last['kebutuhan_klarifikasi'],
        'Mohon kirim foto papan jalan dan koreksi pin.',
      );
      expect(verifikasiPayloads.last['terapkan_usulan_lokasi'], isFalse);
      expect(
        cubit.state.detail?.laporan.statusPenanganan,
        StatusPenanganan.menungguKlarifikasi,
      );
      expect(cubit.state.detail?.bolehSimpanKeputusan, isFalse);
      expect(cubit.state.detail?.menungguBalasanWarga, isTrue);

      await cubit.close();
    },
  );

  test(
    'Warga: klarifikasi JSON (tanpa foto) & multipart foto_tambahan[] (dengan foto + usulan pin), putaran ke-2, dan foto klarifikasi Bearer',
    () async {
      final fotoAwal = _buatJpg(1);
      final fotoKlarifikasiBytes = _buatJpg(9);
      final authFotoKlarifikasi = <String>[];
      final urlFotoKlarifikasi = <String>[];
      String? contentTypeJsonReq;
      Map<String, dynamic>? bodyJsonReq;
      String? contentTypeMultipartReq;
      String? bodyMultipartReq;

      final mockClient = MockClient.streaming((req, stream) async {
        final rawBytes = await stream.toBytes();
        final bodyText = utf8.decode(rawBytes, allowMalformed: true);

        if (req.url.path == '/api/warga/laporan/GUB-000005/klarifikasi' &&
            req.method == 'POST') {
          expect(req.headers['Authorization'], 'Bearer token-warga-5b');
          final ct = req.headers['content-type'] ?? '';
          if (ct.contains('application/json')) {
            contentTypeJsonReq = ct;
            bodyJsonReq = jsonDecode(bodyText) as Map<String, dynamic>;
            final resp = _buatDetailLaporanJson(
              kode: 'GUB-000005',
              versi: 2,
              status: 'Menunggu klarifikasi',
              adaBalasanBelumDitinjau: true,
              menungguBalasanWarga: false,
              permintaanAktif: {
                'id': 77,
                'status': 'dibalas',
                'kebutuhan_klarifikasi': 'Putaran 1: jelaskan patokan.',
                'balasan_id': 10,
              },
              klarifikasi: [
                {
                  'id': 10,
                  'permintaan_id': 77,
                  'kebutuhan_klarifikasi': 'Putaran 1: jelaskan patokan.',
                  'penjelasan': bodyJsonReq!['penjelasan'],
                  'created_at': '2026-12-15T11:10:00Z',
                },
              ],
            );
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(resp))),
              201,
              headers: {'content-type': 'application/json'},
            );
          }

          // Putaran ke-2 dengan foto_tambahan[] + usulan lokasi
          contentTypeMultipartReq = ct;
          bodyMultipartReq = bodyText;
          final resp = _buatDetailLaporanJson(
            kode: 'GUB-000005',
            versi: 4,
            status: 'Menunggu klarifikasi',
            adaBalasanBelumDitinjau: true,
            menungguBalasanWarga: false,
            permintaanAktif: {
              'id': 88,
              'status': 'dibalas',
              'kebutuhan_klarifikasi': 'Putaran 2: kirim foto + koreksi pin.',
              'balasan_id': 11,
            },
            klarifikasi: [
              {
                'id': 10,
                'permintaan_id': 77,
                'tindak_lanjut_verifikasi_id': 88,
                'hasil_tindak_lanjut': 'Belum dapat dipastikan',
                'kebutuhan_klarifikasi': 'Putaran 1: jelaskan patokan.',
                'penjelasan': 'Penjelasan putaran 1.',
                'created_at': '2026-12-15T11:10:00Z',
              },
              {
                'id': 11,
                'permintaan_id': 88,
                'kebutuhan_klarifikasi': 'Putaran 2: kirim foto + koreksi pin.',
                'penjelasan': 'Foto tambahan dan pin baru di Coblong.',
                'created_at': '2026-12-15T11:25:00Z',
                'usulan_lokasi': {
                  'latitude': -6.890123,
                  'longitude': 107.613456,
                  'kecamatan': 'Coblong',
                  'patokan': 'Depan taman Dago simpang',
                  'alamat': 'Jl. Ir. H. Djuanda, Coblong',
                  'kabupaten_kota': 'Kota Bandung',
                  'metode_lokasi': 'peta',
                  'waktu_konfirmasi_lokasi_utc': '2026-12-15T11:20:00.000Z',
                },
                'foto_tambahan': [
                  {
                    'original_name': 'tambahan_1.jpg',
                    'url': '/api/warga/laporan/GUB-000005/klarifikasi/11/foto/1',
                  },
                ],
              },
            ],
          );
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(resp))),
            201,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path.contains('/klarifikasi/11/foto/1')) {
          expect(req.url.toString(), isNot(contains('token-')));
          urlFotoKlarifikasi.add(req.url.path);
          authFotoKlarifikasi.add(req.headers['Authorization'] ?? '');
          return http.StreamedResponse(Stream.value(fotoKlarifikasiBytes), 200);
        }

        if (req.url.path.startsWith('/api/media/')) {
          return http.StreamedResponse(Stream.value(fotoAwal), 200);
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      });

      final api = GubApiService(client: mockClient);
      final wargaCubit = WargaLaporanCubit(apiService: api);

      // 1. Kirim tanpa foto -> JSON
      final ok1 = await wargaCubit.kirimKlarifikasi(
        token: 'token-warga-5b',
        kodeLaporan: 'GUB-000005',
        permintaanId: 77,
        penjelasan: 'Penjelasan putaran 1.',
      );
      expect(ok1, isTrue);
      expect(contentTypeJsonReq, contains('application/json'));
      expect(bodyJsonReq?['permintaan_id'], 77);
      expect(bodyJsonReq?['penjelasan'], 'Penjelasan putaran 1.');
      expect(
        wargaCubit.state.detail?.laporan.statusPenanganan,
        StatusPenanganan.menungguKlarifikasi,
      );
      expect(wargaCubit.state.detail?.bolehBalasKlarifikasiWarga, isFalse);

      // 2. Putaran ke-2 dengan foto_tambahan[] + usulan lokasi -> Multipart
      final fotoLampiran = await PemeriksaanFoto.siapkan(
        namaBerkas: 'tambahan_1.jpg',
        bytes: fotoKlarifikasiBytes,
      );
      final waktuPinAsli = DateTime.utc(2026, 12, 15, 11, 20, 0);
      final usulanTitik = TitikLaporan.konfirmasi(
        latitude: -6.890123,
        longitude: 107.613456,
        kecamatan: 'Coblong',
        alamatPeta: 'Jl. Ir. H. Djuanda, Coblong',
        kabupatenKota: 'Kota Bandung',
        metodeLokasi: MetodeLokasi.peta,
        dikonfirmasiAtUtc: waktuPinAsli,
      );

      final ok2 = await wargaCubit.kirimKlarifikasi(
        token: 'token-warga-5b',
        kodeLaporan: 'GUB-000005',
        permintaanId: 88,
        penjelasan: 'Foto tambahan dan pin baru di Coblong.',
        fotoTambahan: [fotoLampiran],
        usulanLokasi: usulanTitik,
        usulanPatokan: 'Depan taman Dago simpang',
      );
      expect(ok2, isTrue);
      expect(contentTypeMultipartReq, contains('multipart/form-data'));
      expect(bodyMultipartReq, contains('name="permintaan_id"'));
      expect(bodyMultipartReq, contains('88'));
      expect(bodyMultipartReq, contains('name="foto_tambahan[]"'));
      expect(bodyMultipartReq, contains('name="usulan_latitude"'));
      expect(bodyMultipartReq, contains('-6.890123'));
      expect(bodyMultipartReq, contains('name="usulan_longitude"'));
      expect(bodyMultipartReq, contains('107.613456'));
      expect(bodyMultipartReq, contains('name="usulan_kecamatan"'));
      expect(bodyMultipartReq, contains('Coblong'));
      expect(bodyMultipartReq, contains('name="usulan_patokan"'));
      expect(bodyMultipartReq, contains('Depan taman Dago simpang'));
      expect(bodyMultipartReq, contains('name="usulan_metode_lokasi"'));
      expect(bodyMultipartReq, contains('name="usulan_waktu_konfirmasi_lokasi_utc"'));
      expect(bodyMultipartReq, contains('2026-12-15T11:20:00.000Z'));
      expect(bodyMultipartReq, contains('name="usulan_alamat"'));
      expect(bodyMultipartReq, contains('name="usulan_kabupaten_kota"'));
      expect(bodyMultipartReq, contains('Kota Bandung'));

      // Kedua putaran klarifikasi tampil & foto klarifikasi diunduh via Bearer header
      expect(wargaCubit.state.detail?.klarifikasi, hasLength(2));
      expect(wargaCubit.state.detail?.klarifikasi.last.idPermintaan, 88);
      expect(wargaCubit.state.detail?.klarifikasi.last.foto, hasLength(1));
      expect(urlFotoKlarifikasi, [
        '/api/warga/laporan/GUB-000005/klarifikasi/11/foto/1',
      ]);
      expect(authFotoKlarifikasi, ['Bearer token-warga-5b']);
      // Pin laporan tetap sama sampai Admin menerapkannya
      expect(wargaCubit.state.detail?.laporan.kecamatan, 'Sumur Bandung');

      await wargaCubit.close();
    },
  );

  testWidgets(
    'UI KlarifikasiWarga: 422 pertahankan isian & foto, 409 stale_permintaan perbarui permintaan terbaru',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoLampiran = FotoLaporan.baru(
        namaBerkas: 'bukti_uji.jpg',
        bytes: _buatJpg(3),
      );
      final fotoAwal = _buatJpg(1);
      var langkah = 0;

      final mockClient = MockClient.streaming((req, stream) async {
        await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000005/klarifikasi' &&
            req.method == 'POST') {
          langkah++;
          if (langkah == 1) {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'message': 'Validasi gagal.',
                    'errors': {
                      'penjelasan': ['Penjelasan terlalu pendek untuk kasus ini.'],
                    },
                  }),
                ),
              ),
              422,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode({
                  'conflict_code': 'stale_permintaan',
                  'message': 'Permintaan klarifikasi sudah berubah.',
                }),
              ),
            ),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000005' &&
            req.method == 'GET') {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetailLaporanJson(
                    kode: 'GUB-000005',
                    versi: 3,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: true,
                    permintaanAktif: {
                      'id': 99,
                      'status': 'menunggu_balasan',
                      'kebutuhan_klarifikasi':
                          'Permintaan putaran terbaru #99 dari Admin.',
                    },
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.startsWith('/api/media/')) {
          return http.StreamedResponse(Stream.value(fotoAwal), 200);
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      });

      final api = GubApiService(client: mockClient);
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-ui',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
            BlocProvider<AdminLaporanCubit>(
              create: (_) => AdminLaporanCubit(apiService: api),
            ),
          ],
          child: MaterialApp(
            home: KlarifikasiWarga(
              idLaporan: 5,
              idWarga: 1,
              idPermintaan: 77,
              kode: 'GUB-000005',
              permintaan: 'Permintaan awal #77 dari Admin.',
              titikAwal: TitikLaporan.konfirmasi(
                latitude: -6.917474,
                longitude: 107.609810,
                kecamatan: 'Sumur Bandung',
                metodeLokasi: MetodeLokasi.peta,
              ),
              layananFoto: _LayananFotoMock([fotoLampiran]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Isi penjelasan + tambah 1 foto
      await tester.enterText(
        find.byKey(const ValueKey('input-penjelasan-klarifikasi')),
        'Isian penjelasan warga yang harus dipertahankan.',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-tambah-foto-klarifikasi')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-tambah-foto-klarifikasi')),
      );
      await tester.pumpAndSettle();
      expect(find.text('bukti_uji.jpg'), findsOneWidget);

      // Kirim 1 -> 422 -> pesan field tampil, teks & foto tetap ada!
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-kirim-klarifikasi')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Penjelasan terlalu pendek untuk kasus ini.'),
        findsOneWidget,
      );
      expect(
        find.text('Isian penjelasan warga yang harus dipertahankan.'),
        findsOneWidget,
      );
      expect(find.text('bukti_uji.jpg'), findsOneWidget);

      // Kirim 2 -> 409 stale_permintaan -> muat ulang detail & perbarui permintaan ke #99
      await tester.tap(find.byKey(const ValueKey('tombol-kirim-klarifikasi')));
      await tester.pumpAndSettle();

      expect(
        find.text('Permintaan putaran terbaru #99 dari Admin.'),
        findsOneWidget,
      );
      expect(find.textContaining('#99'), findsWidgets);

      await wargaCubit.close();
    },
  );

  testWidgets(
    'UI PemeriksaanAdmin & DetailLaporanTersimpan: terapkan_usulan_lokasi default false, hanya saat Sesuai, lalu Warga lihat Diterima & lokasi akhir',
    (tester) async {
      final fotoAwal = _buatJpg(1);
      final fotoTambahan = _buatJpg(4);
      Map<String, dynamic>? payloadSimpanTerakhir;
      var sudahDiterima = false;

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/admin/laporan/GUB-000005' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _buatDetailLaporanJson(
                kode: 'GUB-000005',
                versi: 2,
                status: 'Menunggu klarifikasi',
                adaBalasanBelumDitinjau: true,
                menungguBalasanWarga: false,
                permintaanAktif: {
                  'id': 77,
                  'status': 'dibalas',
                  'kebutuhan_klarifikasi': 'Koreksi pin dan kirim foto.',
                  'balasan_id': 11,
                },
                klarifikasi: [
                  {
                    'id': 11,
                    'permintaan_id': 77,
                    'kebutuhan_klarifikasi': 'Koreksi pin dan kirim foto.',
                    'penjelasan': 'Pin dipindah ke Coblong.',
                    'created_at': '2026-12-15T11:25:00Z',
                    'usulan_lokasi': {
                      'latitude': -6.890123,
                      'longitude': 107.613456,
                      'kecamatan': 'Coblong',
                      'patokan': 'Depan taman Dago simpang',
                      'alamat': 'Jl. Ir. H. Djuanda, Coblong',
                      'metode_lokasi': 'peta',
                      'waktu_konfirmasi_lokasi_utc': '2026-12-15T11:20:00Z',
                    },
                    'foto_tambahan': [
                      {
                        'original_name': 'klarif_admin.jpg',
                        'url': '/api/admin/laporan/GUB-000005/klarifikasi/11/foto/1',
                      },
                    ],
                  },
                ],
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path == '/api/admin/laporan/GUB-000005/verifikasi' &&
            req.method == 'POST') {
          payloadSimpanTerakhir = jsonDecode(req.body) as Map<String, dynamic>;
          sudahDiterima = true;
          return http.Response(
            jsonEncode(
              _buatDetailLaporanJson(
                kode: 'GUB-000005',
                versi: 3,
                status: 'Diterima',
                adaBalasanBelumDitinjau: false,
                menungguBalasanWarga: false,
                lat: -6.890123,
                lon: 107.613456,
                kecamatan: 'Coblong',
                patokan: 'Depan taman Dago simpang',
                alamat: 'Jl. Ir. H. Djuanda, Coblong',
                keputusanTerakhir: {
                  'id': 89,
                  'hasil': 'Sesuai',
                  'catatan': 'Usulan lokasi diterima.',
                  'terapkan_usulan_lokasi': true,
                  'nama_admin': 'Admin Demo GUB',
                  'diperiksa_at_utc': '2026-12-15T11:30:00Z',
                },
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path == '/api/warga/laporan/GUB-000005' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode(
              _buatDetailLaporanJson(
                kode: 'GUB-000005',
                versi: sudahDiterima ? 3 : 2,
                status: sudahDiterima ? 'Diterima' : 'Menunggu klarifikasi',
                lat: sudahDiterima ? -6.890123 : -6.917474,
                lon: sudahDiterima ? 107.613456 : 107.609810,
                kecamatan: sudahDiterima ? 'Coblong' : 'Sumur Bandung',
                patokan: sudahDiterima
                    ? 'Depan taman Dago simpang'
                    : 'Depan Braga Citywalk',
                alamat: sudahDiterima
                    ? 'Jl. Ir. H. Djuanda, Coblong'
                    : 'Braga, Kec. Sumur Bandung, Kota Bandung',
                keputusanTerakhir: {
                  'id': 89,
                  'hasil': 'Sesuai',
                  'catatan': 'Usulan lokasi diterima.',
                  'terapkan_usulan_lokasi': true,
                  'nama_admin': 'Admin Demo GUB',
                  'diperiksa_at_utc': '2026-12-15T11:30:00Z',
                },
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.url.path.contains('/klarifikasi/11/foto/1')) {
          return http.Response.bytes(fotoTambahan, 200);
        }
        if (req.url.path.startsWith('/api/media/')) {
          return http.Response.bytes(fotoAwal, 200);
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final adminCubit = AdminLaporanCubit(apiService: api);
      final wargaCubit = WargaLaporanCubit(apiService: api);

      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'token-admin-ui',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('admin-5b'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PemeriksaanAdmin(
                  akun: akunAdmin,
                  idLaporan: 5,
                  kodeLaporan: 'GUB-000005',
                  onBerubah: () {},
                  pembandingFoto: (_) async => const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Foto klarifikasi tampil
      expect(find.text('klarif_admin.jpg'), findsOneWidget);
      // Checkbox belum muncul sebelum memilih Sesuai
      expect(
        find.byKey(const ValueKey('checkbox-terapkan-usulan-lokasi')),
        findsNothing,
      );

      // Pilih Sesuai -> perbandingan lokasi muncul & checkbox default false
      await tester.ensureVisible(
        find.byKey(const ValueKey('hasil-verifikasi-api-2')),
      );
      await tester.tap(find.byKey(const ValueKey('hasil-verifikasi-api-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sesuai → Diterima').last);
      await tester.pumpAndSettle();

      final checkboxFinder = find.byKey(
        const ValueKey('checkbox-terapkan-usulan-lokasi'),
      );
      expect(checkboxFinder, findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(checkboxFinder).value,
        isFalse,
      );
      expect(find.text('Lokasi laporan saat ini'), findsOneWidget);
      expect(find.text('Usulan lokasi dari balasan Warga'), findsOneWidget);

      // Centang terapkan usulan lokasi & simpan
      await tester.ensureVisible(checkboxFinder);
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkboxFinder).value, isTrue);

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-simpan-keputusan-api')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-simpan-keputusan-api')),
      );
      await tester.pumpAndSettle();

      expect(payloadSimpanTerakhir?['versi'], 2);
      expect(payloadSimpanTerakhir?['hasil'], 'Sesuai');
      expect(payloadSimpanTerakhir?['terapkan_usulan_lokasi'], isTrue);
      expect(find.text('Diterima'), findsWidgets);

      // Beralih ke Warga -> lihat status Diterima dan lokasi akhir Coblong
      SesiAkun.keluar();
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-ui-akhir',
        ),
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('warga-5b-akhir'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 5,
              kodeLaporan: 'GUB-000005',
              idWarga: 1,
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Diterima'), findsWidgets);
      expect(find.text('Coblong'), findsWidgets);
      expect(find.text('Depan taman Dago simpang'), findsWidgets);
      expect(find.text('-6.890123, 107.613456'), findsWidgets);

      await adminCubit.close();
      await wargaCubit.close();
    },
  );

  test(
    'Regresi 5B.1: parser detail membuka struktur nested klarifikasi[].balasan, lokasi_sebelumnya, *_pada_utc, dan unduh foto tambahan privat',
    () async {
      final fotoAwal = _buatJpg(1);
      final fotoTambahan = _buatJpg(4);
      final authFotoKlarifikasi = <String?>[];
      final urlFotoKlarifikasi = <String>[];

      final mockClient = MockClient.streaming((req, stream) async {
        await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000005') {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode({
                  'data': {
                    'id': 5,
                    'kode_laporan': 'GUB-000005',
                    'status': 'Menunggu klarifikasi',
                    'versi': 3,
                    'ada_balasan_belum_ditinjau': true,
                    'menunggu_balasan_warga': false,
                    'kategori_nama_snapshot': 'Tumpukan sampah',
                    'deskripsi': 'Uji nested balasan klarifikasi',
                    'dibuat_pada_utc': '2026-12-20T16:05:00Z',
                    'lokasi': {
                      'kecamatan': 'Sumur Bandung',
                      'alamat': 'Kelurahan Braga, Kecamatan Sumur Bandung',
                      'patokan': 'Depan gerbang Braga uji live 5B1',
                      'latitude': -6.917474,
                      'longitude': 107.60981,
                      'metode_lokasi': 'peta',
                      'waktu_konfirmasi_lokasi_utc': '2026-12-20T15:58:18Z',
                    },
                    'foto': [
                      {
                        'slot': 1,
                        'nama_berkas': 'foto1.jpg',
                        'url': '/api/warga/laporan/GUB-000005/foto/1',
                      },
                    ],
                    'riwayat_verifikasi': [
                      {
                        'id': 3,
                        'hasil': 'Belum dapat dipastikan',
                        'catatan': 'Catatan permintaan',
                        'kebutuhan_klarifikasi': 'Lampirkan foto tambahan & pin Coblong.',
                        'diperiksa_pada_utc': '2026-12-20T16:18:51Z',
                        'diperiksa_oleh': {'id': 2, 'name': 'Admin Demo GUB'},
                      },
                    ],
                    'permintaan_klarifikasi_aktif': {
                      'id': 2,
                      'verifikasi_id': 3,
                      'urutan': 1,
                      'kebutuhan_klarifikasi': 'Lampirkan foto tambahan & pin Coblong.',
                      'status': 'dijawab',
                      'diminta_pada_utc': '2026-12-20T16:18:51Z',
                      'diminta_oleh': {'id': 2, 'name': 'Admin Demo GUB', 'role': 'admin'},
                      'balasan': {
                        'id': 2,
                        'permintaan_id': 2,
                        'penjelasan': 'Berikut foto tambahan dan pin Coblong.',
                        'ada_usulan_lokasi': true,
                        'dikirim_pada_utc': '2026-12-20T16:25:00Z',
                        'lokasi_sebelumnya': {
                          'latitude': -6.917474,
                          'longitude': 107.60981,
                          'kecamatan': 'Sumur Bandung',
                          'patokan': 'Depan gerbang Braga uji live 5B1',
                        },
                        'usulan_lokasi': {
                          'latitude': -6.890123,
                          'longitude': 107.613456,
                          'kecamatan': 'Coblong',
                          'alamat': 'Kelurahan Lebak Gede, Kecamatan Coblong',
                          'patokan': 'Depan taman simpang Dago Coblong uji 5B1',
                          'metode_lokasi': 'peta',
                          'waktu_konfirmasi_lokasi_utc': '2026-12-20T16:24:00Z',
                        },
                        'foto_tambahan': [
                          {
                            'id': 1,
                            'original_name': 'foto_klarifikasi_1.jpg',
                            'url': '/api/warga/laporan/GUB-000005/klarifikasi/2/foto/1',
                          },
                        ],
                      },
                    },
                    'klarifikasi': [
                      {
                        'id': 1,
                        'verifikasi_id': 1,
                        'kebutuhan_klarifikasi': 'Putaran lama tanpa balasan',
                        'status': 'menunggu_balasan',
                        'diminta_pada_utc': '2026-12-20T16:10:00Z',
                        'balasan': null,
                      },
                      {
                        'id': 2,
                        'verifikasi_id': 3,
                        'urutan': 1,
                        'kebutuhan_klarifikasi': 'Lampirkan foto tambahan & pin Coblong.',
                        'status': 'dijawab',
                        'diminta_pada_utc': '2026-12-20T16:18:51Z',
                        'diminta_oleh': {'id': 2, 'name': 'Admin Demo GUB', 'role': 'admin'},
                        'balasan': {
                          'id': 2,
                          'permintaan_id': 2,
                          'penjelasan': 'Berikut foto tambahan dan pin Coblong.',
                          'ada_usulan_lokasi': true,
                          'dikirim_pada_utc': '2026-12-20T16:25:00Z',
                          'lokasi_sebelumnya': {
                            'latitude': -6.917474,
                            'longitude': 107.60981,
                            'kecamatan': 'Sumur Bandung',
                            'patokan': 'Depan gerbang Braga uji live 5B1',
                          },
                          'usulan_lokasi': {
                            'latitude': -6.890123,
                            'longitude': 107.613456,
                            'kecamatan': 'Coblong',
                            'alamat': 'Kelurahan Lebak Gede, Kecamatan Coblong',
                            'patokan': 'Depan taman simpang Dago Coblong uji 5B1',
                            'metode_lokasi': 'peta',
                            'waktu_konfirmasi_lokasi_utc': '2026-12-20T16:24:00Z',
                          },
                          'foto_tambahan': [
                            {
                              'id': 1,
                              'original_name': 'foto_klarifikasi_1.jpg',
                              'url': '/api/warga/laporan/GUB-000005/klarifikasi/2/foto/1',
                            },
                          ],
                        },
                      },
                    ],
                  },
                }),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000005/klarifikasi/2/foto/1') {
          urlFotoKlarifikasi.add(req.url.path);
          authFotoKlarifikasi.add(req.headers['Authorization']);
          return http.StreamedResponse(
            Stream.value(fotoTambahan),
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path.startsWith('/api/warga/laporan/GUB-000005/foto/')) {
          return http.StreamedResponse(
            Stream.value(fotoAwal),
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      });

      final api = GubApiService(
        client: mockClient,
        baseUrl: 'http://127.0.0.1:8015',
      );
      final detail = await api.ambilDetailLaporanWarga(
        token: 'token-warga-nested',
        kodeLaporan: 'GUB-000005',
      );

      // Putaran tanpa balasan dilewati; putaran yang dijawab dibuka dari objek balasan
      expect(detail.permintaanKlarifikasiAktif?.id, 2);
      expect(detail.permintaanKlarifikasiAktif?.balasanId, 2);
      expect(detail.permintaanKlarifikasiAktif?.namaAdmin, 'Admin Demo GUB');
      expect(
        detail.permintaanKlarifikasiAktif?.dimintaAtUtc,
        DateTime.utc(2026, 12, 20, 16, 18, 51),
      );
      expect(
        detail.keputusan.first['diperiksa_at_utc'],
        '2026-12-20T16:18:51.000Z',
      );
      expect(detail.klarifikasi, hasLength(1));

      final balasan = detail.balasanAktifUntukDitinjau;
      expect(balasan, isNotNull);
      expect(balasan!.id, 2);
      expect(balasan.idPermintaan, 2);
      expect(balasan.penjelasan, 'Berikut foto tambahan dan pin Coblong.');
      expect(balasan.dikirimUtc, DateTime.utc(2026, 12, 20, 16, 25, 0));
      expect(balasan.lokasiAwal?.kecamatan, 'Sumur Bandung');
      expect(balasan.lokasiUsulan?.kecamatan, 'Coblong');
      expect(
        balasan.lokasiUsulan?.patokan,
        'Depan taman simpang Dago Coblong uji 5B1',
      );
      expect(balasan.foto, hasLength(1));
      expect(balasan.foto.first.nama, 'foto_klarifikasi_1.jpg');
      expect(urlFotoKlarifikasi, [
        '/api/warga/laporan/GUB-000005/klarifikasi/2/foto/1',
      ]);
      expect(authFotoKlarifikasi, ['Bearer token-warga-nested']);
    },
  );
}
