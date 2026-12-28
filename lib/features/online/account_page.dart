// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/rahyar_logo.dart';
import '../../data/online/online_backend.dart';
import '../../data/repositories/providers.dart';
import 'profile_setup_page.dart';

enum _AuthMode { login, register, forgot, otp }

class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({this.onContinueOffline, super.key});
  final VoidCallback? onContinueOffline;
  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  final _email = TextEditingController(),
      _code = TextEditingController(),
      _password = TextEditingController(),
      _confirmPassword = TextEditingController(),
      _name = TextEditingController(),
      _newPassword = TextEditingController();
  _AuthMode? _modeOverride;
  EmailChallenge? _challenge;
  bool _resetCodeSent = false;
  bool _obscurePassword = true,
      _obscureConfirm = true,
      _obscureNewPassword = true;
  Timer? _timer;
  DateTime? _resendAt;
  String? _error, _notice;
  bool _busy = false;
  int get _remaining =>
      (_resendAt?.difference(DateTime.now()).inSeconds ?? 0).clamp(0, 60);

  _AuthMode _currentMode(OnlineBackend? backend) {
    if (_modeOverride != null) return _modeOverride!;
    return backend is CloudflareBackend ? _AuthMode.login : _AuthMode.otp;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _name.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode next) {
    if (_busy) return;
    setState(() {
      _modeOverride = next;
      _error = null;
      _notice = null;
      _challenge = null;
      _resetCodeSent = false;
      _code.clear();
    });
  }

  int _passwordStrength(String value) {
    var score = 0;
    if (value.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[a-z]').hasMatch(value)) {
      score++;
    }
    if (RegExp(r'[0-9]').hasMatch(value)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score++;
    return score;
  }

  Future<void> _submitPasswordLogin() async {
    final english = ref.read(languageProvider);
    if (_busy) return;
    final email = normalizeEmail(_email.text);
    final password = _password.text;
    if (!validEmail(email)) {
      setState(
        () => _error = english
            ? 'Enter a valid email address.'
            : 'یک نشانی ایمیل معتبر وارد کن.',
      );
      return;
    }
    if (password.isEmpty) {
      setState(
        () => _error = english
            ? 'Enter your password.'
            : 'رمز عبور را وارد کن.',
      );
      return;
    }
    final backend = ref.read(onlineBackendProvider);
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await backend.loginWithPassword(email: email, password: password);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      ref.invalidate(cloudUserProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPasswordRegister() async {
    final english = ref.read(languageProvider);
    if (_busy) return;
    final email = normalizeEmail(_email.text);
    final password = _password.text;
    final confirm = _confirmPassword.text;
    if (!validEmail(email)) {
      setState(
        () => _error = english
            ? 'Enter a valid email address.'
            : 'یک نشانی ایمیل معتبر وارد کن.',
      );
      return;
    }
    if (password.length < 8) {
      setState(
        () => _error = english
            ? 'Password must be at least 8 characters.'
            : 'رمز عبور باید حداقل ۸ کاراکتر باشد.',
      );
      return;
    }
    if (password != confirm) {
      setState(
        () => _error = english
            ? 'Passwords do not match.'
            : 'رمز عبور و تکرار آن یکسان نیستند.',
      );
      return;
    }
    final backend = ref.read(onlineBackendProvider);
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await backend.registerWithPassword(
        email: email,
        password: password,
        name: _name.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      ref.invalidate(cloudUserProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendResetCode() async {
    final english = ref.read(languageProvider);
    if (_busy || _remaining > 0) return;
    final email = normalizeEmail(_email.text);
    if (!validEmail(email)) {
      setState(
        () => _error = english
            ? 'Enter a valid email address.'
            : 'یک نشانی ایمیل معتبر وارد کن.',
      );
      return;
    }
    final backend = ref.read(onlineBackendProvider);
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final challenge = await backend.requestPasswordReset(email);
      if (!mounted) return;
      final hasDevCode = RegExp(r'^\d{6}$').hasMatch(challenge.phrase);
      setState(() {
        _resetCodeSent =
            !(challenge.delivery == 'pending_email_config' && !hasDevCode);
        _resendAt = DateTime.now().add(const Duration(seconds: 60));
        if (challenge.delivery == 'pending_email_config' && !hasDevCode) {
          _notice = english
              ? 'Email delivery (RESEND_API_KEY) is not configured on the server yet, so reset emails cannot be sent right now.'
              : 'ارسال ایمیل بازیابی در سرور هنوز فعال نشده است (RESEND_API_KEY)؛ فعلاً امکان ارسال کد بازیابی نیست.';
        } else if (hasDevCode) {
          _notice = english
              ? 'Test reset code: ${challenge.phrase}'
              : 'کد بازیابی آزمایشی: ${challenge.phrase}';
        } else {
          _notice = english
              ? 'Reset code sent! Check your inbox and Spam folder.'
              : 'کد بازیابی به ایمیلت ارسال شد؛ پوشهٔ Spam را هم بررسی کن.';
        }
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _remaining == 0) timer.cancel();
        if (mounted) setState(() {});
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPasswordReset() async {
    final english = ref.read(languageProvider);
    if (_busy) return;
    final email = normalizeEmail(_email.text);
    final code = normalizeEmailCode(_code.text);
    final nextPassword = _newPassword.text;
    if (!validEmail(email) || !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _error = english
            ? 'Enter your email and the 6-digit reset code.'
            : 'ایمیل و کد شش‌رقمی بازیابی را وارد کن.',
      );
      return;
    }
    if (nextPassword.length < 8) {
      setState(
        () => _error = english
            ? 'New password must be at least 8 characters.'
            : 'رمز عبور جدید باید حداقل ۸ کاراکتر باشد.',
      );
      return;
    }
    final backend = ref.read(onlineBackendProvider);
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await backend.resetPassword(
        email: email,
        code: code,
        newPassword: nextPassword,
      );
      if (!mounted) return;
      _timer?.cancel();
      Navigator.of(context).popUntil((route) => route.isFirst);
      ref.invalidate(cloudUserProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final english = ref.read(languageProvider);
    if (_busy || _remaining > 0) return;
    if (!validEmail(normalizeEmail(_email.text))) {
      setState(
        () => _error = english
            ? 'Enter a valid email address.'
            : 'یک نشانی ایمیل معتبر وارد کن.',
      );
      return;
    }
    final backend = ref.read(onlineBackendProvider);
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final challenge = await backend.sendCode(_email.text);
      if (!mounted) return;
      setState(() {
        final hasDevCode = RegExp(r'^\d{6}$').hasMatch(challenge.phrase);
        _challenge =
            (challenge.delivery == 'pending_email_config' && !hasDevCode)
            ? null
            : challenge;
        _code.clear();
        _resendAt = DateTime.now().add(const Duration(seconds: 60));
        if (challenge.delivery == 'pending_email_config') {
          _notice = english
              ? 'Email OTP delivery (RESEND_API_KEY) is pending server setup; code email cannot be sent yet.'
              : 'ارسال ایمیل کد ورود در سرور هنوز پیکربندی نشده است (RESEND_API_KEY)؛ فعلاً امکان ارسال ایمیل وجود ندارد.';
        } else if (hasDevCode) {
          _notice = english
              ? 'Test code: ${challenge.phrase}'
              : 'کد آزمایشی: ${challenge.phrase}';
        } else {
          _notice = english
              ? 'Code sent to your email; check Spam if needed.'
              : 'کد به ایمیلت ارسال شد؛ پوشهٔ Spam را هم بررسی کن.';
        }
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _remaining == 0) timer.cancel();
        if (mounted) setState(() {});
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final english = ref.read(languageProvider);
    if (_busy || _challenge == null) return;
    final code = normalizeEmailCode(_code.text);
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _error = english
            ? 'Enter the 6-digit email code.'
            : 'کد شش‌رقمی ایمیل را وارد کن.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(onlineBackendProvider)!
          .verifyCode(_challenge!.userId, code);
      if (!mounted) return;
      _timer?.cancel();
      _code.clear();
      Navigator.of(context).popUntil((route) => route.isFirst);
      ref.invalidate(cloudUserProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accountAction(
    Future<void> Function(OnlineBackend) action, {
    bool returnToRoot = false,
  }) async {
    if (_busy) return;
    final english = ref.read(languageProvider);
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await action(ref.read(onlineBackendProvider)!);
      if (!mounted) return;
      if (returnToRoot) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      ref.invalidate(cloudUserProvider);
      if (!mounted) return;
      setState(() {
        _notice = english ? 'Done.' : 'انجام شد.';
        _challenge = null;
        _resendAt = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = onlineError(error, english: english));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _feedback(Color primary) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_busy)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        ),
      if (_notice != null && !_busy)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_notice!, style: TextStyle(color: primary, height: 1.7)),
        ),
      if (_error != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: AppColors.redOf(context), height: 1.7),
            ),
          ),
        ),
    ],
  );

  Widget _login(BuildContext context) {
    final backend = ref.watch(onlineBackendProvider);
    final mode = _currentMode(backend);
    final verifying = _challenge != null;
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final strength = _passwordStrength(_password.text);
    final strengthColor = strength <= 1
        ? AppColors.redOf(context)
        : strength == 2
        ? AppColors.amberOf(context)
        : const Color(0xFF10B981);
    final strengthLabel = strength <= 1
        ? (english ? 'Weak' : 'ضعیف')
        : strength == 2
        ? (english ? 'Medium' : 'متوسط')
        : (english ? 'Strong' : 'قوی');

    Widget modeTab({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) => Expanded(
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: selected
                  ? Theme.of(context).colorScheme.onPrimary
                  : muted,
            ),
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        (widget.onContinueOffline != null ? 24 : 36) +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const RahyarLogo(size: 50, showBadge: true),
              const SizedBox(width: 12),
              Text(
                english ? 'Rahyar' : 'راهیار',
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.textScrimOf(context),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                english
                    ? 'For the days you want to move forward'
                    : 'برای روزهایی که می‌خواهی جلوتر بروی',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: muted, height: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 22),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            alignment: Alignment.topCenter,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surface.withValues(alpha: .95),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: primary.withValues(alpha: .22)),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: .06),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (mode == _AuthMode.login ||
                      mode == _AuthMode.register) ...[
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        children: [
                          modeTab(
                            key: const Key('auth-tab-login'),
                            label: english ? 'Sign in' : 'ورود',
                            selected: mode == _AuthMode.login,
                            onTap: () => _switchMode(_AuthMode.login),
                          ),
                          modeTab(
                            key: const Key('auth-tab-register'),
                            label: english ? 'Create account' : 'ثبت‌نام',
                            selected: mode == _AuthMode.register,
                            onTap: () => _switchMode(_AuthMode.register),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      mode == _AuthMode.login
                          ? (english ? 'Welcome back' : 'دوباره خوش آمدی')
                          : (english ? 'Create your account' : 'ساخت حساب کاربری'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      mode == _AuthMode.login
                          ? (english
                                ? 'Sign in with your email and password to sync your progress.'
                                : 'با ایمیل و رمز عبور وارد شو تا تمام اطلاعاتت همگام‌سازی شود.')
                          : (english
                                ? 'Register once, then complete your profile (age, grade, avatar) on the next step.'
                                : 'حساب کاربری‌ات را بساز؛ در مرحله بعد پروفایل و آواتارت را تنظیم می‌کنی.'),
                      style: TextStyle(fontSize: 12, color: muted, height: 1.7),
                    ),
                    const SizedBox(height: 18),
                    if (mode == _AuthMode.register) ...[
                      TextField(
                        key: const Key('auth-name'),
                        controller: _name,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Display name (optional)'
                              : 'نام نمایشی (اختیاری)',
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      key: const Key('account-email'),
                      controller: _email,
                      enabled: !_busy,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: english ? 'Email address' : 'آدرس ایمیل',
                        hintText: 'you@example.com',
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('auth-password'),
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _obscurePassword,
                      textDirection: TextDirection.ltr,
                      autofillHints: [
                        mode == _AuthMode.login
                            ? AutofillHints.password
                            : AutofillHints.newPassword,
                      ],
                      onChanged: (_) {
                        if (mode == _AuthMode.register) setState(() {});
                      },
                      onSubmitted: (_) => mode == _AuthMode.login
                          ? _submitPasswordLogin()
                          : null,
                      decoration: InputDecoration(
                        labelText: english ? 'Password' : 'رمز عبور',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? (english ? 'Show password' : 'نمایش رمز')
                              : (english ? 'Hide password' : 'مخفی کردن رمز'),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (mode == _AuthMode.register &&
                        _password.text.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: (strength / 4).clamp(0.15, 1.0),
                                minHeight: 5,
                                color: strengthColor,
                                backgroundColor: strengthColor.withValues(
                                  alpha: .15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            strengthLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: strengthColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (mode == _AuthMode.register) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('auth-confirm-password'),
                        controller: _confirmPassword,
                        enabled: !_busy,
                        obscureText: _obscureConfirm,
                        textDirection: TextDirection.ltr,
                        onSubmitted: (_) => _submitPasswordRegister(),
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Confirm password'
                              : 'تکرار رمز عبور',
                          prefixIcon: const Icon(Icons.lock_reset_rounded),
                          suffixIcon: IconButton(
                            tooltip: _obscureConfirm
                                ? (english ? 'Show password' : 'نمایش رمز')
                                : (english ? 'Hide password' : 'مخفی کردن رمز'),
                            onPressed: () => setState(
                              () => _obscureConfirm = !_obscureConfirm,
                            ),
                            icon: Icon(
                              _obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (mode == _AuthMode.login)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          key: const Key('auth-forgot-link'),
                          onPressed: _busy
                              ? null
                              : () => _switchMode(_AuthMode.forgot),
                          child: Text(
                            english
                                ? 'Forgot password?'
                                : 'فراموشی رمز عبور؟',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 18),
                    FilledButton.icon(
                      key: const Key('auth-submit'),
                      onPressed: _busy
                          ? null
                          : mode == _AuthMode.login
                          ? _submitPasswordLogin
                          : _submitPasswordRegister,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      icon: Icon(
                        mode == _AuthMode.login
                            ? Icons.login_rounded
                            : Icons.person_add_alt_1_rounded,
                        size: 20,
                      ),
                      label: Text(
                        mode == _AuthMode.login
                            ? (english ? 'Sign in to Rahyar' : 'ورود به راهیار')
                            : (english ? 'Create account' : 'ثبت‌نام و ادامه'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          mode == _AuthMode.login
                              ? (english ? 'No account?' : 'حساب نداری؟')
                              : (english
                                    ? 'Already have an account?'
                                    : 'قبلاً ثبت‌نام کرده‌ای؟'),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _switchMode(
                                  mode == _AuthMode.login
                                      ? _AuthMode.register
                                      : _AuthMode.login,
                                ),
                          child: Text(
                            mode == _AuthMode.login
                                ? (english ? 'Sign up' : 'ثبت‌نام کن')
                                : (english ? 'Sign in' : 'وارد شو'),
                          ),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      key: const Key('auth-otp-switch'),
                      onPressed: _busy
                          ? null
                          : () => _switchMode(_AuthMode.otp),
                      icon: const Icon(Icons.mark_email_read_outlined, size: 16),
                      label: Text(
                        english
                            ? 'Sign in with email code (OTP)'
                            : 'ورود با کد یکبارمصرف ایمیل',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ] else if (mode == _AuthMode.forgot) ...[
                    Row(
                      children: [
                        IconButton(
                          onPressed: _busy
                              ? null
                              : () => _switchMode(_AuthMode.login),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        Expanded(
                          child: Text(
                            english ? 'Reset password' : 'بازیابی رمز عبور',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _resetCodeSent
                          ? (english
                                ? 'Enter the 6-digit code and choose a new password.'
                                : 'کد شش‌رقمی ارسال‌شده و رمز عبور جدیدت را وارد کن.')
                          : (english
                                ? 'Enter your account email to receive a password reset code.'
                                : 'ایمیل حسابت را وارد کن تا کد بازیابی رمز عبور برایت ارسال شود.'),
                      style: TextStyle(fontSize: 12, color: muted, height: 1.7),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('account-email'),
                      controller: _email,
                      enabled: !_busy,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: english ? 'Email address' : 'آدرس ایمیل',
                        hintText: 'you@example.com',
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                      ),
                    ),
                    if (!_resetCodeSent) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const Key('forgot-send-code'),
                        onPressed: _busy || _remaining > 0
                            ? null
                            : _sendResetCode,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          _remaining > 0
                              ? (english
                                    ? 'Resend in ${_remaining}s'
                                    : 'ارسال دوباره پس از $_remaining ثانیه')
                              : (english
                                    ? 'Send reset code'
                                    : 'ارسال کد بازیابی'),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('forgot-reset-code'),
                        controller: _code,
                        enabled: !_busy,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: english
                              ? '6-digit reset code'
                              : 'کد شش‌رقمی بازیابی',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('forgot-new-password'),
                        controller: _newPassword,
                        enabled: !_busy,
                        obscureText: _obscureNewPassword,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'New password (min 8 chars)'
                              : 'رمز عبور جدید (حداقل ۸ کاراکتر)',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _obscureNewPassword
                                ? (english ? 'Show password' : 'نمایش رمز')
                                : (english ? 'Hide password' : 'مخفی کردن رمز'),
                            onPressed: () => setState(
                              () => _obscureNewPassword = !_obscureNewPassword,
                            ),
                            icon: Icon(
                              _obscureNewPassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const Key('forgot-submit'),
                        onPressed: _busy ? null : _submitPasswordReset,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: Text(
                          english
                              ? 'Update password & sign in'
                              : 'تغییر رمز و ورود',
                        ),
                      ),
                    ],
                  ] else ...[
                  Row(
                    children: [
                      if (backend is CloudflareBackend)
                        IconButton(
                          onPressed: _busy
                              ? null
                              : () => _switchMode(_AuthMode.login),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        ),
                      Container(
                        width: 28,
                        height: 4,
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Container(
                        width: 28,
                        height: 4,
                        decoration: BoxDecoration(
                          color: verifying
                              ? primary
                              : primary.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          verifying
                              ? (english
                                    ? '2 of 3 • Verify email'
                                    : '۲ از ۳ • تأیید ایمیل')
                              : (english
                                    ? '1 of 3 • Sign in / Create account'
                                    : '۱ از ۳ • ورود / ساخت حساب'),
                          style: TextStyle(fontSize: 10, color: muted),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 19),
                  Text(
                    verifying
                        ? (english
                              ? 'Check your email'
                              : 'ایمیلت را بررسی کن')
                        : (english
                              ? 'Welcome to Rahyar'
                              : 'به راهیار خوش آمدی'),
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    verifying
                        ? (english
                              ? 'Enter the 6-digit code. For a new account, we will set up your profile next.'
                              : 'کد شش‌رقمی را وارد کن؛ برای حساب تازه، در گام بعد پروفایلت را می‌سازیم.')
                        : (english
                              ? 'Sign in or create an account with your email. Next you will choose your name, age, level, and avatar. No password needed.'
                              : 'با ایمیل وارد شو یا حساب بساز. بعد از تأیید، نام، سن، پایه و آواتارت را انتخاب می‌کنی. رمز عبور لازم نیست.'),
                    style: const TextStyle(height: 1.9, fontSize: 12),
                  ),
                  const SizedBox(height: 21),
                  if (!verifying) ...[
                    TextField(
                      key: const Key('account-email'),
                      controller: _email,
                      enabled: !_busy,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        labelText: english ? 'Email address' : 'آدرس ایمیل',
                        hintText: 'you@example.com',
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('account-send'),
                      onPressed: _busy || _remaining > 0 ? null : _send,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                      label: Text(
                        _remaining > 0
                            ? (english
                                  ? 'Resend in ${_remaining}s'
                                  : 'ارسال دوباره پس از $_remaining ثانیه')
                            : (english ? 'Send sign-in code' : 'دریافت کد ورود'),
                      ),
                    ),
                  ] else ...[
                    SelectableText(
                      normalizeEmail(_email.text),
                      scrollPhysics: const NeverScrollableScrollPhysics(),
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('account-code'),
                      controller: _code,
                      enabled: !_busy,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      autofocus: true,
                      style: const TextStyle(
                        fontSize: 25,
                        letterSpacing: 7,
                        fontWeight: FontWeight.w700,
                      ),
                      autofillHints: const [AutofillHints.oneTimeCode],
                      onSubmitted: (_) => _verify(),
                      decoration: InputDecoration(
                        labelText: english ? '6-digit code' : 'کد شش‌رقمی',
                        hintText: '------',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('account-verify'),
                      onPressed: _busy ? null : _verify,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: Text(
                        english
                            ? 'Verify and enter Rahyar'
                            : 'تأیید و ورود به راهیار',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const Key('account-send'),
                      onPressed: _busy || _remaining > 0 ? null : _send,
                      child: Text(
                        _remaining > 0
                            ? (english
                                  ? 'Resend in ${_remaining}s'
                                  : 'ارسال دوباره پس از $_remaining ثانیه')
                            : (english ? 'Resend code' : 'ارسال دوبارهٔ کد'),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _challenge = null;
                              _code.clear();
                              _error = null;
                              _notice = null;
                            }),
                      child: Text(
                        english ? 'Change email address' : 'اصلاح آدرس ایمیل',
                      ),
                    ),
                    if (_challenge!.phrase.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: .07),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SelectableText(
                          english
                              ? 'Security phrase: ${_challenge!.phrase}\nMake sure this phrase matches your email.'
                              : 'عبارت امنیتی: ${_challenge!.phrase}\nاین عبارت باید در ایمیل هم یکسان باشد.',
                          scrollPhysics: const NeverScrollableScrollPhysics(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, height: 1.8),
                        ),
                      ),
                  ],
                  ],
                  _feedback(primary),
                ],
              ),
            ),
          ),
          if (widget.onContinueOffline != null) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              key: const Key('auth-continue-offline'),
              onPressed: _busy ? null : widget.onContinueOffline,
              icon: const Icon(Icons.offline_bolt_outlined, size: 17),
              label: Text(
                english
                    ? 'Continue with offline tools'
                    : 'ادامه بدون حساب (ابزارهای آفلاین)',
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, color: primary, size: 15),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  mode == _AuthMode.otp
                      ? (english
                            ? 'Passwordless • Email code sign-in'
                            : 'بدون رمز عبور • ورود با تأیید ایمیل')
                      : (english
                            ? 'Secure email & password • Cloud sync'
                            : 'ورود امن با ایمیل و رمز عبور • همگام‌سازی ابری'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            english
                ? 'When signed in, your tasks, notes, and study data automatically sync to the cloud so you can access them across devices. Offline-only mode stays on this device.'
                : 'در حالت ورود به حساب، کارها، یادداشت‌ها و داده‌های مطالعاتی به‌صورت خودکار با فضای ابری همگام‌سازی می‌شوند. در حالت آفلاین همه چیز روی همین دستگاه می‌ماند.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, height: 1.9),
          ),
        ],
      ),
    );
  }

  Widget _profile(BuildContext context, CloudUser user) {
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    var photoPath = user.profile.photoPath.trim();
    if (photoPath.isEmpty) {
      final prefs = ref.watch(preferencesProvider).asData?.value ?? const [];
      for (final pref in prefs) {
        if (pref.key == 'profile.photoPath:${user.id}') {
          photoPath = pref.value.trim();
          break;
        }
      }
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ProfileAvatar(
              avatar: user.profile.avatar,
              photoPath: photoPath,
              radius: 38,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            english ? 'Your online account' : 'حساب آنلاین تو',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 24),
          ),
          const SizedBox(height: 12),
          SelectableText(
            user.email,
            scrollPhysics: const NeverScrollableScrollPhysics(),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Text(
            user.displayName,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ProfileSetupPage(user: user, editing: true),
              ),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: Text(
              english
                  ? 'Edit name, age and profile'
                  : 'ویرایش نام، سن و پروفایل',
            ),
          ),
          const SizedBox(height: 14),
          Text(
            english
                ? 'Update your name, age, level, gender and avatar from Edit Profile. Your email and academic details stay hidden from posts and chat. Signing out keeps your offline data on this device.'
                : 'نام، سن، پایه، جنسیت و آواتارت را از ویرایش پروفایل تغییر بده. ایمیل و اطلاعات تحصیلی‌ات در پست‌ها و چت نمایش داده نمی‌شوند. خروج از حساب، داده‌های آفلاین این دستگاه را پاک نمی‌کند.',
            style: const TextStyle(height: 1.9, fontSize: 12),
          ),
          TextButton.icon(
            onPressed: _busy
                ? null
                : () => _accountAction(
                    (backend) => backend.signOut(),
                    returnToRoot: true,
                  ),
            icon: const Icon(Icons.logout),
            label: Text(
              english ? 'Sign out of online account' : 'خروج از حساب آنلاین',
            ),
          ),
          _feedback(primary),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    if (ref.watch(onlineBackendProvider) == null) {
      return const OnlineSetupNotice();
    }
    return ref
        .watch(cloudUserProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  onlineError(error, english: english),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => ref.invalidate(cloudUserProvider),
                  child: Text(english ? 'Try again' : 'تلاش دوباره'),
                ),
              ],
            ),
          ),
          data: (user) =>
              user == null ? _login(context) : _profile(context, user),
        );
  }
}

class OnlineSetupNotice extends ConsumerWidget {
  const OnlineSetupNotice({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_outlined, size: 52, color: primary),
          const SizedBox(height: 16),
          Text(
            english
                ? 'Online service is not configured yet'
                : 'اتصال آنلاین هنوز تنظیم نشده',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            english
                ? 'The developer needs to connect the online API service to this build. Email sign-in and community spaces activate once configured; all offline personal tools remain available.'
                : 'سازنده باید پروژهٔ سرویس آنلاین را به این نسخه متصل کند. ورود ایمیلی و ارتباط با دیگران بعد از این مرحله فعال می‌شود؛ ابزارهای شخصی آفلاین در دسترس‌اند.',
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.9),
          ),
        ],
      ),
    );
  }
}
