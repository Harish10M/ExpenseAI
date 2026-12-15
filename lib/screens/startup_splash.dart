import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/constants.dart';

/// The Android launcher and Flutter share the same black canvas.
/// Bootstrap owns the timeline so the auth check never replays the entrance.
class StartupSplash extends StatelessWidget {
  const StartupSplash({
    super.key,
    this.progress = const AlwaysStoppedAnimation(1),
  });
  final Animation<double> progress;
  static const background = AppColors.background;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: Center(
          child: Semantics(
            label: '${AppStrings.appName} is loading',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedBuilder(
                  animation: progress,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 10),
                    child: Text(
                      AppStrings.appName,
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 40,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  builder: (context, wordmark) {
                    final t = reduce ? 1.0 : progress.value;
                    final open = const Interval(
                      .14,
                      1,
                      curve: Curves.easeInOutCubic,
                    ).transform(t);
                    final settle = Curves.easeOutCubic.transform(t);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: 1.5 - .5 * settle,
                          child: const Image(
                            image: AssetImage(AppStrings.appMarkAsset),
                            width: 64,
                            height: 64,
                          ),
                        ),
                        ClipRect(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: open,
                            child: Opacity(opacity: open, child: wordmark),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
