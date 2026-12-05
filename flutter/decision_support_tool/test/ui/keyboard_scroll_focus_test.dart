// Regression test for KeyboardScrollFocus (lib/ui/keyboard_scroll_focus.dart).
//
// Root cause of the "arrow keys don't scroll the page" bug: on the real
// (web) build, WidgetsApp's web shortcut table maps plain ArrowUp/Down
// directly to ScrollIntent (see flutter/lib/src/widgets/app.dart's
// `_defaultWebShortcuts`), so that part already works. `ScrollAction.invoke`
// then resolves its target via `Scrollable.maybeOf(primaryFocus.context)` --
// i.e. it needs `primaryFocus` itself to sit *inside* the scrollable's
// subtree. But nothing in this app calls `requestFocus()` as a side effect
// of a tap (Flutter buttons only grab focus via keyboard navigation, e.g.
// Tab, never from a mouse/touch tap), so `primaryFocus` never moves off the
// route's own FocusScopeNode, which sits *above* every page's
// SingleChildScrollView. Since `Scrollable.maybeOf` only looks upward from
// a given context, it can never find a Scrollable that's a descendant of
// where focus actually is, and arrow keys do nothing.
//
// `flutter test`'s VM target uses a different (non-web) default shortcut
// table, where plain arrows mean focus traversal, not scrolling -- so an
// explicit web-like shortcut map is used here to reproduce the real build's
// key binding.
import 'package:decision_support_tool/ui/keyboard_scroll_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _webLikeShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.arrowDown): ScrollIntent(direction: AxisDirection.down),
};

Widget _buildPage({required ScrollController controller, required bool wrapInKeyboardScrollFocus}) {
  final content = Column(
    children: [
      ElevatedButton(onPressed: () {}, child: const Text('Button')),
      const SizedBox(height: 2000),
      const Text('Bottom'),
    ],
  );
  return MaterialApp(
    shortcuts: _webLikeShortcuts,
    home: Scaffold(
      body: SingleChildScrollView(
        controller: controller,
        child: wrapInKeyboardScrollFocus ? KeyboardScrollFocus(child: content) : content,
      ),
    ),
  );
}

void main() {
  testWidgets('without KeyboardScrollFocus, arrow-key scroll does nothing (reproduces the bug)', (
    tester,
  ) async {
    final controller = ScrollController();
    await tester.pumpWidget(_buildPage(controller: controller, wrapInKeyboardScrollFocus: false));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, 0.0);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, 0.0);
  });

  testWidgets('with KeyboardScrollFocus, arrow-key scroll works and keeps working after tapping a button', (
    tester,
  ) async {
    final controller = ScrollController();
    await tester.pumpWidget(_buildPage(controller: controller, wrapInKeyboardScrollFocus: true));

    // Tapping a button first (the normal user flow) must not break it --
    // Material buttons don't grab focus on tap, so this is a no-op for
    // focus, but it's worth asserting explicitly since it's the exact
    // sequence from the bug report.
    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0.0));

    final afterFirstScroll = controller.offset;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(afterFirstScroll));
  });
}
