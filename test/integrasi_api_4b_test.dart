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
import 'package:tubes_glowupbandung_707012400107/cubit/buat_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/cubit/warga_laporan_cubit.dart';
import 'package:tubes_glowupbandung_707012400107/models/foto_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/models/laporan_sampah.dart';
import 'package:tubes_glowupbandung_707012400107/models/titik_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/pages/dashboard_operasional.dart';
import 'package:tubes_glowupbandung_707012400107/pages/riwayat_laporan.dart';
import 'package:tubes_glowupbandung_707012400107/services/gub_api_service.dart';
import 'package:tubes_glowupbandung_707012400107/services/layanan_kamera.dart';
import 'package:tubes_glowupbandung_707012400107/services/pemeriksaan_foto.dart';
import 'package:tubes_glowupbandung_707012400107/services/sesi_akun.dart';

Uint8List _buatJpgBerbeda(int variasi) {
  final gambar = img.Image(width: 160, height: 120);
  for (var y = 0; y < 120; y++) {
    for (var x = 0; x < 160; x++) {
      final pola = switch (variasi) {
        1 => ((x ~/ 16) + (y ~/ 12)) % 2 == 0 ? 220 : 30,
        2 => (math.sin(x / 8.0) * 100 + 125).round(),
        3 => ((x * 2 + y * 3) % 255),
        _ => (math.cos(y / 6.0) * 110 + 130).round(),
      };
      final r = (pola + variasi * 35) % 256;
      final g = (255 - pola + variasi * 17) % 256;
      final b = ((x + y + variasi * 60) % 256);
      gambar.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodeJpg(gambar, quality: 88));
}

Future<FotoLaporan> _siapkanFoto(String nama, int variasi) =>
    PemeriksaanFoto.siapkan(namaBerkas: nama, bytes: _buatJpgBerbeda(variasi));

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
    'Login mengambil profil & role dari /api/user, logout membersihkan sesi & Cubit',
    () async {
      final logRequest = <String>[];
      final mockClient = MockClient((req) async {
        logRequest.add('${req.method} ${req.url.path}');
        if (req.method == 'POST' && req.url.path == '/api/auth/login') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          if (body['email'] == 'warga@bandung.go.id' &&
              body['password'] == 'rahasia123') {
            return http.Response(
              jsonEncode({'token': 'token-warga-abc'}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'message': 'Email atau kata sandi salah.'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.method == 'GET' && req.url.path == '/api/user') {
          expect(req.headers['Authorization'], 'Bearer token-warga-abc');
          return http.Response(
            jsonEncode({
              'id': 42,
              'name': 'Rina Warga API',
              'email': 'warga@bandung.go.id',
              'role': 'warga',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.method == 'POST' && req.url.path == '/api/auth/logout') {
          expect(req.headers['Authorization'], 'Bearer token-warga-abc');
          return http.Response(
            jsonEncode({'message': 'Berhasil keluar.'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final authCubit = AuthCubit(apiService: api);

      // Login gagal 401
      final gagal = await authCubit.masuk(
        email: 'salah@bandung.go.id',
        password: 'wrong',
      );
      expect(gagal, isFalse);
      expect(authCubit.state.terautentikasi, isFalse);
      expect(authCubit.state.pesanError, contains('Email atau kata sandi'));
      expect(SesiAkun.aktif, isNull);

      // Login berhasil -> role & profil dari /api/user
      final sukses = await authCubit.masuk(
        email: 'warga@bandung.go.id',
        password: 'rahasia123',
      );
      expect(sukses, isTrue);
      expect(authCubit.state.terautentikasi, isTrue);
      expect(SesiAkun.aktif?.id, 42);
      expect(SesiAkun.aktif?.nama, 'Rina Warga API');
      expect(SesiAkun.aktif?.peran, PeranAkun.warga);
      expect(SesiAkun.aktif?.modeApi, isTrue);
      // Pastikan token tidak bocor di toString()
      expect(SesiAkun.aktif.toString(), isNot(contains('token-warga-abc')));

      // Logout membersihkan sesi
      await authCubit.keluar();
      expect(authCubit.state.terautentikasi, isFalse);
      expect(SesiAkun.aktif, isNull);
      expect(
        logRequest,
        containsAllInOrder([
          'POST /api/auth/login',
          'GET /api/user',
          'POST /api/auth/logout',
        ]),
      );

      await authCubit.close();
    },
  );

  test(
    'Formulir Warga memakai referensi server, kirim multipart dengan Idempotency-Key & pulih dari 422 kemiripan foto',
    () async {
      final kunciTercatat = <String>[];
      var percobaanKirim = 0;
      String? bodyMultipartSukses;
      String? contentTypeSukses;

      final mockClient = MockClient.streaming((req, bodyStream) async {
        final bytes = await bodyStream.toBytes();
        final textBody = utf8.decode(bytes, allowMalformed: true);

        if (req.method == 'GET' && req.url.path == '/api/referensi/laporan') {
          expect(req.headers['Authorization'], 'Bearer token-warga-4b');
          final payload = jsonEncode({
            'kategori_laporan': [
              {'id': 101, 'kode': 'v14_tumpukan_sampah', 'nama': 'Tumpukan sampah', 'aktif': true},
              {'id': 102, 'kode': 'v14_sampah_liar', 'nama': 'Sampah liar', 'aktif': true},
            ],
            'jenis_sampah': [
              for (var i = 1; i <= 11; i++)
                {'id': 200 + i, 'nama': 'Jenis Standar $i', 'aktif': true},
            ],
          });
          return http.StreamedResponse(
            Stream.value(utf8.encode(payload)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (req.method == 'POST' && req.url.path == '/api/warga/laporan') {
          percobaanKirim++;
          expect(req.headers['Authorization'], 'Bearer token-warga-4b');
          final key = req.headers['Idempotency-Key'] ?? '';
          expect(key, isNotEmpty);
          kunciTercatat.add(key);

          // Percobaan 1: simulasi gagal 422 kemiripan foto dari server
          if (percobaanKirim == 1) {
            final err = jsonEncode({
              'message': 'Foto 1 dan Foto 2 terlalu mirip menurut pemeriksaan server.',
              'errors': {
                'foto_2': [
                  'Foto 1 dan Foto 2 terlalu mirip. Ganti salah satu slot dengan sudut berbeda.',
                ],
              },
            });
            return http.StreamedResponse(
              Stream.value(utf8.encode(err)),
              422,
              headers: {'content-type': 'application/json'},
            );
          }

          // Percobaan 2: simulasi gangguan jaringan sementara (503)
          if (percobaanKirim == 2) {
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode({'message': 'Server sibuk.'}))),
              503,
              headers: {'content-type': 'application/json'},
            );
          }

          // Percobaan 3: sukses 201
          bodyMultipartSukses = textBody;
          contentTypeSukses = req.headers['content-type'];
          final ok = jsonEncode({
            'data': {
              'id': 3,
              'kode_laporan': 'GUB-000003',
              'status': 'Baru',
              'kategori_id': 101,
              'kategori_nama_snapshot': 'Tumpukan Sampah Liar',
              'kecamatan': 'Coblong',
              'alamat': 'Jl. Ir. H. Djuanda No. 10, Coblong',
              'patokan': 'Depan taman simpang Dago',
              'latitude': -6.890123,
              'longitude': 107.613456,
              'deskripsi': 'Tumpukan sampah rumah tangga menumpuk di trotoar.',
              'metode_lokasi': 'peta',
              'waktu_konfirmasi_lokasi_utc': '2026-12-15T05:10:00.000Z',
              'created_at': '2026-12-15T05:15:00.000Z',
            },
          });
          return http.StreamedResponse(
            Stream.value(utf8.encode(ok)),
            201,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      });

      final api = GubApiService(client: mockClient);
      final cubit = BuatLaporanCubit(
        idWarga: 42,
        apiService: api,
        tokenApi: 'token-warga-4b',
        namaWargaApi: 'Rina Warga API',
        cariKeterangan: (_, _) async => 'Jl. Dago Atas, Coblong',
      );

      await cubit.muatReferensi();
      expect(cubit.state.referensiSiap, isTrue);
      expect(cubit.state.daftarKategori, hasLength(2));
      expect(cubit.state.daftarJenisSampah, hasLength(11));

      final titik = TitikLaporan.konfirmasi(
        latitude: -6.890123,
        longitude: 107.613456,
        kecamatan: 'Coblong',
        alamatPeta: 'Jl. Ir. H. Djuanda No. 10, Coblong',
        metodeLokasi: MetodeLokasi.peta,
      );
      cubit.tetapkanLokasi(titik);
      cubit.ubahDeskripsiLokasi('Depan taman simpang Dago');
      cubit.pilihKategori(101);
      cubit.ubahJenisSampah(201, true);
      cubit.ubahJenisSampah(205, true);
      cubit.ubahDeskripsi('Tumpukan sampah rumah tangga menumpuk di trotoar.');

      final waktuJepretSlot1 = DateTime.utc(2026, 12, 15, 5, 11, 30);
      await cubit.terimaFotoKamera(
        1,
        HasilKamera(
          bytes: _buatJpgBerbeda(1),
          namaBerkas: 'slot1.jpg',
          diambilAtUtc: waktuJepretSlot1,
          lokasi: Future.value((
            posisi: PosisiPengambilan(
              latitude: -6.891111,
              longitude: 107.614222,
              waktuUtc: waktuJepretSlot1,
              akurasiMeter: 8.5,
            ),
            alasan: null,
          )),
        ),
      );

      final foto2Galeri = await _siapkanFoto('slot2_galeri.jpg', 2);
      await cubit.terimaFotoGaleri(2, foto2Galeri);

      final waktuJepretSlot3 = DateTime.utc(2026, 12, 15, 5, 12, 0);
      await cubit.terimaFotoKamera(
        3,
        HasilKamera(
          bytes: _buatJpgBerbeda(3),
          namaBerkas: 'slot3.jpg',
          diambilAtUtc: waktuJepretSlot3,
          lokasi: Future.value((
            posisi: null,
            alasan: AlasanPosisiGagal.izinDitolak,
          )),
        ),
      );

      expect(cubit.state.jumlahFotoSiap, 3);

      // Percobaan 1 -> 422 kemiripan foto dari server
      final hasil1 = await cubit.kirim();
      expect(hasil1, isNull);
      expect(cubit.state.hasilSimpan, isNull);
      expect(cubit.state.fieldErrors['foto_2'], isNotEmpty);
      expect(cubit.state.slotFoto[0].pesan, contains('terlalu mirip'));
      expect(cubit.state.slotFoto[1].pesan, contains('terlalu mirip'));
      // Isian form tetap terjaga saat 422
      expect(
        cubit.state.deskripsiLaporan,
        'Tumpukan sampah rumah tangga menumpuk di trotoar.',
      );
      expect(cubit.state.idKategori, 101);
      expect(cubit.state.jenisDipilih, {201, 205});
      expect(cubit.state.lokasi?.kecamatan, 'Coblong');

      // Ganti slot 2 dengan foto baru -> error server bersih tanpa kehilangan isian
      final foto2Baru = await _siapkanFoto('slot2_baru.jpg', 4);
      await cubit.terimaFotoGaleri(2, foto2Baru);
      expect(cubit.state.slotFoto[0].pesan, isNull);
      expect(cubit.state.slotFoto[1].pesan, isNull);
      expect(cubit.state.fieldErrors, isEmpty);

      // Percobaan 2 -> 503 sementara
      final hasil2 = await cubit.kirim();
      expect(hasil2, isNull);
      expect(cubit.state.hasilSimpan, isNull);

      // Percobaan 3 -> retry sukses 201 dengan Idempotency-Key yang sama
      final hasil3 = await cubit.kirim();
      expect(hasil3, isNotNull);
      expect(hasil3!.kodeLaporan, 'GUB-000003');
      expect(hasil3.statusPenanganan, StatusPenanganan.baru);

      // Verifikasi Idempotency-Key sama saat retry kiriman yang sama
      expect(kunciTercatat, hasLength(3));
      expect(kunciTercatat[0], kunciTercatat[1]);
      expect(kunciTercatat[1], kunciTercatat[2]);

      // Verifikasi boundary multipart & semua field wajib/metadata
      expect(contentTypeSukses, contains('multipart/form-data; boundary='));
      expect(bodyMultipartSukses, contains('name="kategori_id"'));
      expect(bodyMultipartSukses, contains('101'));
      expect(bodyMultipartSukses, contains('name="jenis_sampah_ids[0]"'));
      expect(bodyMultipartSukses, contains('name="jenis_sampah_ids[1]"'));
      expect(bodyMultipartSukses, contains('name="waktu_konfirmasi_lokasi_utc"'));
      expect(
        bodyMultipartSukses,
        contains(titik.dikonfirmasiAtUtc.toUtc().toIso8601String()),
      );
      expect(bodyMultipartSukses, contains('name="patokan"'));
      expect(bodyMultipartSukses, contains('Depan taman simpang Dago'));
      expect(bodyMultipartSukses, contains('name="foto_1"'));
      expect(bodyMultipartSukses, contains('name="foto_2"'));
      expect(bodyMultipartSukses, contains('name="foto_3"'));
      // Metadata slot 1 (kamera, lokasi tersedia & terpisah dari pin)
      expect(bodyMultipartSukses, contains('name="foto_metadata[1][asal]"'));
      expect(bodyMultipartSukses, contains('name="foto_metadata[1][status_lokasi]"'));
      expect(bodyMultipartSukses, contains('tersedia'));
      expect(bodyMultipartSukses, contains('name="foto_metadata[1][waktu_jepret_utc]"'));
      expect(bodyMultipartSukses, isNot(contains('waktu_ambil_utc')));
      expect(bodyMultipartSukses, contains('2026-12-15T05:11:30.000Z'));
      expect(bodyMultipartSukses, contains('-6.891111'));
      expect(bodyMultipartSukses, contains('name="foto_metadata[1][akurasi_meter]"'));
      expect(bodyMultipartSukses, isNot(contains('name="foto_metadata[1][akurasi_m]"')));
      expect(bodyMultipartSukses, contains('8.5'));
      // Metadata slot 2 (galeri -> status_lokasi=tidak_berlaku)
      expect(bodyMultipartSukses, contains('name="foto_metadata[2][asal]"'));
      expect(bodyMultipartSukses, contains('galeri'));
      expect(bodyMultipartSukses, contains('name="foto_metadata[2][status_lokasi]"'));
      expect(bodyMultipartSukses, contains('tidak_berlaku'));
      // Metadata slot 3 (kamera tanpa lokasi -> tidak_tersedia)
      expect(bodyMultipartSukses, contains('name="foto_metadata[3][status_lokasi]"'));
      expect(bodyMultipartSukses, contains('tidak_tersedia'));

      // Kiriman baru menghasilkan Idempotency-Key baru
      final kunciLama = cubit.state.kunciKirim;
      cubit.mulaiFormBaru();
      expect(cubit.state.kunciKirim, isNot(equals(kunciLama)));

      await cubit.close();
    },
  );

  testWidgets(
    'Warga & Admin membaca GUB-000003 beserta 3 foto privat via Bearer header dan guard SQLite aktif',
    (tester) async {
      final fotoBytes1 = _buatJpgBerbeda(1);
      final fotoBytes2 = _buatJpgBerbeda(2);
      final fotoBytes3 = _buatJpgBerbeda(3);
      final urlFotoDiminta = <String>[];
      final authFotoDiminta = <String>[];

      final detailJson = {
        'data': {
          'id': 3,
          'kode_laporan': 'GUB-000003',
          'status': 'Baru',
          'status_label': 'Menunggu verifikasi',
          'kategori_id': 101,
          'kategori_nama_snapshot': 'Tumpukan Sampah Liar (Snapshot)',
          'pelapor': {'id': 42, 'name': 'Rina Warga API'},
          'lokasi': {
            'kecamatan': 'Coblong',
            'alamat': 'Jl. Ir. H. Djuanda No. 10, Coblong',
            'patokan': 'Depan taman simpang Dago',
            'latitude': -6.890123,
            'longitude': 107.613456,
            'metode_lokasi': 'peta',
            'waktu_konfirmasi_lokasi_utc': '2026-12-15T05:10:00.000Z',
          },
          'deskripsi': 'Tumpukan sampah rumah tangga menumpuk di trotoar.',
          'created_at': '2026-12-15T05:15:00.000Z',
          'jenis_sampah': [
            {'id': 201, 'nama': 'Plastik', 'aktif': true},
            {'id': 205, 'nama': 'Residu rumah tangga', 'aktif': true},
          ],
          'foto': [
            {
              'slot': 1,
              'nama_berkas': 'slot1.jpg',
              'mime_type': 'image/jpeg',
              'url': '/api/media/laporan/GUB-000003/1',
              'asal': 'kamera',
              'status_lokasi': 'tersedia',
              'waktu_jepret_utc': '2026-12-15T05:11:30.000Z',
              'latitude': -6.891111,
              'longitude': 107.614222,
              'akurasi_meter': 8.5,
            },
            {
              'slot': 2,
              'nama_berkas': 'slot2.jpg',
              'mime_type': 'image/jpeg',
              'url': '/api/media/laporan/GUB-000003/2',
              'asal': 'galeri',
              'status_lokasi': 'tidak_berlaku',
            },
            {
              'slot': 3,
              'nama_berkas': 'slot3.jpg',
              'mime_type': 'image/jpeg',
              'url': '/api/media/laporan/GUB-000003/3',
              'asal': 'kamera',
              'status_lokasi': 'tidak_tersedia',
              'waktu_jepret_utc': '2026-12-15T05:12:00.000Z',
            },
          ],
        },
      };

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/warga/laporan/GUB-000003') {
          expect(req.headers['Authorization'], 'Bearer token-warga-view');
          return http.Response(
            jsonEncode(detailJson),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan') {
          expect(req.headers['Authorization'], 'Bearer token-admin-view');
          expect(req.url.queryParameters['status'], 'Baru');
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 3,
                  'kode_laporan': 'GUB-000003',
                  'status': 'Baru',
                  'kategori_nama_snapshot': 'Tumpukan Sampah Liar (Snapshot)',
                  'kecamatan': 'Coblong',
                  'patokan': 'Depan taman simpang Dago',
                  'created_at': '2026-12-15T05:15:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan/GUB-000003') {
          expect(req.headers['Authorization'], 'Bearer token-admin-view');
          return http.Response(
            jsonEncode(detailJson),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.startsWith('/api/media/laporan/GUB-000003/')) {
          // Token TIDAK BOLEH muncul di URL
          expect(req.url.toString(), isNot(contains('token-')));
          urlFotoDiminta.add(req.url.path);
          authFotoDiminta.add(req.headers['Authorization'] ?? '');
          if (req.url.path.endsWith('/1')) {
            return http.Response.bytes(fotoBytes1, 200);
          }
          if (req.url.path.endsWith('/2')) {
            return http.Response.bytes(fotoBytes2, 200);
          }
          return http.Response.bytes(fotoBytes3, 200);
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);

      // 1. Sesi Warga membuka detail GUB-000003
      final akunWarga = AkunAktif.dariApi(
        id: 42,
        nama: 'Rina Warga API',
        email: 'warga@bandung.go.id',
        peran: PeranAkun.warga,
        token: 'token-warga-view',
      );
      SesiAkun.aktifkan(akunWarga);

      final wargaCubit = WargaLaporanCubit(apiService: api);
      final adminCubit = AdminLaporanCubit(apiService: api);
      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('sesi-warga'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
          ],
          child: const MaterialApp(
            home: DetailLaporanTersimpan(
              idLaporan: 3,
              kodeLaporan: 'GUB-000003',
              idWarga: 42,
              namaWarga: 'Rina Warga API',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GUB-000003'), findsOneWidget);
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.text('Tumpukan Sampah Liar (Snapshot)'), findsWidgets);
      expect(urlFotoDiminta, hasLength(3));
      expect(
        authFotoDiminta.every((h) => h == 'Bearer token-warga-view'),
        isTrue,
      );
      expect(wargaCubit.state.detail?.foto.first.foto.metadata?.akurasiMeter, 8.5);

      // 2. Sesi terpisah Admin membuka Laporan Masuk (?status=Baru) & detail GUB-000003
      urlFotoDiminta.clear();
      authFotoDiminta.clear();
      SesiAkun.keluar();
      wargaCubit.bersihkan();

      final akunAdmin = AkunAktif.dariApi(
        id: 99,
        nama: 'Admin DLH API',
        email: 'admin@bandung.go.id',
        peran: PeranAkun.admin,
        token: 'token-admin-view',
      );
      SesiAkun.aktifkan(akunAdmin);

      await tester.pumpWidget(
        MultiBlocProvider(
          key: const ValueKey('sesi-admin'),
          providers: [
            BlocProvider<AuthCubit>(create: (_) => AuthCubit(apiService: api)),
            BlocProvider<WargaLaporanCubit>.value(value: wargaCubit),
            BlocProvider<AdminLaporanCubit>.value(value: adminCubit),
          ],
          child: MaterialApp(
            home: DashboardAdmin(
              akun: akunAdmin,
              daftarLengkap: true,
              kodeLaporanAwal: 'GUB-000003',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();

      expect(find.text('Laporan Masuk'), findsWidgets);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      expect(find.text('GUB-000003'), findsWidgets);
      expect(find.text('Tumpukan Sampah Liar (Snapshot)'), findsWidgets);
      expect(urlFotoDiminta, hasLength(3));
      expect(
        authFotoDiminta.every((h) => h == 'Bearer token-admin-view'),
        isTrue,
      );
      // Pada Tahap 5B, keputusan verifikasi Admin terhubung ke API untuk status Baru,
      // sedangkan penjadwalan SQLite tetap tidak ditampilkan pada mode API.
      expect(find.byKey(const ValueKey('tombol-simpan-keputusan-api')), findsOneWidget);
      expect(find.text('Jadwalkan Pengangkutan'), findsNothing);

      await wargaCubit.close();
      await adminCubit.close();
    },
  );

  test(
    'Penanganan 401 token ditolak dan 403 akses ditolak pada Cubit Warga & Admin',
    () async {
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/warga/laporan') {
          return http.Response(
            jsonEncode({'message': 'Unauthenticated.'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/admin/laporan') {
          return http.Response(
            jsonEncode({'message': 'Hanya admin yang diizinkan.'}),
            403,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = GubApiService(client: mockClient);
      final wargaCubit = WargaLaporanCubit(apiService: api);
      final adminCubit = AdminLaporanCubit(apiService: api);

      await wargaCubit.muatDaftar(token: 'token-kedaluwarsa');
      expect(wargaCubit.state.sesiDitolak, isTrue);
      expect(wargaCubit.state.statusCodeDaftar, 401);

      await adminCubit.muatDaftar(token: 'token-warga-salah-role', status: 'Baru');
      expect(adminCubit.state.sesiDitolak, isFalse);
      expect(adminCubit.state.statusCodeDaftar, 403);
      expect(adminCubit.state.pesanErrorDaftar, contains('Hanya admin'));

      await wargaCubit.close();
      await adminCubit.close();
    },
  );
}
