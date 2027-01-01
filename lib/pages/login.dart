import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../config/apk_download_config.dart';
import '../cubit/admin_laporan_cubit.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/warga_laporan_cubit.dart';
import '../theme/app_theme.dart';
import '../widgets/kerangka_warga.dart';

typedef PeluncurUrlUnduhan = Future<bool> Function(Uri uri);

class HalamanLogin extends StatefulWidget {
  const HalamanLogin({
    super.key,
    this.tampilkanUnduhAndroid,
    this.peluncurUnduhan,
    this.tampilkanKonfigurasiServerDebug = false,
  });

  final bool? tampilkanUnduhAndroid;
  final PeluncurUrlUnduhan? peluncurUnduhan;

  /// Hanya dapat aktif saat `kDebugMode == true` untuk pengembangan lokal.
  /// Pada build release, panel konfigurasi server selalu nonaktif.
  final bool tampilkanKonfigurasiServerDebug;

  @override
  State<HalamanLogin> createState() =>
      _HalamanLoginState();
}

class _HalamanLoginState
    extends State<HalamanLogin> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _urlApi = TextEditingController(text: GubApiConfig.baseUrl);

  AuthCubit? _authLokal;
  bool _sembunyikanSandi = true;
  bool _sedangMengunduhApk = false;
  String? _infoUrl;

  bool get _perluKartuUnduhAndroid =>
      widget.tampilkanUnduhAndroid ?? kIsWeb;

  Future<void> _unduhApkAndroid() async {
    if (_sedangMengunduhApk) return;
    setState(() => _sedangMengunduhApk = true);

    try {
      final uri = ApkDownloadConfig.downloadUri;
      final peluncur = widget.peluncurUnduhan;
      final berhasil = peluncur != null
          ? await peluncur(uri)
          : await launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
              webOnlyWindowName: '_blank',
            );
      if (!mounted) return;
      if (!berhasil) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Tautan unduhan APK belum dapat dibuka. Coba kembali melalui browser.',
              ),
            ),
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Gagal memulai unduhan APK Android. Periksa koneksi lalu coba lagi.',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _sedangMengunduhApk = false);
      }
    }
  }

  AuthCubit _dapatkanAuthCubit() {
    try {
      return context.read<AuthCubit>();
    } catch (_) {
      return _authLokal ??= AuthCubit();
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    _urlApi.dispose();
    _authLokal?.close();

    super.dispose();
  }

  Future<void> _masuk(AuthCubit authCubit) async {
    if (
      authCubit.state.sedangMemuat ||
      !(_form.currentState?.validate() ?? false)
    ) {
      return;
    }

    FocusScope.of(context).unfocus();
    final berhasil = await authCubit.masuk(
      email: _email.text,
      password: _sandi.text,
    );

    if (
      !mounted ||
      !berhasil ||
      ModalRoute.of(context)?.isCurrent != true
    ) {
      return;
    }

    try {
      context.read<WargaLaporanCubit>().bersihkan();
    } catch (_) {}
    try {
      context.read<AdminLaporanCubit>().bersihkan();
    } catch (_) {}

    Navigator.of(context)
        .pushNamedAndRemoveUntil<Object?>(
          '/',
          (_) => false,
        );
  }

  void _simpanUrlApi() {
    final nilai = _urlApi.text.trim();
    if (nilai.isEmpty) {
      GubApiConfig.resetBaseUrl();
      _urlApi.text = GubApiConfig.baseUrl;
      setState(() {
        _infoUrl = 'Alamat server dikembalikan ke bawaan (${GubApiConfig.baseUrl}).';
      });
      return;
    }
    final parsed = Uri.tryParse(nilai);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      setState(() {
        _infoUrl = 'Format URL tidak valid. Contoh: http://127.0.0.1:8014';
      });
      return;
    }
    GubApiConfig.setBaseUrl(nilai);
    setState(() {
      _infoUrl = 'Alamat server API diatur ke ${GubApiConfig.baseUrl}.';
    });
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
                horizontal: lebar ? 32 : 20,
                vertical: lebar ? 34 : 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (batas.maxHeight - (lebar ? 68 : 48)).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: lebar ? 1040 : 440,
                    ),
                    child: lebar
                        ? Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.center,
                            spacing: 32,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 16,
                                  children: [
                                    _pengantar(
                                      context,
                                      true,
                                    ),
                                    if (_perluKartuUnduhAndroid)
                                      _kartuUnduhAndroid(context),
                                  ],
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
                            spacing: 20,
                            children: [
                              _pengantar(
                                context,
                                false,
                              ),
                              form,
                              if (_perluKartuUnduhAndroid)
                                _kartuUnduhAndroid(context),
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
                    Flexible(
                      child: Text(
                        'Layanan Terpadu · Warga, Admin & Petugas',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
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

  Widget _kartuUnduhAndroid(BuildContext context) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    final gelap = tema.brightness == Brightness.dark;

    return PanelGlow(
      key: const ValueKey('kartu-unduh-android'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: gelap
                      ? const Color(0xFF1D356F)
                      : AppTheme.biruMuda,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.android_rounded,
                  color: skema.primary,
                  size: 26,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      'Aplikasi Android Glow Up Bandung',
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Gunakan aplikasi native di HP Android dengan akun dan data server yang sama.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: skema.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chipInfoApk(
                context,
                key: const ValueKey('info-versi-apk'),
                ikon: Icons.verified_outlined,
                teks: 'Versi ${ApkDownloadConfig.versionLabel}',
              ),
              _chipInfoApk(
                context,
                key: const ValueKey('info-ukuran-apk'),
                ikon: Icons.storage_outlined,
                teks: 'Ukuran ${ApkDownloadConfig.sizeLabel}',
              ),
              _chipInfoApk(
                context,
                ikon: Icons.phone_android_outlined,
                teks: 'Android 7.0+',
              ),
            ],
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('tombol-unduh-apk-android'),
            onPressed: _sedangMengunduhApk ? null : _unduhApkAndroid,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              backgroundColor: gelap
                  ? const Color(0xFF1D356F)
                  : AppTheme.biruKobalt,
              foregroundColor: Colors.white,
            ),
            icon: _sedangMengunduhApk
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, size: 20),
            label: Text(
              _sedangMengunduhApk
                  ? 'Membuka tautan APK…'
                  : 'Unduh Aplikasi Android',
              textAlign: TextAlign.center,
            ),
          ),
          Text(
            'Berkas resmi: glowup-bandung.apk (langsung dari server Glow Up Bandung).',
            style: tema.textTheme.bodySmall?.copyWith(
              color: skema.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipInfoApk(
    BuildContext context, {
    Key? key,
    required IconData ikon,
    required String teks,
  }) {
    final tema = Theme.of(context);
    final skema = tema.colorScheme;
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: skema.surfaceContainerLow,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: skema.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(ikon, size: 14, color: skema.primary),
          Flexible(
            child: Text(
              teks,
              style: tema.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: skema.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _formMasuk(
    BuildContext context,
  ) {
    final tema = Theme.of(context);
    final authCubit = _dapatkanAuthCubit();

    return BlocBuilder<AuthCubit, AuthState>(
      bloc: authCubit,
      builder: (context, authState) {
        final sibuk = authState.sedangMemuat;
        final pesanError = authState.pesanError;
        final pesanSesi = authState.pesanSesiBerakhir;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            PanelGlow(
              padding: const EdgeInsets.all(24),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      const JudulHalamanWarga(
                        judul: 'Masuk',
                        deskripsi:
                            'Masuk dengan akun Glow Up Bandung Anda.',
                      ),

                      if (pesanSesi != null)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tema.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 18,
                                  color: tema.colorScheme.onSecondaryContainer,
                                ),
                                Expanded(
                                  child: Text(
                                    pesanSesi,
                                    style: TextStyle(
                                      color:
                                          tema.colorScheme.onSecondaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      TextFormField(
                        key: const ValueKey('login-email'),
                        controller: _email,
                        enabled: !sibuk,
                        autofillHints: const [
                          AutofillHints.username,
                        ],
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => authCubit.bersihkanPesan(),
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(
                            Icons.mail_outline,
                          ),
                        ),
                        validator: (nilai) =>
                            nilai == null || nilai.trim().isEmpty
                            ? 'Masukkan email akun.'
                            : null,
                      ),

                      TextFormField(
                        key: const ValueKey('login-password'),
                        controller: _sandi,
                        enabled: !sibuk,
                        autofillHints: const [
                          AutofillHints.password,
                        ],
                        obscureText: _sembunyikanSandi,
                        enableSuggestions: false,
                        autocorrect: false,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => authCubit.bersihkanPesan(),
                        onFieldSubmitted: (_) {
                          _masuk(authCubit);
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
                            onPressed: sibuk
                                ? null
                                : () {
                                    setState(() {
                                      _sembunyikanSandi = !_sembunyikanSandi;
                                    });
                                  },
                            icon: Icon(
                              _sembunyikanSandi
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (nilai) => nilai == null || nilai.isEmpty
                            ? 'Masukkan kata sandi.'
                            : null,
                      ),

                      if (pesanError != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            pesanError,
                            style: TextStyle(
                              color: tema.colorScheme.error,
                            ),
                          ),
                        ),

                      FilledButton.icon(
                        key: const ValueKey('login-submit'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: sibuk ? null : () => _masuk(authCubit),
                        icon: sibuk
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.arrow_forward,
                              ),
                        label: Text(
                          sibuk ? 'Memeriksa akun…' : 'Masuk',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Layanan pelaporan kebersihan resmi wilayah Bandung Raya.',
                textAlign: TextAlign.center,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),

            if (kDebugMode && widget.tampilkanKonfigurasiServerDebug)
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('Konfigurasi Server API'),
                  subtitle: Text(
                    GubApiConfig.baseUrl,
                    style: tema.textTheme.bodySmall,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('api-base-url-input'),
                      controller: _urlApi,
                      enabled: !sibuk,
                      autocorrect: false,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'URL Backend Laravel',
                        hintText: GubApiConfig.defaultBaseUrl,
                        helperText:
                            'Khusus pengembangan lokal (nonaktif pada release).',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: sibuk ? null : _simpanUrlApi,
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('Terapkan URL'),
                        ),
                        TextButton(
                          onPressed: sibuk
                              ? null
                              : () {
                                  _urlApi.text = GubApiConfig.defaultBaseUrl;
                                  _simpanUrlApi();
                                },
                          child: const Text('Reset bawaan'),
                        ),
                      ],
                    ),
                    if (_infoUrl case final info?) ...[
                      const SizedBox(height: 6),
                      Text(info, style: tema.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}