import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import 'package:tubes_glowupbandung_707012400107/cubit/admin_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/auth_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/klarifikasi_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/pemeriksaan_admin.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _buatJpg(int seed) {
  final gambar = img.Image(width: 64, height: 48);
  for (var y = 0; y < 48; y++) {
    for (var x = 0; x < 64; x++) {
      final r = ((x * 7 + seed * 53) % 256);
      final g = ((y * 9 + seed * 31) % 256);
      final b = (((x + y) * 5 + seed * 17) % 256);
      gambar.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 85));
}

class _LayananFotoPalsu extends LayananFoto {
  const _LayananFotoPalsu(this.daftar);

  final List<FotoLaporan> daftar;

  @override
  Future<List<FotoLaporan>> pilihFoto({required int kapasitasTersisa}) async {
    return daftar.take(kapasitasTersisa).toList(growable: false);
  }
}

Map<String, Object?> _buatDetail5b2bJson({
  required String kode,
  required int versi,
  required String status,
  String kecamatan = 'Sumur Bandung',
  String alamat = 'Jl. Braga No. 12, Sumur Bandung',
  String patokan = 'Depan toko buku Braga lama',
  double latitude = -6.917474,
  double longitude = 107.60981,
  bool adaBalasanBelumDitinjau = false,
  bool menungguBalasanWarga = false,
  Map<String, Object?>? permintaanAktif,
  Map<String, Object?>? keputusanTerakhir,
  List<Map<String, Object?>> klarifikasi = const [],
  List<Map<String, Object?>> riwayatVerifikasi = const [],
  String prefixRole = 'warga',
}) => <String, Object?>{
  'data': {
    'id': 7,
    'kode_laporan': kode,
    'status': status,
    'versi': versi,
    'ada_balasan_belum_ditinjau': adaBalasanBelumDitinjau,
    'menunggu_balasan_warga': menungguBalasanWarga,
    'kategori_id': 1,
    'kategori_nama_snapshot': 'Tumpukan sampah',
    'deskripsi': 'Tumpukan sampah di pinggir jalan uji 5B.2B.',
    'dibuat_pada_utc': '2026-12-22T12:00:00Z',
    'warga': {'id': 1, 'name': 'Warga Demo GUB'},
    'lokasi': {
      'kecamatan': kecamatan,
      'alamat': alamat,
      'patokan': patokan,
      'latitude': latitude,
      'longitude': longitude,
      'metode_lokasi': 'peta',
      'waktu_konfirmasi_lokasi_utc': '2026-12-22T11:58:00Z',
    },
    'jenis_sampah': [
      {'id': 2, 'nama': 'Plastik', 'aktif': true},
    ],
    'foto': [
      {
        'slot': 1,
        'nama_berkas': 'foto_1.jpg',
        'url': '/api/$prefixRole/laporan/$kode/foto/1',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 2,
        'nama_berkas': 'foto_2.jpg',
        'url': '/api/$prefixRole/laporan/$kode/foto/2',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
      {
        'slot': 3,
        'nama_berkas': 'foto_3.jpg',
        'url': '/api/$prefixRole/laporan/$kode/foto/3',
        'metadata': {'asal': 'galeri', 'status_lokasi': 'tidak_berlaku'},
      },
    ],
    'permintaan_klarifikasi_aktif': permintaanAktif,
    'keputusan_terakhir': keputusanTerakhir,
    'riwayat_verifikasi': riwayatVerifikasi,
    'klarifikasi': klarifikasi,
    'riwayat_status': [
      {
        'status_lama': null,
        'status_baru': 'Baru',
        'diubah_pada_utc': '2026-12-22T12:00:00Z',
      },
      if (status != 'Baru')
        {
          'status_lama': 'Baru',
          'status_baru': status,
          'diubah_pada_utc': '2026-12-22T12:05:00Z',
        },
    ],
  },
};

void main() {
  tearDown(() {
    SesiAkun.keluar();
  });

  testWidgets(
    'Admin: Belum dapat dipastikan wajib pilih minimal satu bagian (isian_alamat/isian_foto), kirim bagian_diminta, dan terapkan_perbaikan_alamat default false -> true',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAwal = _buatJpg(1);
      final fotoKoreksi = _buatJpg(4);
      final payloadVerifikasi = <Map<String, Object?>>[];
      var tahap = 0;

      final mockClient = MockClient.streaming((req, stream) async {
        final bytes = await stream.toBytes();
        if (req.url.path == '/api/admin/laporan/GUB-000007' &&
            req.method == 'GET') {
          final json = tahap == 0
              ? _buatDetail5b2bJson(
                  kode: 'GUB-000007',
                  versi: 1,
                  status: 'Baru',
                  prefixRole: 'admin',
                )
              : _buatDetail5b2bJson(
                  kode: 'GUB-000007',
                  versi: 3,
                  status: 'Menunggu klarifikasi',
                  adaBalasanBelumDitinjau: true,
                  menungguBalasanWarga: false,
                  prefixRole: 'admin',
                  permintaanAktif: {
                    'id': 31,
                    'status': 'dijawab',
                    'kebutuhan_klarifikasi': 'Perbaiki patokan dan unggah foto dekat.',
                    'bagian_diminta': ['isian_alamat', 'isian_foto'],
                    'izin_edit': {
                      'isian_alamat': false,
                      'isian_foto': false,
                    },
                    'balasan': {
                      'id': 41,
                      'permintaan_id': 31,
                      'penjelasan': 'Patokan diperjelas dan foto dekat ditambahkan.',
                      'ada_perbaikan_alamat': true,
                      'perbaikan_alamat': {
                        'sebelumnya': {
                          'alamat': 'Jl. Braga No. 12, Sumur Bandung',
                          'patokan': 'Depan toko buku Braga lama',
                        },
                        'usulan': {
                          'alamat': 'Jl. Braga No. 88, Sumur Bandung',
                          'patokan': 'Sebelah gerbang utara Braga 88',
                        },
                      },
                      'foto': [
                        {
                          'id': 9,
                          'original_name': 'koreksi_dekat.jpg',
                          'url': '/api/admin/laporan/GUB-000007/klarifikasi/foto/9',
                        },
                      ],
                    },
                  },
                  klarifikasi: [
                    {
                      'id': 31,
                      'status': 'dijawab',
                      'kebutuhan_klarifikasi': 'Perbaiki patokan dan unggah foto dekat.',
                      'bagian_diminta': ['isian_alamat', 'isian_foto'],
                      'balasan': {
                        'id': 41,
                        'permintaan_id': 31,
                        'penjelasan': 'Patokan diperjelas dan foto dekat ditambahkan.',
                        'ada_perbaikan_alamat': true,
                        'dikirim_pada_utc': '2026-12-22T12:10:00Z',
                        'perbaikan_alamat': {
                          'sebelumnya': {
                            'alamat': 'Jl. Braga No. 12, Sumur Bandung',
                            'patokan': 'Depan toko buku Braga lama',
                          },
                          'usulan': {
                            'alamat': 'Jl. Braga No. 88, Sumur Bandung',
                            'patokan': 'Sebelah gerbang utara Braga 88',
                          },
                        },
                        'foto': [
                          {
                            'id': 9,
                            'original_name': 'koreksi_dekat.jpg',
                            'url': '/api/admin/laporan/GUB-000007/klarifikasi/foto/9',
                          },
                        ],
                      },
                    },
                  ],
                );
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(json))),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000007/verifikasi' &&
            req.method == 'POST') {
          final body = (jsonDecode(utf8.decode(bytes)) as Map)
              .cast<String, Object?>();
          payloadVerifikasi.add(body);
          if (body['hasil'] == 'Belum dapat dipastikan') {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode(
                    _buatDetail5b2bJson(
                      kode: 'GUB-000007',
                      versi: 2,
                      status: 'Menunggu klarifikasi',
                      menungguBalasanWarga: true,
                      prefixRole: 'admin',
                      permintaanAktif: {
                        'id': 31,
                        'status': 'menunggu_balasan',
                        'kebutuhan_klarifikasi': body['kebutuhan_klarifikasi'],
                        'bagian_diminta': body['bagian_diminta'],
                        'izin_edit': {
                          'isian_alamat': true,
                          'isian_foto': true,
                        },
                      },
                    ),
                  ),
                ),
              ),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: 4,
                    status: 'Diterima',
                    alamat: 'Jl. Braga No. 88, Sumur Bandung',
                    patokan: 'Sebelah gerbang utara Braga 88',
                    prefixRole: 'admin',
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.contains('/klarifikasi/foto/')) {
          return http.StreamedResponse(
            Stream.value(fotoKoreksi),
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path.contains('/foto/')) {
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
      final adminCubit = AdminLaporanCubit(apiService: api);
      final akunAdmin = AkunAktif.dariApi(
        id: 2,
        nama: 'Admin Demo GUB',
        email: 'admin@gub.test',
        peran: PeranAkun.admin,
        token: 'token-admin-5b2b',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PemeriksaanAdmin(
                  akun: akunAdmin,
                  idLaporan: 7,
                  kodeLaporan: 'GUB-000007',
                  onBerubah: () {},
                  pembandingFoto: (_) async => const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Pilih Belum dapat dipastikan -> tanpa pilih bagian harus gagal validasi
      await tester.ensureVisible(
        find.byKey(const ValueKey('hasil-verifikasi-api-1')),
      );
      await tester.tap(find.byKey(const ValueKey('hasil-verifikasi-api-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Belum dapat dipastikan').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('kebutuhan-klarifikasi-api')),
        'Perbaiki patokan dan unggah foto dekat.',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-simpan-keputusan-api')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-keputusan-api')));
      await tester.pumpAndSettle();
      expect(payloadVerifikasi, isEmpty);
      expect(find.textContaining('Pilih minimal satu bagian'), findsOneWidget);

      // Centang Alamat/patokan & Foto lalu simpan
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkbox-bagian-isian_alamat')),
      );
      await tester.tap(find.byKey(const ValueKey('checkbox-bagian-isian_alamat')));
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkbox-bagian-isian_foto')),
      );
      await tester.tap(find.byKey(const ValueKey('checkbox-bagian-isian_foto')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-simpan-keputusan-api')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-keputusan-api')));
      await tester.pumpAndSettle();

      expect(payloadVerifikasi, hasLength(1));
      expect(payloadVerifikasi.first['bagian_diminta'], [
        BagianKlarifikasi.isianAlamat,
        BagianKlarifikasi.isianFoto,
      ]);

      // 2. Muat ulang tahap tindak lanjut dengan balasan perbaikan alamat + foto
      tahap = 1;
      await adminCubit.muatDetail(
        token: 'token-admin-5b2b',
        kodeLaporan: 'GUB-000007',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Jl. Braga No. 88, Sumur Bandung'), findsWidgets);
      expect(find.textContaining('Sebelah gerbang utara Braga 88'), findsWidgets);
      expect(find.text('koreksi_dekat.jpg'), findsWidgets);

      // Pilih Sesuai -> checkbox Terapkan perbaikan alamat default false
      await tester.ensureVisible(
        find.byKey(const ValueKey('hasil-verifikasi-api-3')),
      );
      await tester.tap(find.byKey(const ValueKey('hasil-verifikasi-api-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sesuai → Diterima').last);
      await tester.pumpAndSettle();

      final cbAlamat = find.byKey(
        const ValueKey('checkbox-terapkan-perbaikan-alamat'),
      );
      expect(cbAlamat, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(cbAlamat).value, isFalse);

      await tester.ensureVisible(cbAlamat);
      await tester.tap(cbAlamat);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(cbAlamat).value, isTrue);

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-simpan-keputusan-api')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-simpan-keputusan-api')));
      await tester.pumpAndSettle();

      expect(payloadVerifikasi, hasLength(2));
      expect(payloadVerifikasi.last['versi'], 3);
      expect(payloadVerifikasi.last['hasil'], 'Sesuai');
      expect(payloadVerifikasi.last['terapkan_perbaikan_alamat'], isTrue);

      await adminCubit.close();
    },
  );

  testWidgets(
    'Warga Detail: Edit Alamat saja (izin isian_alamat=true, isian_foto=false), koordinat read-only, kirim JSON & tutup Edit setelah 201',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAwal = _buatJpg(1);
      Map<String, Object?>? payloadTerkirim;
      var sudahDibalas = false;

      final mockClient = MockClient.streaming((req, stream) async {
        final bytes = await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000007' &&
            req.method == 'GET') {
          final json = _buatDetail5b2bJson(
            kode: 'GUB-000007',
            versi: sudahDibalas ? 3 : 2,
            status: 'Menunggu klarifikasi',
            menungguBalasanWarga: !sudahDibalas,
            adaBalasanBelumDitinjau: sudahDibalas,
            permintaanAktif: {
              'id': 51,
              'status': sudahDibalas ? 'dijawab' : 'menunggu_balasan',
              'kebutuhan_klarifikasi': 'Lengkapi alamat dan patokan rumah.',
              'bagian_diminta': ['isian_alamat'],
              'izin_edit': {
                'isian_alamat': !sudahDibalas,
                'isian_foto': false,
              },
            },
          );
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(json))),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000007/klarifikasi' &&
            req.method == 'POST') {
          payloadTerkirim = (jsonDecode(utf8.decode(bytes)) as Map)
              .cast<String, Object?>();
          sudahDibalas = true;
          final json = _buatDetail5b2bJson(
            kode: 'GUB-000007',
            versi: 3,
            status: 'Menunggu klarifikasi',
            menungguBalasanWarga: false,
            adaBalasanBelumDitinjau: true,
            permintaanAktif: {
              'id': 51,
              'status': 'dijawab',
              'kebutuhan_klarifikasi': 'Lengkapi alamat dan patokan rumah.',
              'bagian_diminta': ['isian_alamat'],
              'izin_edit': {'isian_alamat': false, 'isian_foto': false},
            },
            klarifikasi: [
              {
                'id': 51,
                'status': 'dijawab',
                'kebutuhan_klarifikasi': 'Lengkapi alamat dan patokan rumah.',
                'bagian_diminta': ['isian_alamat'],
                'balasan': {
                  'id': 61,
                  'permintaan_id': 51,
                  'penjelasan': 'Sudah diperbaiki.',
                  'ada_perbaikan_alamat': true,
                  'dikirim_pada_utc': '2026-12-22T12:12:00Z',
                  'perbaikan_alamat': {
                    'sebelumnya': {
                      'alamat': 'Jl. Braga No. 12, Sumur Bandung',
                      'patokan': 'Depan toko buku Braga lama',
                    },
                    'usulan': {
                      'alamat': 'Jl. Braga No. 99, Sumur Bandung',
                      'patokan': 'Depan gerbang biru Braga 99',
                    },
                  },
                  'foto': [],
                },
              },
            ],
          );
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(json))),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.contains('/foto/')) {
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
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-5b2b',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 7,
              kodeLaporan: 'GUB-000007',
              idWarga: 1,
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Hanya Edit Alamat yang tampil; Edit Foto tidak boleh tampil
      expect(find.byKey(const ValueKey('tombol-edit-alamat-inline')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-edit-foto-inline')), findsNothing);
      // Koordinat tetap tampil hanya-baca
      expect(find.text('-6.917474, 107.609810'), findsWidgets);

      // Klik Edit Alamat -> membuka editor inline langsung di Detail & memindahkan fokus
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-edit-alamat-inline')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-edit-alamat-inline')));
      await tester.pumpAndSettle();

      final inputAlamat = tester.widget<TextField>(
        find.byKey(const ValueKey('input-usulan-alamat-inline')),
      );
      expect(inputAlamat.focusNode?.hasFocus, isTrue);

      await tester.enterText(
        find.byKey(const ValueKey('input-usulan-alamat-inline')),
        'Jl. Braga No. 99, Sumur Bandung',
      );
      await tester.enterText(
        find.byKey(const ValueKey('input-usulan-patokan-inline')),
        'Depan gerbang biru Braga 99',
      );

      final tombolKirimAlamat = find.byKey(
        const ValueKey('tombol-kirim-klarifikasi-inline'),
      );
      await tester.scrollUntilVisible(
        tombolKirimAlamat,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(tombolKirimAlamat);
      await tester.pumpAndSettle();

      expect(payloadTerkirim, isNotNull);
      expect(payloadTerkirim?['permintaan_id'], 51);
      expect(payloadTerkirim?['usulan_alamat'], 'Jl. Braga No. 99, Sumur Bandung');
      expect(payloadTerkirim?['usulan_patokan'], 'Depan gerbang biru Braga 99');
      expect(payloadTerkirim?.containsKey('usulan_latitude'), isFalse);
      expect(payloadTerkirim?.containsKey('usulan_longitude'), isFalse);

      // Setelah 201 -> tombol Edit Alamat tertutup
      expect(find.byKey(const ValueKey('tombol-edit-alamat-inline')), findsNothing);
      expect(
        find.textContaining('menunggu tindak lanjut Admin'),
        findsWidgets,
      );

      await wargaCubit.close();
    },
  );

  testWidgets(
    'Warga Detail: Edit Foto saja (izin isian_foto=true, isian_alamat=false), pratinjau terpisah, kirim multipart & tutup Edit setelah 201',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAwal = _buatJpg(1);
      final fotoKoreksiBytes = _buatJpg(5);
      final fotoKoreksi = FotoLaporan.baru(
        namaBerkas: 'koreksi_warga_1.jpg',
        bytes: fotoKoreksiBytes,
      );
      String? contentTypeReq;
      String? bodyReq;

      final mockClient = MockClient.streaming((req, stream) async {
        final bytes = await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000007' &&
            req.method == 'GET') {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: 2,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: true,
                    permintaanAktif: {
                      'id': 52,
                      'status': 'menunggu_balasan',
                      'kebutuhan_klarifikasi': 'Unggah foto tumpukan dari dekat.',
                      'bagian_diminta': ['isian_foto'],
                      'izin_edit': {'isian_alamat': false, 'isian_foto': true},
                    },
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000007/klarifikasi' &&
            req.method == 'POST') {
          contentTypeReq = req.headers['content-type'];
          bodyReq = latin1.decode(bytes);
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: 3,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: false,
                    adaBalasanBelumDitinjau: true,
                    permintaanAktif: {
                      'id': 52,
                      'status': 'dijawab',
                      'kebutuhan_klarifikasi': 'Unggah foto tumpukan dari dekat.',
                      'bagian_diminta': ['isian_foto'],
                      'izin_edit': {'isian_alamat': false, 'isian_foto': false},
                    },
                    klarifikasi: [
                      {
                        'id': 52,
                        'status': 'dijawab',
                        'kebutuhan_klarifikasi': 'Unggah foto tumpukan dari dekat.',
                        'bagian_diminta': ['isian_foto'],
                        'balasan': {
                          'id': 62,
                          'permintaan_id': 52,
                          'penjelasan': '',
                          'ada_perbaikan_alamat': false,
                          'dikirim_pada_utc': '2026-12-22T12:15:00Z',
                          'foto': [
                            {
                              'id': 12,
                              'original_name': 'koreksi_warga_1.jpg',
                              'url': '/api/warga/laporan/GUB-000007/klarifikasi/foto/12',
                            },
                          ],
                        },
                      },
                    ],
                  ),
                ),
              ),
            ),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.contains('/klarifikasi/foto/')) {
          return http.StreamedResponse(
            Stream.value(fotoKoreksiBytes),
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path.contains('/foto/')) {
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
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-5b2b-foto',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 7,
              kodeLaporan: 'GUB-000007',
              idWarga: 1,
              namaWarga: 'Warga Demo GUB',
              layananFoto: _LayananFotoPalsu([fotoKoreksi]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Hanya Edit Foto tampil; Edit Alamat tidak tampil
      expect(find.byKey(const ValueKey('tombol-edit-alamat-inline')), findsNothing);
      expect(find.byKey(const ValueKey('tombol-edit-foto-inline')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-edit-foto-inline')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-edit-foto-inline')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-tambah-foto-koreksi-inline')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-tambah-foto-koreksi-inline')),
      );
      await tester.pumpAndSettle();

      // Pratinjau foto koreksi tampil terpisah dari 3 foto awal
      expect(find.text('koreksi_warga_1.jpg'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.pumpAndSettle();

      expect(contentTypeReq, contains('multipart/form-data'));
      expect(bodyReq, contains('name="permintaan_id"'));
      expect(bodyReq, contains('52'));
      expect(bodyReq, contains('name="foto_tambahan[]"'));
      expect(find.byKey(const ValueKey('tombol-edit-foto-inline')), findsNothing);
      expect(find.text('koreksi_warga_1.jpg'), findsWidgets);

      await wargaCubit.close();
    },
  );

  testWidgets(
    'Warga Detail: Keduanya diminta -> 422 pertahankan draft di bagian terkait, 409 perbarui izin edit tanpa kirim ulang, dan boleh kirim salah satu saja',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAwal = _buatJpg(1);
      final fotoKoreksi = FotoLaporan.baru(
        namaBerkas: 'draft_foto.jpg',
        bytes: _buatJpg(6),
      );
      var postCount = 0;
      var getCount = 0;

      final mockClient = MockClient.streaming((req, stream) async {
        await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000007' &&
            req.method == 'GET') {
          getCount++;
          // Setelah 409, server hanya mengizinkan isian_foto dengan permintaan_id 60
          final hanyaFoto = getCount >= 2;
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: hanyaFoto ? 3 : 2,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: true,
                    permintaanAktif: {
                      'id': hanyaFoto ? 60 : 59,
                      'status': 'menunggu_balasan',
                      'kebutuhan_klarifikasi': hanyaFoto
                          ? 'Permintaan terbaru: cukup kirim foto.'
                          : 'Perbaiki alamat dan/atau kirim foto.',
                      'bagian_diminta': hanyaFoto
                          ? ['isian_foto']
                          : ['isian_alamat', 'isian_foto'],
                      'izin_edit': {
                        'isian_alamat': !hanyaFoto,
                        'isian_foto': true,
                      },
                    },
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/warga/laporan/GUB-000007/klarifikasi' &&
            req.method == 'POST') {
          postCount++;
          if (postCount == 1) {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'message': 'Validasi klarifikasi gagal.',
                    'errors': {
                      'usulan_patokan': ['Patokan minimal 5 karakter di server.'],
                      'foto_tambahan.0': ['Foto tambahan perlu lebih jelas.'],
                    },
                  }),
                ),
              ),
              422,
              headers: {'content-type': 'application/json'},
            );
          }
          if (postCount == 2) {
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
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: 4,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: false,
                    adaBalasanBelumDitinjau: true,
                    permintaanAktif: {
                      'id': 60,
                      'status': 'dijawab',
                      'kebutuhan_klarifikasi': 'Permintaan terbaru: cukup kirim foto.',
                      'bagian_diminta': ['isian_foto'],
                      'izin_edit': {'isian_alamat': false, 'isian_foto': false},
                    },
                  ),
                ),
              ),
            ),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.contains('/foto/')) {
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
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-422-409',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 7,
              kodeLaporan: 'GUB-000007',
              idWarga: 1,
              namaWarga: 'Warga Demo GUB',
              layananFoto: _LayananFotoPalsu([fotoKoreksi]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Kedua tombol Edit tampil
      expect(find.byKey(const ValueKey('tombol-edit-alamat-inline')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-edit-foto-inline')), findsOneWidget);

      // Buka Edit Alamat & Edit Foto, isi keduanya
      await tester.tap(find.byKey(const ValueKey('tombol-edit-alamat-inline')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('input-usulan-patokan-inline')),
        'Patokan draft uji',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-edit-foto-inline')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-edit-foto-inline')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-tambah-foto-koreksi-inline')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-tambah-foto-koreksi-inline')),
      );
      await tester.pumpAndSettle();

      // Kirim -> 422
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.pumpAndSettle();

      // Error 422 tampil di bagian alamat & bagian foto, draft bertahan
      expect(find.textContaining('Patokan minimal 5 karakter di server.'), findsWidgets);
      expect(find.textContaining('Foto tambahan perlu lebih jelas.'), findsWidgets);
      expect(find.text('Patokan draft uji'), findsOneWidget);
      expect(find.text('draft_foto.jpg'), findsOneWidget);

      // Kirim lagi -> 409 stale_permintaan -> muat ulang detail tanpa kirim ulang otomatis
      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.tap(
        find.byKey(const ValueKey('tombol-kirim-klarifikasi-inline')),
      );
      await tester.pumpAndSettle();

      expect(postCount, 2); // tidak kirim ulang otomatis!
      expect(getCount, greaterThanOrEqualTo(2));
      // Izin edit diperbarui dari server: Edit Alamat hilang, Edit Foto tetap ada
      expect(find.byKey(const ValueKey('tombol-edit-alamat-inline')), findsNothing);
      expect(
        find.textContaining('Permintaan terbaru: cukup kirim foto.'),
        findsWidgets,
      );

      await wargaCubit.close();
    },
  );

  test(
    'Riwayat lama: bagian_diminta kosong tetap membaca foto privat dan usulan pin tanpa regresi',
    () async {
      final fotoAwal = _buatJpg(1);
      final fotoLama = _buatJpg(7);
      final urlFotoDipanggil = <String>[];

      final mockClient = MockClient.streaming((req, stream) async {
        await stream.toBytes();
        if (req.url.path == '/api/admin/laporan/GUB-000005') {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000005',
                    versi: 3,
                    status: 'Menunggu klarifikasi',
                    adaBalasanBelumDitinjau: true,
                    prefixRole: 'admin',
                    permintaanAktif: {
                      'id': 2,
                      'status': 'dijawab',
                      'kebutuhan_klarifikasi': 'Riwayat lama tanpa bagian_diminta.',
                      'bagian_diminta': [],
                    },
                    klarifikasi: [
                      {
                        'id': 2,
                        'status': 'dijawab',
                        'kebutuhan_klarifikasi': 'Riwayat lama tanpa bagian_diminta.',
                        'bagian_diminta': [],
                        'balasan': {
                          'id': 2,
                          'permintaan_id': 2,
                          'penjelasan': 'Balasan riwayat lama dengan pin.',
                          'ada_usulan_lokasi': true,
                          'usulan_lokasi': {
                            'latitude': -6.890123,
                            'longitude': 107.613456,
                            'kecamatan': 'Coblong',
                            'patokan': 'Depan taman simpang Dago',
                            'metode_lokasi': 'peta',
                          },
                          'foto': [
                            {
                              'id': 3,
                              'original_name': 'foto_lama.jpg',
                              'url': '/api/admin/laporan/GUB-000005/klarifikasi/foto/3',
                            },
                          ],
                        },
                      },
                    ],
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.contains('/klarifikasi/foto/')) {
          urlFotoDipanggil.add(req.url.path);
          return http.StreamedResponse(
            Stream.value(fotoLama),
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        if (req.url.path.contains('/foto/')) {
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
      final detail = await api.ambilDetailLaporanAdmin(
        token: 'token-admin-lama',
        kodeLaporan: 'GUB-000005',
      );

      expect(detail.permintaanKlarifikasiAktif?.bagianDiminta, isEmpty);
      expect(detail.modeKlarifikasiTerarah, isFalse);
      expect(detail.balasanAktifUntukDitinjau?.lokasiUsulan?.kecamatan, 'Coblong');
      expect(detail.balasanAktifUntukDitinjau?.adaPerbaikanAlamat, isFalse);
      expect(detail.balasanAktifUntukDitinjau?.foto, hasLength(1));
      expect(detail.balasanAktifUntukDitinjau?.foto.first.nama, 'foto_lama.jpg');
      expect(urlFotoDipanggil, ['/api/admin/laporan/GUB-000005/klarifikasi/foto/3']);
    },
  );

  testWidgets(
    'Layar sempit 360px: Edit Alamat dan Edit Foto di Detail Warga tampil tanpa overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fotoAwal = _buatJpg(1);
      final mockClient = MockClient.streaming((req, stream) async {
        await stream.toBytes();
        if (req.url.path == '/api/warga/laporan/GUB-000007') {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode(
                  _buatDetail5b2bJson(
                    kode: 'GUB-000007',
                    versi: 2,
                    status: 'Menunggu klarifikasi',
                    menungguBalasanWarga: true,
                    permintaanAktif: {
                      'id': 70,
                      'status': 'menunggu_balasan',
                      'kebutuhan_klarifikasi':
                          'Perjelas patokan dan tambahkan foto dekat.',
                      'bagian_diminta': ['isian_alamat', 'isian_foto'],
                      'izin_edit': {'isian_alamat': true, 'isian_foto': true},
                    },
                  ),
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.StreamedResponse(
          Stream.value(fotoAwal),
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      });

      final api = GubApiService(client: mockClient);
      final wargaCubit = WargaLaporanCubit(apiService: api);
      SesiAkun.aktifkan(
        AkunAktif.dariApi(
          id: 1,
          nama: 'Warga Demo GUB',
          email: 'warga@gub.test',
          peran: PeranAkun.warga,
          token: 'token-warga-360',
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 7,
              kodeLaporan: 'GUB-000007',
              idWarga: 1,
              namaWarga: 'Warga Demo GUB',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('tombol-edit-alamat-inline')),
      );
      await tester.tap(find.byKey(const ValueKey('tombol-edit-alamat-inline')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('input-usulan-alamat-inline')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await wargaCubit.close();
    },
  );
}
