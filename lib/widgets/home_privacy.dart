import 'package:flutter/material.dart';

/// Home-only display preference. Never change the values used for calculations.
class HomePrivacy extends InheritedWidget {
  const HomePrivacy({super.key, required this.hidden, required super.child});
  final bool hidden;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomePrivacy>()?.hidden ??
      false;

  static final _numbers = RegExp(r'[0-9]+(?:[,.%][0-9]+)*%?');
  static String mask(BuildContext context, String text) =>
      of(context) ? text.replaceAll(_numbers, '•••') : text;
  @override
  bool updateShouldNotify(HomePrivacy oldWidget) => hidden != oldWidget.hidden;
}
