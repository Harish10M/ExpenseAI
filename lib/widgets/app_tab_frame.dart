import 'home_privacy.dart';
import '../models/category.dart';
import '../utils/motion.dart';
import '../screens/groups_screen.dart';
import 'package:flutter/material.dart';
import '../screens/settings_screen.dart';
import '../screens/add_expense_screen.dart';
import '../utils/constants.dart';
import '../utils/transitions.dart';
import 'bottom_nav.dart';

Future<void> showQuickExpenseEntry(
  BuildContext context, {
  ExpenseCategory? category,
}) {
  // Retain the form while the keyboard reports a new inset every frame.
  final form = RepaintBoundary(
    child: AddExpenseScreen(initialCategory: category),
  );
  return showModalBottomSheet<void>(
    backgroundColor: Theme.of(context).colorScheme.surface,
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    sheetAnimationStyle: AppMotion.sheet(context),
    useSafeArea: true,
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      final keyboard = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: MediaQuery.removeViewInsets(
          context: sheetContext,
          removeBottom: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  (MediaQuery.sizeOf(sheetContext).height * .9 - keyboard)
                      .clamp(180.0, double.infinity),
            ),
            child: form,
          ),
        ),
      );
    },
  );
}

/// Shared chrome reserves the dock's complete height and clips every tab viewport.
class AppTabFrame extends StatefulWidget {
  const AppTabFrame({
    super.key,
    required this.body,
    required this.currentIndex,
    required this.onTab,
    required this.onAdd,
  });
  final Widget body;
  final int currentIndex;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;
  @override
  State<AppTabFrame> createState() => _AppTabFrameState();
}

class _AppTabFrameState extends State<AppTabFrame> {
  bool hidden = false;
  @override
  Widget build(BuildContext context) {
    final frame = Scaffold(
      extendBody: false,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 12, 4),
              child: Row(
                children: [
                  Image.asset(
                    AppStrings.appMarkAsset,
                    width: 32,
                    height: 32,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppStrings.appName,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 20,
                        letterSpacing: -.6,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.currentIndex == 0)
                    IconButton(
                      tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => hidden = !hidden),
                    ),
                  IconButton(
                    tooltip: 'Shared expenses',
                    onPressed: () => Navigator.push(
                      context,
                      sharedAxisRoute(const GroupsScreen()),
                    ),
                    icon: const Icon(Icons.people_outline_rounded),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => Navigator.push(
                      context,
                      sharedAxisRoute(const SettingsScreen()),
                    ),
                    icon: const Icon(Icons.account_circle_outlined),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRect(
                key: const ValueKey('tab-viewport'),
                child: HomePrivacy(hidden: hidden, child: widget.body),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNav(
        currentIndex: widget.currentIndex,
        onTap: widget.onTab,
        onAddTap: widget.onAdd,
      ),
    );
    // The foreground route owns its keyboard. Keep the dock and the tab
    // viewports at their original size while a modal moves above them.
    return _TabInsets(child: frame);
  }
}

class _TabInsets extends StatelessWidget {
  const _TabInsets({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final covered = ModalRoute.isCurrentOf(context) == false;
    return MediaQuery(
      data: covered
          ? media.copyWith(
              viewInsets: EdgeInsets.zero,
              padding: media.viewPadding,
            )
          : media,
      child: child,
    );
  }
}
