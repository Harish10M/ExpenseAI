// Run with flutter test --no-test-assets tool/render_brand.dart to regenerate every icon.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/utils/constants.dart';

const _res = 'android/app/src/main/res';

/// A folded K on a 100-unit grid. The crease joins the stem to the lower arm.
void _mark(ui.Canvas canvas, {bool monochrome = false}) {
  final body = ui.Path()
    ..moveTo(0, 16)
    ..quadraticBezierTo(0, 0, 16, 0)
    ..lineTo(26, 0)
    ..quadraticBezierTo(35, 0, 35, 9)
    ..lineTo(35, 34)
    ..lineTo(61, 4)
    ..quadraticBezierTo(64, 0, 69, 0)
    ..lineTo(94, 0)
    ..cubicTo(100, 0, 101, 5, 97, 10)
    ..lineTo(57, 50)
    ..lineTo(96, 90)
    ..cubicTo(100, 94, 98, 100, 92, 100)
    ..lineTo(63, 100)
    ..quadraticBezierTo(58, 100, 55, 96)
    ..lineTo(33, 73)
    ..lineTo(26, 80)
    ..lineTo(26, 91)
    ..quadraticBezierTo(26, 100, 17, 100)
    ..lineTo(14, 100)
    ..quadraticBezierTo(0, 100, 0, 86)
    ..close();
  canvas.drawPath(
    body,
    ui.Paint()
      ..color = monochrome
          ? const ui.Color(0xffffffff)
          : AppColors.primaryStart,
  );
  if (!monochrome) {
    final fold = ui.Path()
      ..moveTo(26, 80)
      ..lineTo(26, 59)
      ..lineTo(59, 48)
      ..close();
    canvas.drawPath(fold, ui.Paint()..color = AppColors.primaryMid);
  }
}

Future<void> _render(
  String path,
  int pixels,
  double fraction, {
  bool black = false,
  bool round = false,
  bool mono = false,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final size = pixels.toDouble();
  if (black) {
    final rect = ui.Rect.fromLTWH(0, 0, size, size);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        rect,
        ui.Radius.circular(size * (round ? .5 : .225)),
      ),
      ui.Paint()..color = AppColors.background,
    );
  }
  final inset = size * (1 - fraction) / 2;
  canvas.translate(inset, inset);
  canvas.scale(size * fraction / 100);
  _mark(canvas, monochrome: mono);
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixels, pixels);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).writeAsBytes(bytes!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
}

void main() {
  test('render Kharchu icons', () async {
    await _render(AppStrings.appMarkAsset, 512, .88);
    await _render('assets/icon/app_icon.png', 1024, .60, black: true);
    await _render('assets/icon/kharchu_adaptive.png', 1080, .45);
    for (final (density, size) in [
      ('ldpi', 36),
      ('mdpi', 48),
      ('hdpi', 72),
      ('xhdpi', 96),
      ('xxhdpi', 144),
      ('xxxhdpi', 192),
    ]) {
      final prefix = '$_res/mipmap-$density/ic_launcher';
      await _render('$prefix.png', size, .60, black: true);
      await _render('${prefix}_round.png', size, .60, black: true, round: true);
      if (density == 'ldpi') continue;
      final full = size * 9 ~/ 4;
      await _render(
        '$_res/drawable-$density/ic_launcher_foreground.png',
        full,
        .45,
      );
      await _render('${prefix}_foreground.png', full, .45);
      await _render('${prefix}_monochrome.png', full, .45, mono: true);
    }
  });
}
