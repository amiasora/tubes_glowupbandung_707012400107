import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/jadwal_admin_api.dart';
import 'kerangka_warga.dart';

/// Panel bersama untuk menampilkan status penyelesaian, waktu WIB, badge VALID
/// (hanya jika dikonfirmasi server `VALID`), catatan penyelesaian, dan foto after
/// privat pada Detail Penugasan Petugas (7C), Detail Laporan Warga (7D), serta
/// Detail Jadwal Admin (7D).
class PanelBuktiAfterApi extends StatelessWidget {
  const PanelBuktiAfterApi({
    super.key = const ValueKey('panel-hasil-selesai-api'),
    required this.kodeLaporan,
    required this.buktiAfter,
    this.selesaiPadaUtc,
    this.sedangMemuat = false,
    this.tampilkanStatusSelesai = true,
    this.tampilkanMetrikLokasi = true,
    this.judul = 'Hasil Penyelesaian & Foto After',
    this.onMuatUlang,
  });

  final String kodeLaporan;
  final BuktiAfterPenugasanApi? buktiAfter;
  final DateTime? selesaiPadaUtc;
  final bool sedangMemuat;
  final bool tampilkanStatusSelesai;
  final bool tampilkanMetrikLokasi;
  final String judul;
  final VoidCallback? onMuatUlang;

  void _pratinjauPenuh(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Foto After · $kodeLaporan',
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final after = buktiAfter;
    final waktuSelesai = after?.selesaiPadaUtc ?? selesaiPadaUtc;

    return PanelGlow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(judul, style: tema.textTheme.titleMedium),
              if (tampilkanStatusSelesai)
                const LabelGlow('Selesai', icon: Icons.task_alt),
              if (after?.isValid == true)
                const LabelGlow(
                  'VALID',
                  key: ValueKey('badge-after-valid'),
                  icon: Icons.verified_outlined,
                )
              else if (after?.isDisetujuiAdmin == true)
                const LabelGlow(
                  'Disetujui Admin',
                  key: ValueKey('badge-after-disetujui-admin'),
                  icon: Icons.verified_user_outlined,
                )
              else if (after?.isPerluVerifikasiLokasi == true)
                const LabelGlow(
                  'Perlu Verifikasi Lokasi',
                  key: ValueKey('badge-after-perlu-verifikasi'),
                  icon: Icons.hourglass_top_outlined,
                )
              else if (after?.isDimintaFotoUlang == true)
                const LabelGlow(
                  'Diminta Foto Ulang',
                  key: ValueKey('badge-after-diminta-ulang'),
                  icon: Icons.replay_outlined,
                ),
            ],
          ),
          if (waktuSelesai != null)
            Text(
              'Diselesaikan: ${KonversiWaktuJadwal.formatWaktuWib(waktuSelesai)}',
              style: tema.textTheme.bodySmall,
            ),
          if (after?.waktuPengambilanUtc case final waktuFoto?)
            Text(
              'Waktu pengambilan foto after: ${KonversiWaktuJadwal.formatWaktuWib(waktuFoto)}',
              style: tema.textTheme.bodySmall,
            ),
          if (tampilkanMetrikLokasi &&
              (after?.jarakMeter != null || after?.akurasiMeter != null))
            Text(
              [
                if (after?.jarakMeter != null)
                  'Jarak ke titik: ${after!.jarakMeter!.toStringAsFixed(1)} m',
                if (after?.akurasiMeter != null)
                  'Akurasi: ±${after!.akurasiMeter!.toStringAsFixed(1)} m',
              ].join(' · '),
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
          if (after?.catatanPenyelesaian case final cat?
              when cat.trim().isNotEmpty) ...[
            Text('Catatan penyelesaian', style: tema.textTheme.titleSmall),
            SelectableText(cat.trim()),
          ],
          if (after?.catatanAdmin case final catAdmin?
              when catAdmin.trim().isNotEmpty) ...[
            Text('Catatan Admin', style: tema.textTheme.titleSmall),
            SelectableText(catAdmin.trim()),
          ],
          if (after?.ditinjauPadaUtc case final waktuTinjau?)
            Text(
              'Ditinjau Admin: ${KonversiWaktuJadwal.formatWaktuWib(waktuTinjau)}'
              '${after?.namaAdminPeninjau != null ? ' · ${after!.namaAdminPeninjau}' : ''}',
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
          if (after?.bytes case final bytes?)
            InkWell(
              key: const ValueKey('foto-after-tersimpan-api'),
              onTap: () => _pratinjauPenuh(context, bytes),
              borderRadius: BorderRadius.circular(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: Image.memory(
                    bytes,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            )
          else if (after?.gagalUnduh == true) ...[
            DecoratedBox(
              key: const ValueKey('galat-unduh-foto-after-api'),
              decoration: BoxDecoration(
                color: skema.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 18,
                      color: skema.onErrorContainer,
                    ),
                    Expanded(
                      child: Text(
                        after?.pesanGagalUnduh ??
                            'Foto after belum berhasil diunduh dari server. Coba muat ulang.',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: skema.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onMuatUlang != null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: sedangMemuat ? null : onMuatUlang,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Muat ulang foto after'),
                ),
              ),
          ] else if (sedangMemuat)
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                LinearProgressIndicator(
                  semanticsLabel: 'Memuat foto after privat',
                ),
                Text('Memuat foto after privat…'),
              ],
            )
          else
            Text(
              'Foto after belum tersedia.',
              key: const ValueKey('foto-after-belum-tersedia-api'),
              style: tema.textTheme.bodySmall?.copyWith(
                color: skema.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
