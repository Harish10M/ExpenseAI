import 'package:flutter/material.dart';

import '../utils/constants.dart';

/// The mark supplies the K in Kharchu. Keep the full name for screen readers.
class KharchuWordmark extends StatelessWidget {
  const KharchuWordmark({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          AppStrings.appMarkAsset,
          width: size,
          height: size,
          excludeFromSemantics: true,
        ),
        KharchuWordmarkLetters(size: size, color: color),
      ],
    ),
  );
}

/// The letters are also used in the splash, where they animate separately.
class KharchuWordmarkLetters extends StatelessWidget {
  const KharchuWordmarkLetters({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    'harchu',
    semanticsLabel: AppStrings.appName,
    style: TextStyle(
      fontFamily: 'Outfit',
      fontSize: size * .74,
      height: 1.1,
      color: color,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * .022,
    ),
  );
}
