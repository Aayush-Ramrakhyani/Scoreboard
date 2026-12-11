import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/email_otp_service.dart';
import '../services/firebase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';
import 'mode_select_screen.dart';

/// Entry point for authentication — supports Google Sign-In and passwordless
/// 6-digit Email OTP verification for both registration and login.
class LoginScreen extends StatefulWidget {
  final EmailOtpService? otpService;
  final Future<void> Function(String customToken)? onTokenSignIn;
  final VoidCallback? onAuthenticated;

  const LoginScreen({
    super.key,
    this.otpService,
    this.onTokenSignIn,
    this.onAuthenticated,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  late final EmailOtpService _otpService;
  bool _isRegister = false;
  bool _otpSent = false;
  bool _loading = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    _otpService = widget.otpService ?? EmailOtpService();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  EmailOtpMode get _mode =>
      _isRegister ? EmailOtpMode.register : EmailOtpMode.login;

  void _goHome() => Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ModeSelectScreen()),
      );

  void _startCooldown(int seconds) {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = seconds.clamp(1, 300));
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  void _resetToEmailStep() {
    _resendTimer?.cancel();
    setState(() {
      _otpSent = false;
      _resendSeconds = 0;
      _otpCtrl.clear();
    });
  }

  Future<void> _googleSignIn() async {
    setState(() => _loading = true);
    try {
      await FirebaseService.signInWithGoogle();
      if (mounted) _goHome();
    } catch (e) {
      if (mounted) _snack(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (!EmailOtpService.isValidEmail(email)) {
      _snack('Enter a valid email address');
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await _otpService.sendOtp(email: email, mode: _mode);
      if (!mounted) return;
      _otpCtrl.clear();
      setState(() => _otpSent = true);
      _startCooldown(res.cooldownSeconds);
      _snack('6-digit verification code sent to ${email.toLowerCase()}');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpFocus.requestFocus();
      });
    } on EmailOtpException catch (e) {
      if (!mounted) return;
      if (e.code == 'cooldown' && e.remainingSeconds != null) {
        setState(() => _otpSent = true);
        _startCooldown(e.remainingSeconds!);
      }
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim();
    final otp = _otpCtrl.text.trim();
    if (!EmailOtpService.isValidOtp(otp)) {
      _snack('Enter the 6-digit verification code');
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await _otpService.verifyOtp(
        email: email,
        otp: otp,
        mode: _mode,
        displayName: _isRegister ? _nameCtrl.text.trim() : null,
      );
      final signIn =
          widget.onTokenSignIn ?? FirebaseService.signInWithCustomToken;
      await signIn(res.customToken);
      _resendTimer?.cancel();
      if (!mounted) return;
      if (widget.onAuthenticated != null) {
        widget.onAuthenticated!();
      } else {
        _goHome();
      }
    } on EmailOtpException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      if (mounted) _snack('Sign-in failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cp = context.cp;
    final cleanEmail = _emailCtrl.text.trim().toLowerCase();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StaggeredEntrance(
                    index: 0,
                    child: Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        color: cp.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.sports_cricket,
                          color: cp.accent, size: 38),
                    ),
                  ),
                  const SizedBox(height: 14),
                  StaggeredEntrance(
                    index: 1,
                    child: Column(
                      children: [
                        Text(
                          'Cricket Scoreboard',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Text(
                            _otpSent
                                ? 'Enter the 6-digit code sent to your email'
                                : _isRegister
                                    ? 'Create account · verify email via OTP'
                                    : 'Sign in with a 6-digit email OTP',
                            key: ValueKey('$_isRegister-$_otpSent'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.58),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (!_otpSent) ...[
                    StaggeredEntrance(index: 2, child: _googleBtn(cs)),
                    const SizedBox(height: 18),
                    StaggeredEntrance(index: 3, child: _orDivider(cs)),
                    const SizedBox(height: 18),
                  ],

                  // ── Email Step OR 6-Digit OTP Verification Step ────────────
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _otpSent
                        ? _buildOtpStep(cs, cp, cleanEmail)
                        : _buildEmailStep(cs),
                  ),

                  const SizedBox(height: 14),
                  if (!_otpSent)
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _isRegister
                              ? 'Already have an account?'
                              : "Don't have an account?",
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.55),
                            fontSize: 13,
                          ),
                        ),
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () => setState(() {
                                    _isRegister = !_isRegister;
                                  }),
                          child: Text(
                            _isRegister ? 'Sign In' : 'Register',
                            style: TextStyle(
                              color: cp.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  TextButton(
                    onPressed: _loading ? null : _goHome,
                    child: Text(
                      'Continue Offline (Local Matches)',
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.55),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep(ColorScheme cs) => Column(
        key: const ValueKey('email-step'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _isRegister
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _inputField(
                      cs: cs,
                      ctrl: _nameCtrl,
                      label: 'Name (optional)',
                      icon: Icons.person_outline,
                      keyboardType: TextInputType.name,
                      action: TextInputAction.next,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          _inputField(
            cs: cs,
            ctrl: _emailCtrl,
            label: 'Email',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            action: TextInputAction.done,
            onSubmitted: (_) => _loading ? null : _sendOtp(),
          ),
          const SizedBox(height: 20),
          TapScale(
            onTap: _loading ? null : _sendOtp,
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _sendOtp,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
                icon: _loading
                    ? SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: cs.onPrimary,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.mark_email_read_outlined, size: 19),
                label: Text(
                  _loading
                      ? 'Sending OTP...'
                      : _isRegister
                          ? 'Send Verification Code'
                          : 'Send Login OTP',
                ),
              ),
            ),
          ),
        ],
      );

  Widget _buildOtpStep(
          ColorScheme cs, CricketPalette cp, String cleanEmail) =>
      Column(
        key: const ValueKey('otp-step'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Target email badge + Change button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cp.cardBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined,
                    color: cp.accent, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    cleanEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _loading ? null : _resetToEmailStep,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    'Change',
                    style: TextStyle(
                      color: cp.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Interactive 6-digit OTP box input
          _OtpBoxesInput(
            controller: _otpCtrl,
            focusNode: _otpFocus,
            enabled: !_loading,
            onCompleted: (_) {
              if (!_loading) _verifyOtp();
            },
            onChanged: () => setState(() {}),
          ),

          const SizedBox(height: 20),
          TapScale(
            onTap: _loading ? null : _verifyOtp,
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : _verifyOtp,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
                child: _loading
                    ? SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: cs.onPrimary,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        _isRegister
                            ? 'Verify & Create Account'
                            : 'Verify & Sign In',
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: _resendSeconds > 0
                ? Text(
                    'Resend code in ${_resendSeconds}s',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.5),
                      fontSize: 12.5,
                      fontFeatures: kTabularNumbers,
                    ),
                  )
                : TextButton.icon(
                    onPressed: _loading ? null : _sendOtp,
                    icon: Icon(Icons.refresh, color: cp.accent, size: 16),
                    label: Text(
                      'Resend OTP Code',
                      style: TextStyle(
                        color: cp.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
        ],
      );

  Widget _googleBtn(ColorScheme cs) => OutlinedButton(
        onPressed: _loading ? null : _googleSignIn,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: cs.onSurface,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Center(
                child: Text(
                  'G',
                  style: TextStyle(
                    color: cs.surface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'Continue with Google',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.8),
                fontSize: 15,
              ),
            ),
          ],
        ),
      );

  Widget _orDivider(ColorScheme cs) => Row(children: [
        Expanded(child: Divider(color: cs.outlineVariant)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'OR',
            style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.35),
              fontSize: 11,
              letterSpacing: 1,
            ),
          ),
        ),
        Expanded(child: Divider(color: cs.outlineVariant)),
      ]);

  Widget _inputField({
    required ColorScheme cs,
    required TextEditingController ctrl,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextInputAction? action,
    ValueChanged<String>? onSubmitted,
  }) =>
      TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        textInputAction: action,
        onSubmitted: onSubmitted,
        style: TextStyle(color: cs.onSurface),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20),
        ),
      );
}

