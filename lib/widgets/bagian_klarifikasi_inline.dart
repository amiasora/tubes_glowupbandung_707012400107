import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/foto_laporan.dart';
import '../models/klarifikasi_laporan.dart';
import 'kerangka_warga.dart';

/// Ringkasan perbandingan perbaikan alamat/patokan (sebelumnya vs usulan)
/// yang dipakai bersama pada kartu riwayat klarifikasi dan panel keputusan Admin.
class PanelPerbandinganAlamatKlarifikasi extends StatelessWidget {
  const PanelPerbandinganAlamatKlarifikasi({
    super.key,
    required this.perbaikan,
    this.fallbackAlamatSebelumnya,
    this.fallbackPatokanSebelumnya,
    this.tampilkanBadgeDiterapkan = true,
  });

  final PerbaikanAlamatKlarifikasi perbaikan;
  final String? fallbackAlamatSebelumnya;
  final String? fallbackPatokanSebelumnya;
  final bool tampilkanBadgeDiterapkan;

  String _gabungAlamatPatokan(String? alamat, String? patokan) {
    final bagian = <String>[];
    final a = alamat?.trim() ?? '';
    final p = patokan?.trim() ?? '';
    if (a.isNotEmpty) bagian.add('Alamat: $a');
    if (p.isNotEmpty) bagian.add('Patokan: $p');
    return bagian.isEmpty ? '-' : bagian.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final alamatLama = perbaikan.alamatSebelumnya ?? fallbackAlamatSebelumnya;
    final patokanLama =
        perbaikan.patokanSebelumnya ?? fallbackPatokanSebelumnya;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: skema.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: skema.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(Icons.home_work_outlined, size: 18, color: skema.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Perbaikan alamat/patokan',
                  style: tema.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          _BarisAlamat(
            label: 'Alamat/patokan sebelumnya',
            isi: _gabungAlamatPatokan(alamatLama, patokanLama),
          ),
          _BarisAlamat(
            label: 'Usulan perbaikan Warga',
            isi: _gabungAlamatPatokan(
              perbaikan.usulanAlamat,
              perbaikan.usulanPatokan,
            ),
            disorot: true,
          ),
          if (tampilkanBadgeDiterapkan && perbaikan.diterapkan)
            const LabelGlow(
              'Perbaikan alamat diterapkan',
              icon: Icons.where_to_vote_outlined,
            ),
        ],
      ),
    );
  }
}

class _BarisAlamat extends StatelessWidget {
  const _BarisAlamat({
    required this.label,
    required this.isi,
    this.disorot = false,
  });

  final String label;
  final String isi;
  final bool disorot;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          label,
          style: tema.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: disorot ? skema.primary : skema.onSurfaceVariant,
          ),
        ),
        SelectableText(isi, style: tema.textTheme.bodySmall),
      ],
    );
  }
}

/// Panel tombol & editor inline untuk perbaikan alamat/patokan langsung di
/// kartu Lokasi Detail Laporan Warga. Koordinat tetap hanya-baca.
class PanelEditAlamatKlarifikasi extends StatelessWidget {
  const PanelEditAlamatKlarifikasi({
    super.key,
    required this.instruksiAdmin,
    required this.sedangEdit,
    required this.terkunci,
    required this.alamatController,
    required this.patokanController,
    required this.alamatFocusNode,
    required this.onBukaEdit,
    required this.onTutupEdit,
    this.pesanError = const <String>[],
  });

  final String instruksiAdmin;
  final bool sedangEdit;
  final bool terkunci;
  final TextEditingController alamatController;
  final TextEditingController patokanController;
  final FocusNode alamatFocusNode;
  final VoidCallback onBukaEdit;
  final VoidCallback onTutupEdit;
  final List<String> pesanError;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: skema.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: pesanError.isNotEmpty ? skema.error : skema.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 6,
            children: [
              Icon(
                Icons.edit_location_alt_outlined,
                size: 18,
                color: skema.primary,
              ),
              Expanded(
                child: Text(
                  'Perbaikan Alamat/Patokan Diminta',
                  style: tema.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Text(
            'Instruksi Admin: $instruksiAdmin',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!sedangEdit)
                FilledButton.tonalIcon(
                  key: const ValueKey('tombol-edit-alamat-inline'),
                  onPressed: terkunci ? null : onBukaEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit Alamat'),
                )
              else
                TextButton(
                  onPressed: terkunci ? null : onTutupEdit,
                  child: const Text('Tutup editor'),
                ),
            ],
          ),
          if (sedangEdit) ...[
            Text(
              'Koordinat pin laporan tetap hanya baca pada klarifikasi ini.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            TextField(
              key: const ValueKey('input-usulan-alamat-inline'),
              controller: alamatController,
              focusNode: alamatFocusNode,
              enabled: !terkunci,
              maxLength: 255,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Usulan alamat (maks. 255 karakter)',
                hintText: 'Contoh: Jl. Braga No. 88, Kecamatan Sumur Bandung',
              ),
            ),
            TextField(
              key: const ValueKey('input-usulan-patokan-inline'),
              controller: patokanController,
              enabled: !terkunci,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Usulan patokan (5–500 karakter jika diisi)',
                hintText: 'Contoh: Sebelah gerbang utara Braga dekat halte',
              ),
            ),
          ],
          if (pesanError.isNotEmpty)
            _KotakErrorBagian(
              key: const ValueKey('error-bagian-alamat-inline'),
              pesan: pesanError,
            ),
        ],
      ),
    );
  }
}

