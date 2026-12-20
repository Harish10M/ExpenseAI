// Run with flutter test --no-test-assets tool/render_brand.dart to regenerate every icon.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/utils/constants.dart';

const _res = 'android/app/src/main/res';

/// One rounded K silhouette for the app, launcher, and themed icon.
void _mark(ui.Canvas canvas, {bool monochrome = false}) {
  final stem = ui.Path()
    ..moveTo(7, 59)
    ..lineTo(7, 15)
    ..cubicTo(7, -3, 34, -3, 34, 15)
    ..lineTo(34, 34)
    ..cubicTo(22, 43, 12, 51, 7, 59)
    ..close();
  final sweep = ui.Path()
    ..moveTo(7, 84)
    ..cubicTo(7, 61, 27, 46, 47, 29)
    ..lineTo(72, 7)
    ..cubicTo(88, -7, 105, 10, 91, 24)
    ..cubicTo(81, 35, 67, 43, 52, 50)
    ..cubicTo(35, 59, 33, 69, 33, 84)
    ..cubicTo(33, 104, 7, 104, 7, 84)
    ..close();
  final leg = ui.Path()
    ..moveTo(40, 62)
    ..cubicTo(45, 52, 58, 49, 68, 58)
    ..lineTo(93, 80)
    ..cubicTo(107, 94, 89, 108, 75, 94)
    ..lineTo(40, 62)
    ..close();

  void fill(ui.Path path, ui.Offset from, ui.Offset to, List<ui.Color> colors) {
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = const ui.Color(0xffffffff)
        ..shader = monochrome
            ? null
            : ui.Gradient.linear(from, to, colors, const [0, .57, 1]),
    );
  }

  fill(stem, const ui.Offset(14, 5), const ui.Offset(28, 57), const [
    ui.Color(0xff83faff),
    ui.Color(0xff10b4f5),
    ui.Color(0xff1856e1),
  ]);
  fill(leg, const ui.Offset(53, 53), const ui.Offset(91, 98), const [
    ui.Color(0xff12cffa),
    ui.Color(0xff226af9),
    ui.Color(0xff1244c6),
  ]);
  fill(sweep, const ui.Offset(13, 95), const ui.Offset(91, 7), const [
    ui.Color(0xff245af5),
    ui.Color(0xff165ef8),
    ui.Color(0xff20dbfa),
  ]);
}

Future<void> _render(
  String path,
  int pixels,
  double fraction, {
  bool background = false,
  bool round = false,
  bool mono = false,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final size = pixels.toDouble();
  if (background) {
    final rect = ui.Rect.fromLTWH(0, 0, size, size);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        rect,
        ui.Radius.circular(size * (round ? .5 : 0)),
      ),
      ui.Paint()..color = AppColors.brandNavy,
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
    await _render('assets/icon/app_icon.png', 1024, .60, background: true);
    await _render('assets/icon/kharchu_adaptive.png', 1080, .45);
    await _render('android/ic_launcher-web.png', 512, .60, background: true);
    await _render('android/playstore-icon.png', 512, .60, background: true);
    await _render(
      '$_res/drawable/kharchu_notification.png',
      96,
      .85,
      mono: true,
    );
    for (final (density, size) in [
      ('ldpi', 36),
      ('mdpi', 48),
      ('hdpi', 72),
      ('xhdpi', 96),
      ('xxhdpi', 144),
      ('xxxhdpi', 192),
    ]) {
      final prefix = '$_res/mipmap-$density/ic_launcher';
      await _render('$prefix.png', size, .60, background: true);
      await _render(
        '${prefix}_round.png',
        size,
        .60,
        background: true,
        round: true,
      );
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
