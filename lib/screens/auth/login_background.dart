import 'package:flutter/material.dart';

/// Decorative category cards that bleed past the edges of the sign-in screen.
class LoginBackground extends StatelessWidget {
  const LoginBackground({super.key, required this.colors});

  final ColorScheme colors;

  static const _gap = 8.0;
  static const _lavender = Color(0xFFD2BCFA);
  static const _apricot = Color(0xFFF5C391);
  static const _mint = Color(0xFFA9DCCA);
  static const _blue = Color(0xFFADCCED);
  static const _rose = Color(0xFFEABBCB);

  static const _columns = [
    (
      stagger: .29,
      tiles: [
        (tint: _mint, asset: 'assets/auth/login-groceries.png'),
        (tint: _apricot, asset: 'assets/auth/login-coffee.png'),
        (tint: _blue, asset: 'assets/auth/login-transit.png'),
      ],
    ),
    (
      stagger: .49,
      tiles: [
        (tint: _blue, asset: 'assets/auth/login-transit.png'),
        (tint: null, asset: 'assets/auth/login-spending.png'),
        (tint: _rose, asset: 'assets/auth/login-savings.png'),
      ],
    ),
    (
      stagger: .08,
      tiles: [
        (tint: _rose, asset: 'assets/auth/setup-budget.png'),
        (tint: _mint, asset: 'assets/auth/setup-tracking.png'),
        (tint: _apricot, asset: 'assets/auth/login-coffee.png'),
      ],
    ),
    (
      stagger: .38,
      tiles: [
        (tint: _lavender, asset: 'assets/auth/login-coffee.png'),
        (tint: _blue, asset: 'assets/auth/login-transit.png'),
        (tint: _mint, asset: 'assets/auth/login-groceries.png'),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = colors.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth = constraints.maxWidth / 3.35;
            final tileHeight = tileWidth.clamp(104.0, 144.0);
            final stepX = tileWidth + _gap;
            final stepY = tileHeight + _gap;
            final gridWidth = _columns.length * stepX - _gap;
            final startX = (constraints.maxWidth - gridWidth) / 2;

            return ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (columnIndex, column) in _columns.indexed)
                    for (final (rowIndex, tile) in column.tiles.indexed)
                      Positioned(
                        left: startX + columnIndex * stepX,
                        top: (rowIndex - column.stagger) * stepY,
                        width: tileWidth,
                        height: tileHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              colors.surface,
                              tile.tint ?? colors.primaryContainer,
                              tile.tint == null ? .86 : (dark ? .23 : .48),
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Center(
                            child: FractionallySizedBox(
                              widthFactor: tile.tint == null ? .82 : .64,
                              heightFactor: tile.tint == null ? .77 : .63,
                              child: Image.asset(
                                tile.asset,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                      ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, .18, .52, .96],
                          colors: [
                            colors.surface.withValues(alpha: .26),
                            colors.surface.withValues(alpha: 0),
                            colors.surface.withValues(alpha: .12),
                            colors.surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
