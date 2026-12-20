import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_lock_provider.dart';
import '../services/app_lock_service.dart';
import '../utils/constants.dart';

/// Full-screen lock overlay. Wraps the AppShell.
class LockScreen extends StatefulWidget {
  final Widget child;
  const LockScreen({super.key, required this.child});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final provider = context.read<AppLockProvider>();
    if (state == AppLifecycleState.paused) {
      provider.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      provider.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppLockProvider>(
      builder: (context, provider, _) {
        if (provider.isEnabled && provider.isLocked) {
          return _PinBiometricLockUI(provider: provider);
        }
        return widget.child;
      },
    );
  }
}

class _PinBiometricLockUI extends StatefulWidget {
  final AppLockProvider provider;
  const _PinBiometricLockUI({required this.provider});

  @override
  State<_PinBiometricLockUI> createState() => _PinBiometricLockUIState();
}

class _PinBiometricLockUIState extends State<_PinBiometricLockUI>
    with TickerProviderStateMixin {
  String _pin = '';
  bool _error = false;
  bool _isAuthenticating = false;

  static const _pinLength = 4;

  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 16.0), weight: 1),
      TweenSequenceItem(
        tween: Tween<double>(begin: 16.0, end: -16.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -16.0, end: 12.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 12.0, end: -12.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -12.0, end: 6.0),
        weight: 2,
      ),
      TweenSequenceItem(tween: Tween<double>(begin: 6.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();

    super.dispose();
  }

  Future<void> _tryBiometric() async {
    if (!widget.provider.biometricAvailable ||
        !widget.provider.biometricPreferred)
      return;
    setState(() => _isAuthenticating = true);
    final result = await widget.provider.authenticate();
    if (!mounted) return;
    setState(() => _isAuthenticating = false);
    if (result == AppLockResult.success) {
      widget.provider.unlock();
    }
  }

  void _onKey(String key) {
    if (_pin.length >= _pinLength) return;
    setState(() {
      _pin += key;
      _error = false;
    });
    if (_pin.length == _pinLength) _checkPin();
  }

  void _onDelete() {
    if (_pin.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = false;
    });
  }

  Future<void> _checkPin() async {
    final ok = await widget.provider.verifyPin(_pin);
    if (!mounted) return;
    if (!ok) {
      HapticFeedback.heavyImpact();
      if (!MediaQuery.disableAnimationsOf(context))
        _shakeCtrl.forward(from: 0.0);
      setState(() {
        _error = true;
        _pin = '';
      });
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 60),

            // ── App icon + title ─────────────────────────────────────
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.brandNavy,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryStart.withAlpha(77),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Image(
                  image: AssetImage(AppStrings.appMarkAsset),
                  excludeFromSemantics: true,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              AppStrings.appName,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Enter your PIN to continue',
              style: TextStyle(
                color: cs.onSurface.withAlpha(128),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 48),

            // ── PIN dots with horizontal shake ───────────────────────
            AnimatedBuilder(
              animation: _shakeAnim,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(_shakeAnim.value * .45, 0.0),
                  child: child,
                );
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pinLength,
                  (i) => AnimatedContainer(
                    duration: AppMotion.duration(context),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _error
                          ? AppColors.accent
                          : i < _pin.length
                          ? AppColors.primaryStart
                          : AppColors.primaryStart.withAlpha(46),
                      boxShadow: i < _pin.length && !_error
                          ? [
                              BoxShadow(
                                color: AppColors.primaryStart.withAlpha(102),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ]
                          : [],
                    ),
                  ),
                ),
              ),
            ),
            if (_error) ...[
              const SizedBox(height: 16),
              const Text(
                'Incorrect PIN',
                style: TextStyle(
                  color: AppColors.accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            const Spacer(),

            // ── Keypad ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48),
              child: Column(
                children: [
                  _buildRow(['1', '2', '3']),
                  const SizedBox(height: 12),
                  _buildRow(['4', '5', '6']),
                  const SizedBox(height: 12),
                  _buildRow(['7', '8', '9']),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: widget.provider.biometricAvailable
                            ? _KeypadButton(
                                onTap: _tryBiometric,
                                child: _isAuthenticating
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          color: AppColors.primaryStart,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.fingerprint_rounded,
                                        color: AppColors.primaryStart,
                                        size: 28,
                                      ),
                              )
                            : const SizedBox(),
                      ),
                      Expanded(
                        child: _KeypadButton(
                          onTap: () => _onKey('0'),
                          child: const Text(
                            '0',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _KeypadButton(
                          onTap: _onDelete,
                          child: const Icon(Icons.backspace_outlined, size: 20),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(List<String> keys) {
    return Row(
      children: keys
          .map(
            (k) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _KeypadButton(
                  onTap: () => _onKey(k),
                  child: Text(
                    k,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _KeypadButton extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  const _KeypadButton({required this.onTap, required this.child});

  @override
  State<_KeypadButton> createState() => _KeypadButtonState();
}

class _KeypadButtonState extends State<_KeypadButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: AppMotion.duration(context),
        curve: Curves.easeOutCubic,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: cs.onSurface.withAlpha(isDark ? 20 : 13),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outline.withAlpha(13)),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

// ── PIN Setup Screen (used from Settings) ─────────────────────────────────

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  String? _confirmPin;
  bool _isConfirming = false;
  bool _error = false;
  static const _pinLength = 4;

  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 16.0), weight: 1),
      TweenSequenceItem(
        tween: Tween<double>(begin: 16.0, end: -16.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -16.0, end: 12.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 12.0, end: -12.0),
        weight: 2,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -12.0, end: 6.0),
        weight: 2,
      ),
      TweenSequenceItem(tween: Tween<double>(begin: 6.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _onKey(String key) {
    if (_pin.length >= _pinLength) return;
    setState(() {
      _pin += key;
      _error = false;
    });
    if (_pin.length == _pinLength) {
      if (!_isConfirming) {
        setState(() {
          _confirmPin = _pin;
          _pin = '';
          _isConfirming = true;
        });
      } else {
        if (_pin == _confirmPin) {
          context.read<AppLockProvider>().setupPin(_pin);
          Navigator.pop(context, true);
        } else {
          HapticFeedback.heavyImpact();
          if (!MediaQuery.disableAnimationsOf(context))
            _shakeCtrl.forward(from: 0.0);
          setState(() {
            _error = true;
            _pin = '';
          });
        }
      }
    }
  }

  void _onDelete() {
    if (_pin.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: cs.onSurface.withAlpha(153),
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Set PIN',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 40),
            Text(
              _isConfirming ? 'Confirm your PIN' : 'Create a PIN',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isConfirming
                  ? 'Enter the same PIN again'
                  : 'Choose a 4-digit PIN',
              style: TextStyle(
                color: cs.onSurface.withAlpha(128),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 40),
            AnimatedBuilder(
              animation: _shakeAnim,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(_shakeAnim.value * .45, 0.0),
                  child: child,
                );
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pinLength,
                  (i) => AnimatedContainer(
                    duration: AppMotion.duration(context),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _error
                          ? AppColors.accent
                          : i < _pin.length
                          ? AppColors.primaryStart
                          : AppColors.primaryStart.withAlpha(46),
                      boxShadow: i < _pin.length && !_error
                          ? [
                              BoxShadow(
                                color: AppColors.primaryStart.withAlpha(102),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ]
                          : [],
                    ),
                  ),
                ),
              ),
            ),
            if (_error)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: const Text(
                  'PINs don\'t match. Try again.',
                  style: TextStyle(
                    color: AppColors.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48),
              child: Column(
                children: [
                  _buildRow(context, ['1', '2', '3']),
                  const SizedBox(height: 12),
                  _buildRow(context, ['4', '5', '6']),
                  const SizedBox(height: 12),
                  _buildRow(context, ['7', '8', '9']),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(child: SizedBox()),
                      Expanded(
                        child: _KeypadButton(
                          onTap: () => _onKey('0'),
                          child: const Text(
                            '0',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _KeypadButton(
                          onTap: _onDelete,
                          child: const Icon(Icons.backspace_outlined, size: 20),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, List<String> keys) {
    return Row(
      children: keys
          .map(
            (k) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _KeypadButton(
                  onTap: () => _onKey(k),
                  child: Text(
                    k,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