/// Panel tombol & editor inline untuk menambah 1–3 foto koreksi langsung di
/// bagian Foto Detail Laporan Warga, terpisah dari 3 foto awal.
class PanelEditFotoKlarifikasi extends StatelessWidget {
  const PanelEditFotoKlarifikasi({
    super.key,
    required this.instruksiAdmin,
    required this.sedangEdit,
    required this.terkunci,
    required this.memilihFoto,
    required this.fotoKoreksi,
    required this.fotoFocusNode,
    required this.onBukaEdit,
    required this.onTutupEdit,
    required this.onTambahFoto,
    required this.onHapusFoto,
    this.pesanError = const <String>[],
  });

  final String instruksiAdmin;
  final bool sedangEdit;
  final bool terkunci;
  final bool memilihFoto;
  final List<FotoLaporan> fotoKoreksi;
  final FocusNode fotoFocusNode;
  final VoidCallback onBukaEdit;
  final VoidCallback onTutupEdit;
  final VoidCallback onTambahFoto;
  final void Function(int indeks) onHapusFoto;
  final List<String> pesanError;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: skema.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: pesanError.isNotEmpty ? skema.error : skema.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 6,
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                size: 18,
                color: skema.primary,
              ),
              Expanded(
                child: Text(
                  'Foto Koreksi Diminta',
                  style: tema.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Text(
            'Instruksi Admin: $instruksiAdmin',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!sedangEdit)
                FilledButton.tonalIcon(
                  key: const ValueKey('tombol-edit-foto-inline'),
                  onPressed: terkunci ? null : onBukaEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit Foto'),
                )
              else
                TextButton(
                  onPressed: terkunci ? null : onTutupEdit,
                  child: const Text('Tutup editor'),
                ),
            ],
          ),
          if (sedangEdit) ...[
            Text(
              'Unggah 1–3 foto koreksi (JPEG/PNG, maks. 2 MB per foto). '
              'Foto koreksi ditampilkan terpisah dari tiga foto laporan awal.',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('tombol-tambah-foto-koreksi-inline'),
                  focusNode: fotoFocusNode,
                  onPressed: (terkunci || memilihFoto || fotoKoreksi.length >= 3)
                      ? null
                      : onTambahFoto,
                  icon: memilihFoto
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(
                    memilihFoto
                        ? 'Menyiapkan foto…'
                        : 'Tambah Foto Koreksi (${fotoKoreksi.length}/3)',
                  ),
                ),
              ],
            ),
            if (fotoKoreksi.isNotEmpty)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < fotoKoreksi.length; i++)
                    SizedBox(
                      width: 156,
                      child: Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.memory(
                              Uint8List.fromList(fotoKoreksi[i].dataFoto),
                              height: 96,
                              fit: BoxFit.cover,
                              errorBuilder: (_, error, stack) => Container(
                                height: 96,
                                alignment: Alignment.center,
                                color: skema.surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    fotoKoreksi[i].namaBerkas,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tema.textTheme.bodySmall,
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: terkunci
                                          ? null
                                          : () => onHapusFoto(i),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 16,
                                      ),
                                      label: const Text('Hapus'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
          if (pesanError.isNotEmpty)
            _KotakErrorBagian(
              key: const ValueKey('error-bagian-foto-inline'),
              pesan: pesanError,
            ),
        ],
      ),
    );
  }
}

/// Panel pengiriman perubahan klarifikasi langsung di Detail Laporan Warga.
class PanelKirimKlarifikasiInline extends StatelessWidget {
  const PanelKirimKlarifikasiInline({
    super.key,
    required this.penjelasanController,
    required this.sedangMengirim,
    required this.onKirim,
    this.pesanErrorUmum,
    this.conflictCode,
    this.ringkasanBagian = '',
  });

  final TextEditingController penjelasanController;
  final bool sedangMengirim;
  final VoidCallback onKirim;
  final String? pesanErrorUmum;
  final String? conflictCode;
  final String ringkasanBagian;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return PanelGlow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.send_outlined, color: skema.primary),
              Expanded(
                child: Text(
                  'Kirim Perbaikan Klarifikasi',
                  style: tema.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (ringkasanBagian.isNotEmpty)
            Text(
              ringkasanBagian,
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
          TextField(
            key: const ValueKey('input-penjelasan-inline'),
            controller: penjelasanController,
            enabled: !sedangMengirim,
            maxLength: 2000,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Penjelasan tambahan (opsional)',
              hintText:
                  'Tambahkan catatan singkat jika perlu menyertai perbaikan.',
            ),
          ),
          if (pesanErrorUmum != null && pesanErrorUmum!.trim().isNotEmpty)
            _KotakErrorBagian(
              key: const ValueKey('error-umum-klarifikasi-inline'),
              pesan: [
                conflictCode != null
                    ? 'Konflik ($conflictCode): $pesanErrorUmum'
                    : pesanErrorUmum!,
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('tombol-kirim-klarifikasi-inline'),
              onPressed: sedangMengirim ? null : onKirim,
              icon: sedangMengirim
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(
                sedangMengirim ? 'Mengirim perbaikan…' : 'Kirim Perbaikan',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KotakErrorBagian extends StatelessWidget {
  const _KotakErrorBagian({super.key, required this.pesan});

  final List<String> pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: skema.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final teks in pesan)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 16,
                    color: skema.onErrorContainer,
                  ),
                  Expanded(
                    child: Text(
                      teks,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
