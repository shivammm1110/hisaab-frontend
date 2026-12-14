import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/password_policy.dart';
import '../../../domain/phone.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _confirmTouched = false;
  bool _phoneTouched = false;
  bool _acceptedTerms = false;
  bool _submitting = false;
  String? _submitError;

  String? get _phoneError {
    final trimmed = _phoneCtrl.text.trim();
    if (trimmed.isEmpty) {
      return _phoneTouched
          ? 'Phone number is required. Enter a 10-digit phone number.'
          : null;
    }
    if (!RegExp(r'^\d{10}$').hasMatch(trimmed)) {
      return 'Phone number must be exactly 10 digits.';
    }
    return null;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String? get _confirmPasswordError {
    final pass = _passCtrl.text;
    final confirm = _confirmPassCtrl.text;
    if (confirm.isNotEmpty && pass != confirm) {
      return 'Passwords do not match.';
    }
    if (_confirmTouched && confirm.isEmpty && pass.isNotEmpty) {
      return 'Please confirm your password.';
    }
    return null;
  }

  Future<void> _submit() async {
    final rawPhone = _phoneCtrl.text.trim();
    if (rawPhone.isEmpty || !RegExp(r'^\d{10}$').hasMatch(rawPhone)) {
      final msg = rawPhone.isEmpty
          ? 'Phone number is required. Enter a 10-digit phone number.'
          : 'Phone number must be exactly 10 digits.';
      setState(() {
        _phoneTouched = true;
        _submitError = msg;
      });
      showAppMessage(context, msg, isError: true);
      return;
    }

    if (_passCtrl.text != _confirmPassCtrl.text) {
      setState(() => _confirmTouched = true);
      showAppMessage(
        context,
        'Passwords do not match.',
        isError: true,
      );
      return;
    }

    if (!_acceptedTerms) {
      showAppMessage(
        context,
        'Please accept the privacy & terms notice to continue.',
        isError: true,
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      PhoneUtils.normalizeTenDigit(rawPhone, field: 'phone');
      final authRepo = ref.read(authRepoProvider);
      final result = await authRepo.register(
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        password: _passCtrl.text,
        phone: rawPhone,
      );
      if (authRepo.currentUser != null) {
        ref.read(dataRevisionProvider.notifier).bump();
        if (!mounted) return;
        showAppMessage(context, 'Account created!');
        final pending = authRepo.pendingInviteToken;
        context.go(pending != null ? '/invite/$pending' : '/dashboard');
        return;
      }
      if (!mounted) return;
      final email = _emailCtrl.text.trim().toLowerCase();
      final code = result.simulatedOtpCode;
      context.go(
        Uri(
          path: '/verify',
          queryParameters: {
            'email': email,
            'code': ?code,
          },
        ).toString(),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = formatAppError(e));
        showAppError(context, e);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    final strength = PasswordPolicy.evaluate(_passCtrl.text);
    final strengthColor = switch (strength.score) {
      <= 1 => ext.negativeColor,
      2 => ext.warningColor,
      _ => ext.positiveColor,
    };

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SoftCard(
              padding: const EdgeInsets.all(26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create your account',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Start fresh with your personal & group expense ledger.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: ext.mutedText,
                        ),
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      hintText: 'Priya Verma',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      setState(() {
                        _phoneTouched = true;
                        _submitError = null;
                      });
                    },
                    decoration: InputDecoration(
                      labelText: 'Phone number (10 digits)',
                      hintText: '9876543210',
                      errorText: _phoneError,
                      prefixIcon: const Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_submitError != null) {
                        setState(() => _submitError = null);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      hintText: 'priya@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_passCtrl.text == _confirmPassCtrl.text) {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      }
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      labelText: 'Password (min 10 characters)',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (_passCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 1; i <= 4; i++) ...[
                          if (i > 1) const SizedBox(width: 6),
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              height: 5,
                              decoration: BoxDecoration(
                                color: i <= strength.score
                                    ? strengthColor
                                    : ext.borderColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 10),
                        Text(
                          strength.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: strengthColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: _confirmPassCtrl,
                    obscureText: _obscureConfirm,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_passCtrl.text == _confirmPassCtrl.text) {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      }
                      setState(() => _confirmTouched = true);
                    },
                    onSubmitted: (_) => _submitting ? null : _submit(),
                    decoration: InputDecoration(
                      labelText: 'Confirm password',
                      errorText: _confirmPasswordError,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  CheckboxListTile(
                    value: _acceptedTerms,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) =>
                        setState(() => _acceptedTerms = v ?? false),
                    title: Text(
                      'I agree to store my ledger locally on this device under Hisaab privacy terms.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_submitError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ext.negativeSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: ext.negativeColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: ext.negativeColor,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _submitError!,
                              style: TextStyle(
                                color: ext.negativeColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Create account'),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      TextButton(
                        onPressed: () => context.go('/login'),
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