/// Interactive 6-digit OTP box entry backed by a single unified [TextField]
/// so copy-paste, backspace, and OS OTP autofill work across mobile & desktop.
class _OtpBoxesInput extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onCompleted;
  final VoidCallback onChanged;

  const _OtpBoxesInput({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onCompleted,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final cp = context.cp;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? () => focusNode.requestFocus() : null,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ListenableBuilder(
            listenable: focusNode,
            builder: (_, __) {
              final text = controller.text;
              return Row(
                children: List.generate(6, (i) {
                  final hasChar = i < text.length;
                  final isActive = focusNode.hasFocus &&
                      (i == text.length || (text.length == 6 && i == 5));
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      height: 54,
                      margin: EdgeInsets.only(right: i == 5 ? 0 : 8),
                      decoration: BoxDecoration(
                        color: hasChar
                            ? cp.accentSoft
                            : cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isActive
                              ? cp.accent
                              : hasChar
                                  ? cp.accent.withValues(alpha: 0.65)
                                  : cp.cardBorder,
                          width: isActive ? 2.0 : 1.2,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          hasChar ? text[i] : '',
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            fontFeatures: kTabularNumbers,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
          // Invisible TextField covering the boxes for native keyboard & paste
          Positioned.fill(
            child: Opacity(
              opacity: 0.0,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: 6,
                enableInteractiveSelection: false,
                showCursor: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (val) {
                  onChanged();
                  if (val.length == 6) onCompleted(val);
                },
                onSubmitted: (val) {
                  if (val.length == 6) onCompleted(val);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
