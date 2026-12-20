import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:peteng/services/auth_api.dart';
import 'package:peteng/services/google_auth.dart';
import 'package:peteng/theme/app_theme.dart';
import 'package:peteng/widgets/google_recaptcha.dart';

import 'api_config.dart';
import 'home.dart';
import 'sign_up.dart';
import 'verify_email_page.dart';

const String kLogoAsset = 'lib/assets/images/logo_bulet.png';

const bool kShowLogoMarker = true;

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.initialEmail, this.notice});

  final String? initialEmail;
  final String? notice;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();

  final _emailC = TextEditingController();
  final _passC = TextEditingController();
  final _recaptchaKey = GlobalKey<GoogleRecaptchaState>();

  bool _obscure = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;

  String _recaptchaToken = '';
  String? _captchaError;

  @override
  void initState() {
    super.initState();

    final email = widget.initialEmail?.trim() ?? '';
    if (email.isNotEmpty) {
      _emailC.text = email;
    }

    final notice = widget.notice?.trim() ?? '';
    if (notice.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _info(notice);
      });
    }
  }

  @override
  void dispose() {
    _emailC.dispose();
    _passC.dispose();
    super.dispose();
  }

  void _onRecaptchaToken(String token) {
    if (!mounted) return;
    setState(() {
      _recaptchaToken = token;
      _captchaError = null;
    });
  }

  void _onRecaptchaExpired() {
    if (!mounted) return;
    setState(() {
      _recaptchaToken = '';
      _captchaError =
          'Verifikasi Google reCAPTCHA sudah kedaluwarsa. Silakan centang ulang.';
    });
  }

  void _onRecaptchaError(String message) {
    if (!mounted) return;
    setState(() {
      _recaptchaToken = '';
      _captchaError = message;
    });
  }

  void _info(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_isLoading || _isGoogleLoading) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_recaptchaToken.isEmpty) {
      setState(
        () => _captchaError =
            'Selesaikan verifikasi Google reCAPTCHA terlebih dahulu.',
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _captchaError = null;
    });

    final email = _emailC.text.trim().toLowerCase();
    var captchaVerified = false;

    try {
      final preLoginToken = await AuthApi.verifyRecaptcha(
        recaptchaToken: _recaptchaToken,
      );
      captchaVerified = true;

      await AuthApi.login(
        email: email,
        password: _passC.text,
        captchaToken: preLoginToken,
      );

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Home()),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      if (e.code == 'email_belum_diverifikasi') {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => VerifyEmailPage(email: email)),
        );
        return;
      }

      if (e.code == 'akun_belum_terdaftar' ||
          e.code == 'email_tidak_ditemukan') {
        await _showAkunBelumTerdaftar();
        return;
      }

      if (!captchaVerified ||
          e.code == 'captcha_invalid' ||
          e.code == 'captcha_required') {
        setState(() => _captchaError = e.message);
      }

      _info(e.message);
    } catch (_) {
      if (!mounted) return;
      _info('Login gagal. Coba lagi.');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _recaptchaToken = '';
        });
        _recaptchaKey.currentState?.reset();
      }
    }
  }

  Future<void> _showAkunBelumTerdaftar() async {
    if (!mounted) return;

    final keSignUp = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xFFB3261E),
          size: 44,
        ),
        title: Text(
          'Akun Belum Terdaftar',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Akun ini belum terdaftar. Silakan Sign Up terlebih dahulu.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 13),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Tutup',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.brandFill),
            child: Text(
              'Sign Up',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (keSignUp == true && mounted) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SignUpPage()));
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isGoogleLoading || _isLoading) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isGoogleLoading = true;
    });

    try {
      final idToken = await GoogleAuth.signInAndGetIdToken();
      await AuthApi.loginWithGoogle(idToken: idToken);

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Home()),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'google_dibatalkan') return;
      if (e.code == 'akun_belum_terdaftar' ||
          e.code == 'email_tidak_ditemukan') {
        await _showAkunBelumTerdaftar();
        return;
      }
      _info(e.message);
    } catch (_) {
      if (!mounted) return;
      _info('Login Google gagal. Coba lagi.');
    } finally {
      if (mounted) {
        setState(() {
          _isGoogleLoading = false;
        });
      }
    }
  }

  static const double _maxW = 420;

  @override
  Widget build(BuildContext context) =>
      ThemeRebuild(child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final media = MediaQuery.of(context);

    final fullH = media.size.height;
    final topInset = media.viewPadding.top;

    final headerH = (fullH * 0.30).clamp(190.0, 290.0).toDouble() + topInset;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.card,
        resizeToAvoidBottomInset: true,
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: SizedBox(
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  right: -55,
                  top: fullH * 0.70,
                  child: const _Dot(size: 110),
                ),

                const Positioned(
                  left: -60,
                  bottom: -60,
                  child: _Dot(size: 150),
                ),

                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxW),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: fullH),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Header(height: headerH, topInset: topInset),
                            Expanded(
                              child: _buildForm(media.viewPadding.bottom),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(double bottomInset) {
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 18, 28, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'LOGIN',
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: .5,
                color: AppColors.brand,
                shadows: [
                  Shadow(
                    color: AppColors.brand.withOpacity(.3),
                    offset: const Offset(1, 2),
                    blurRadius: 3,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            const _Label('Email'),

            _Field(
              controller: _emailC,
              hint: 'Example@gmail.com',
              icon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                final t = (v ?? '').trim();

                if (t.isEmpty) {
                  return 'Email wajib diisi';
                }

                final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);

                return ok ? null : 'Format email tidak valid';
              },
            ),

            const _Label('Password'),

            _Field(
              controller: _passC,
              hint: '•••••••••••••',
              icon: Icons.lock_outline,
              obscure: _obscure,
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return 'Password wajib diisi';
                }

                return null;
              },
              suffix: IconButton(
                tooltip: _obscure
                    ? 'Tampilkan password'
                    : 'Sembunyikan password',
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.brand,
                ),
                onPressed: () {
                  setState(() {
                    _obscure = !_obscure;
                  });
                },
              ),
            ),

            const SizedBox(height: 14),

            GoogleRecaptchaView(
              key: _recaptchaKey,
              siteKey: kRecaptchaSiteKey,
              baseUrl: kRecaptchaBaseUrl,
              onToken: _onRecaptchaToken,
              onExpired: _onRecaptchaExpired,
              onError: _onRecaptchaError,
            ),

            if (_captchaError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                child: Text(
                  _captchaError!,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: const Color(0xFFB3261E),
                  ),
                ),
              ),

            const SizedBox(height: 8),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Checkbox(
                        value: false,
                        activeColor: AppColors.brand,
                        onChanged: null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Remember Me',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),

                Text(
                  'Forgot Password?',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 22),

            Center(
              child: SizedBox(
                width: 130,
                height: 42,
                child: ElevatedButton(
                  onPressed:
                      (_isLoading ||
                          _isGoogleLoading ||
                          _recaptchaToken.isEmpty)
                      ? null
                      : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandFill,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.brandFill.withValues(
                      alpha: .45,
                    ),
                    disabledForegroundColor: Colors.white70,
                    elevation: 6,
                    shadowColor: AppColors.brandFill.withOpacity(.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Login',
                          style: GoogleFonts.poppins(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ),

            const SizedBox(height: 14),

            Center(
              child: SizedBox(
                width: 210,
                child: Row(
                  children: [
                    Expanded(child: Divider(color: AppColors.muted)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'or login with',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: AppColors.muted)),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SocialButton(
                  semanticLabel: 'Login dengan Google',
                  onTap: (_isLoading || _isGoogleLoading)
                      ? null
                      : _signInWithGoogle,
                  child: _isGoogleLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF4285F4),
                          ),
                        )
                      : Text(
                          'G',
                          style: GoogleFonts.poppins(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF4285F4),
                          ),
                        ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            Center(
              child: GestureDetector(
                onTap: () {
                  Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const SignUpPage()));
                },
                child: Text.rich(
                  TextSpan(
                    text: 'Belum punya akun? ',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                    children: [
                      TextSpan(
                        text: 'Sign Up',
                        style: TextStyle(
                          color: AppColors.brand,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.height, required this.topInset});

  final double height;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: height,
      padding: EdgeInsets.fromLTRB(20, 14 + topInset, 20, 26),
      decoration: BoxDecoration(
        color: AppColors.brandFill,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandFill.withOpacity(.35),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _LogoSlot(),
              const SizedBox(width: 14),
              Text(
                'PETENG',
                style: GoogleFonts.poppins(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                  color: Colors.white,
                  shadows: [
                    Shadow(
                      color: AppColors.glow.withOpacity(.55),
                      offset: const Offset(2, 2),
                    ),
                    Shadow(
                      color: AppColors.glow.withOpacity(.5),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const Spacer(),

          Text(
            'Hello !',
            style: GoogleFonts.poppins(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.15,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Welcome to PETENG',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),

          Text(
            'Petakan Gelap, Temukan Terang',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white.withOpacity(.95),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogoSlot extends StatelessWidget {
  const _LogoSlot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: kShowLogoMarker
            ? Border.all(color: const Color(0xFFF0B429), width: 2)
            : null,
      ),
      child: ClipOval(
        child: Image.asset(
          kLogoAsset,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image_outlined, size: 22, color: AppColors.brandFill),
              Text(
                'LOGO',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brandFill,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 10, 0, 6),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.brand,
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x47000000),
            blurRadius: 7,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        validator: validator,
        style: GoogleFonts.poppins(fontSize: 13, color: AppColors.ink),
        decoration: InputDecoration(
          errorStyle: GoogleFonts.poppins(fontSize: 11, height: 1.1),
          hintText: hint,
          hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.muted),
          prefixIcon: Icon(icon, color: AppColors.brand, size: 24),
          suffixIcon: suffix,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: AppColors.brand, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.5),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFB3261E), width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.child,
    required this.onTap,
    required this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: AppColors.surfaceAlt,
        elevation: 2,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 66,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.muted, width: 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.brandSoft,
        shape: BoxShape.circle,
      ),
    );
  }
}
