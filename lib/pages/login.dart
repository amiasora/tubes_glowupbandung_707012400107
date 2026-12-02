import 'package:flutter/material.dart';

import '../services/sesi_akun.dart';
import '../theme/app_theme.dart';
import '../widgets/kerangka_warga.dart';

class HalamanLogin extends StatefulWidget {
  const HalamanLogin({
    super.key,
  });

  @override
  State<HalamanLogin> createState() =>
      _HalamanLoginState();
}

class _HalamanLoginState
    extends State<HalamanLogin> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();

  bool _sibuk = false;
  bool _sembunyikanSandi = true;

  String? _galat;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();

    super.dispose();
  }

  Future<void> _masuk() async {
    if (
      _sibuk ||
      !(_form.currentState?.validate() ?? false)
    ) {
      return;
    }

    setState(() {
      _sibuk = true;
      _galat = null;
    });

    FocusScope.of(context).unfocus();

    try {
      final akun = await SesiAkun.periksaKredensial(
        email: _email.text,
        kataSandi: _sandi.text,
      );

      if (
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true
      ) {
        return;
      }

      if (akun == null) {
        setState(() {
          _galat =
              'Email atau kata sandi tidak sesuai.';
        });

        return;
      }

      SesiAkun.aktifkan(akun);

      Navigator.of(context)
          .pushNamedAndRemoveUntil<Object?>(
            '/',
            (_) => false,
          );
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _galat =
            'Akun belum dapat dimuat. '
            'Coba masuk kembali.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _sibuk = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, batas) {
            final lebar = batas.maxWidth >= 900;
            final form = _formMasuk(context);

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: lebar ? 32 : 16,
                vertical: lebar ? 34 : 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: lebar
                      ? (
                          batas.maxHeight - 68
                        ).clamp(
                          0.0,
                          double.infinity,
                        )
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: lebar ? 1060 : 480,
                    ),
                    child: lebar
                        ? Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            spacing: 28,
                            children: [
                              Expanded(
                                child: _pengantar(
                                  context,
                                  true,
                                ),
                              ),
                              Expanded(
                                child: form,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            spacing: 16,
                            children: [
                              _pengantar(
                                context,
                                false,
                              ),
                              form,
                            ],
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pengantar(
    BuildContext context,
    bool lebar,
  ) {
    final tema = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [
            AppTheme.biruDalam,
            AppTheme.biruKobalt,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(lebar ? 36 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: lebar ? 18 : 12,
          children: [
            Row(
              spacing: 14,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                LogoGlow(
                  ukuran: lebar ? 64 : 48,
                  bingkaiTerang: true,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        'Glow Up Bandung',
                        style: (lebar
                                ? tema.textTheme.headlineSmall
                                : tema.textTheme.titleLarge)
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                      ),
                      const Text(
                        'Pelaporan Sampah Kota Bandung',
                        style: TextStyle(
                          color: Color(0xFFD6E4FF),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (lebar) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 7,
                  children: [
                    SizedBox(
                      width: 8,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppTheme.jinggaBara,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Text(
                      'Layanan Terpadu · Warga, Admin & Petugas',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Laporkan tumpukan sampah, pantau verifikasi dan pengangkutan.',
                style: tema.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  height: 1.22,
                ),
              ),
              const Text(
                'Satu portal resmi untuk membantu kebersihan ruang publik di seluruh wilayah Kota Bandung.',
                style: TextStyle(
                  color: Color(0xFFDCE8FF),
                  fontSize: 14.5,
                  height: 1.55,
                ),
              ),
            ] else
              const Text(
                'Kirim laporan sampah, pantau verifikasi, dan lihat bukti pengangkutan di wilayah Kota Bandung.',
                style: TextStyle(
                  color: Color(0xFFDCE8FF),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _formMasuk(
    BuildContext context,
  ) {
    final tema = Theme.of(context);

    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        PanelGlow(
          padding: const EdgeInsets.all(22),
          child: AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  const JudulHalamanWarga(
                    judul: 'Masuk',
                    deskripsi:
                        'Gunakan akun Glow Up Bandung Anda.',
                  ),

                  TextFormField(
                    controller: _email,
                    enabled: !_sibuk,
                    autofillHints: const [
                      AutofillHints.username,
                    ],
                    autocorrect: false,
                    keyboardType:
                        TextInputType.emailAddress,
                    textInputAction:
                        TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(
                        Icons.mail_outline,
                      ),
                    ),
                    validator: (nilai) =>
                        nilai == null ||
                            nilai.trim().isEmpty
                        ? 'Masukkan email akun.'
                        : null,
                  ),

                  TextFormField(
                    controller: _sandi,
                    enabled: !_sibuk,
                    autofillHints: const [
                      AutofillHints.password,
                    ],
                    obscureText: _sembunyikanSandi,
                    enableSuggestions: false,
                    autocorrect: false,
                    textInputAction:
                        TextInputAction.done,
                    onFieldSubmitted: (_) {
                      _masuk();
                    },
                    decoration: InputDecoration(
                      labelText: 'Kata sandi',
                      prefixIcon: const Icon(
                        Icons.lock_outline,
                      ),
                      suffixIcon: IconButton(
                        tooltip: _sembunyikanSandi
                            ? 'Tampilkan kata sandi'
                            : 'Sembunyikan kata sandi',
                        onPressed: _sibuk
                            ? null
                            : () {
                                setState(() {
                                  _sembunyikanSandi =
                                      !_sembunyikanSandi;
                                });
                              },
                        icon: Icon(
                          _sembunyikanSandi
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (nilai) =>
                        nilai == null || nilai.isEmpty
                        ? 'Masukkan kata sandi.'
                        : null,
                  ),

                  if (_galat case final pesan?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        pesan,
                        style: TextStyle(
                          color: tema.colorScheme.error,
                        ),
                      ),
                    ),

                  FilledButton.icon(
                    onPressed: _sibuk
                        ? null
                        : _masuk,
                    icon: _sibuk
                        ? const SizedBox.square(
                            dimension: 18,
                            child:
                                CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                          )
                        : const Icon(
                            Icons.arrow_forward,
                          ),
                    label: Text(
                      _sibuk
                          ? 'Memeriksa akun…'
                          : 'Masuk',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        Card(
          child: ExpansionTile(
            leading: const Icon(
              Icons.people_outline,
            ),
            title: const Text(
              'Pilih akun demo',
            ),
            childrenPadding:
                const EdgeInsets.fromLTRB(
                  14,
                  0,
                  14,
                  12,
                ),
            expandedCrossAxisAlignment:
                CrossAxisAlignment.stretch,
            children: [
              const SelectableText(
                'Kata sandi semua akun demo '
                '${SesiAkun.kataSandiDemo}',
              ),

              for (
                final akun
                    in SesiAkun.daftarDemo.entries
              )
                ListTile(
                  title: Text(
                    akun.value.label,
                  ),
                  subtitle: Text(
                    akun.key,
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward,
                    size: 18,
                  ),
                  onTap: _sibuk
                      ? null
                      : () {
                          setState(() {
                            _email.text = akun.key;
                            _sandi.text =
                                SesiAkun.kataSandiDemo;
                            _galat = null;
                          });
                        },
                ),
            ],
          ),
        ),
      ],
    );
  }
}