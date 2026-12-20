import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_service.dart';
import '../../utils/constants.dart';

enum SignupOutcome { confirmationRequired, signedIn, incomplete }

typedef SignupRequest =
    Future<SignupOutcome> Function(String email, String password, String name);

Future<SignupOutcome> _requestSignup(
  String email,
  String password,
  String name,
) async {
  final response = await SupabaseService.client.auth.signUp(
    email: email,
    password: password,
    data: {'full_name': name},
  );
  if (response.session != null) return SignupOutcome.signedIn;
  return response.user != null
      ? SignupOutcome.confirmationRequired
      : SignupOutcome.incomplete;
}

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key, this.request, this.provisionProfile});
  final SignupRequest? request;
  final Future<void> Function()? provisionProfile;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _error;
  String? _confirmationEmail;

  Future<void> _provisionProfile() async {
    try {
      await (widget.provisionProfile ?? SupabaseService.ensureProfile)();
    } catch (_) {
      // A later sign-in retries provisioning without repeating signup.
    }
  }

  // ── Animation controllers ────────────────────────────────────────────────
  late AnimationController _entranceCtrl;

  late AnimationController _shakeCtrl;

  // Entrance stagger
  late Animation<double> _titleFade;
  late Animation<Offset> _titleSlide;
  late Animation<double> _field1Fade;
  late Animation<Offset> _field1Slide;
  late Animation<double> _field2Fade;
  late Animation<Offset> _field2Slide;
  late Animation<double> _field3Fade;
  late Animation<Offset> _field3Slide;
  late Animation<double> _field4Fade;
  late Animation<Offset> _field4Slide;
  late Animation<double> _btnFade;

  // Error shake
  late Animation<double> _shakeAnim;

  // Button press scale
  bool _buttonPressed = false;

  @override
  void initState() {
    super.initState();

    // Finish with the incoming route.
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _titleFade = _interval(0.00, 0.35);
    _titleSlide = _slideInterval(0.00, 0.35);
    _field1Fade = _interval(0.18, 0.50);
    _field1Slide = _slideInterval(0.18, 0.50);
    _field2Fade = _interval(0.32, 0.62);
    _field2Slide = _slideInterval(0.32, 0.62);
    _field3Fade = _interval(0.46, 0.74);
    _field3Slide = _slideInterval(0.46, 0.74);
    _field4Fade = _interval(0.58, 0.84);
    _field4Slide = _slideInterval(0.58, 0.84);
    _btnFade = _interval(0.72, 1.00);

    // Shake (triggered on error)
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 290),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -12), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -12, end: 12), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 12, end: -8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: 0), weight: 1),
    ]).animate(_shakeCtrl);

    // Respect reduced motion
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _entranceCtrl.value = 1.0;
      } else {
        _entranceCtrl.forward();
      }
    });
  }

  Animation<double> _interval(double start, double end) {
    return CurvedAnimation(
      parent: _entranceCtrl,
      curve: Interval(start, end, curve: Curves.easeOut),
    );
  }

  Animation<Offset> _slideInterval(double start, double end) {
    return Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      ),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _entranceCtrl.dispose();

    _shakeCtrl.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    if (_isLoading ||
        _confirmationEmail != null ||
        !_formKey.currentState!.validate())
      return;
    final email = _emailCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final outcome = await (widget.request ?? _requestSignup)(
        email,
        _passwordCtrl.text,
        name,
      );
      if (!mounted) return;
      if (outcome == SignupOutcome.signedIn) {
        // The auth gate handles onboarding. Profile writes can be retried at sign-in.
        unawaited(_provisionProfile());
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Account created')));
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      } else if (outcome == SignupOutcome.confirmationRequired) {
        setState(() => _confirmationEmail = email);
      } else {
        setState(
          () => _error =
              'Account creation could not be completed. Please try signing in or try again.',
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        if (!MediaQuery.disableAnimationsOf(context))
          _shakeCtrl.forward(from: 0);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
        if (!MediaQuery.disableAnimationsOf(context))
          _shakeCtrl.forward(from: 0);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_confirmationEmail != null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.mark_email_read_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Check your email to finish creating your account',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(_confirmationEmail!, textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_confirmationEmail),
                    child: const Text('Back to sign in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context).colorScheme.outline.withAlpha(128),
              ),
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Theme.of(context).colorScheme.onSurface.withAlpha(153),
              size: 14,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Form(
            key: _formKey,
            child: AnimatedBuilder(
              animation: _shakeAnim,
              builder: (_, child) => Transform.translate(
                offset: Offset(_error != null ? _shakeAnim.value : 0, 0),
                child: child,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Title ────────────────────────────────────────────────
                  FadeTransition(
                    opacity: _titleFade,
                    child: SlideTransition(
                      position: _titleSlide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Create Account',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Start tracking your expenses today',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withAlpha(128),
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // ── Error banner ──────────────────────────────────────────
                  if (_error != null) ...[
                    FadeTransition(
                      opacity: _btnFade,
                      child: _buildErrorBanner(_error!),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Full Name ────────────────────────────────────────────
                  FadeTransition(
                    opacity: _field1Fade,
                    child: SlideTransition(
                      position: _field1Slide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Full Name'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _nameCtrl,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'John Doe',
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                size: 20,
                              ),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Name is required'
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Email ────────────────────────────────────────────────
                  FadeTransition(
                    opacity: _field2Fade,
                    child: SlideTransition(
                      position: _field2Slide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Email'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'you@example.com',
                              prefixIcon: Icon(Icons.email_outlined, size: 20),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty)
                                return 'Email is required';
                              if (!v.contains('@'))
                                return 'Enter a valid email';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Password ─────────────────────────────────────────────
                  FadeTransition(
                    opacity: _field3Fade,
                    child: SlideTransition(
                      position: _field3Slide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Password'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              hintText: '••••••••',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                                size: 20,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 20,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty)
                                return 'Password is required';
                              if (v.length < 6) return 'Minimum 6 characters';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Confirm Password ─────────────────────────────────────
                  FadeTransition(
                    opacity: _field4Fade,
                    child: SlideTransition(
                      position: _field4Slide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLabel('Confirm Password'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _confirmCtrl,
                            obscureText: _obscureConfirm,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _signUp(),
                            decoration: InputDecoration(
                              hintText: '••••••••',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                                size: 20,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 20,
                                ),
                                onPressed: () => setState(
                                  () => _obscureConfirm = !_obscureConfirm,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty)
                                return 'Please confirm password';
                              if (v != _passwordCtrl.text)
                                return 'Passwords do not match';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),

                  // ── Create Account Button ─────────────────────────────────
                  FadeTransition(
                    opacity: _btnFade,
                    child: GestureDetector(
                      onTapDown: (_) => setState(() => _buttonPressed = true),
                      onTapUp: (_) {
                        setState(() => _buttonPressed = false);
                        _signUp();
                      },
                      onTapCancel: () => setState(() => _buttonPressed = false),
                      child: AnimatedScale(
                        scale: _buttonPressed ? 0.96 : 1.0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 120),
                        child: _buildPrimaryButton(
                          label: 'Create Account',
                          isLoading: _isLoading,
                          onPressed: _signUp,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // ── Sign In link ──────────────────────────────────────────
                  FadeTransition(
                    opacity: _btnFade,
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account?  ',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withAlpha(128),
                              fontSize: 14,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: const Text(
                              'Sign In',
                              style: TextStyle(
                                color: AppColors.primaryStart,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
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

  Widget _buildLabel(String text) => Text(
    text,
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurface.withAlpha(140),
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.3,
    ),
  );

  Widget _buildErrorBanner(String msg) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: AppColors.accent.withValues(alpha: 0.35),
        width: 1,
      ),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.error_outline_rounded,
          color: AppColors.accent,
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            msg,
            style: const TextStyle(color: AppColors.accent, fontSize: 13),
          ),
        ),
      ],
    ),
  );

  Widget _buildPrimaryButton({
    required String label,
    required bool isLoading,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: isLoading
                ? LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.onSurface.withAlpha(26),
                      Theme.of(context).colorScheme.onSurface.withAlpha(26),
                    ],
                  )
                : AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Container(
            alignment: Alignment.center,
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
