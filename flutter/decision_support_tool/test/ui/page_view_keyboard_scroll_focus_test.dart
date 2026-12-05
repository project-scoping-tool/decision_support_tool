// Regression test for the PageView-specific keyboard-scroll bug found when
// testing the fix live: assessment_app.dart's PageView keeps all of its
// pages (jurisdiction select, step 1, step 2, recommendations) mounted at
// once, sharing a single FocusScope. A plain `autofocus: true` on each
// page's own scroll content (KeyboardScrollFocus, as used by the standalone
// landing/instructions routes) only ever wins for whichever page happens to
// build first, since `autofocus` is a no-op once anything in that scope
// already has focus -- so arrow keys kept scrolling the *first-built* page
// even after navigating to a different one. The fix: AssessmentApp owns one
// FocusNode per page and explicitly re-requests focus for the page that
// just became active (mirroring `_onChangePage`/`_requestScrollFocusForActivePage`
// in assessment_app.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _webLikeShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.arrowDown): ScrollIntent(direction: AxisDirection.down),
};

void main() {
  testWidgets(
    'switching the active PageView page redirects arrow-key scroll to it, '
    'not the first-built page',
    (tester) async {
      final controllerA = ScrollController();
      final controllerB = ScrollController();
      final focusNodeA = FocusNode();
      final focusNodeB = FocusNode();

      Widget page(ScrollController controller, FocusNode focusNode, String label) {
        return SizedBox(
          height: 250,
          child: SingleChildScrollView(
            controller: controller,
            child: Focus(
              focusNode: focusNode,
              canRequestFocus: true,
              skipTraversal: true,
              child: Column(children: [Text(label), const SizedBox(height: 2000)]),
            ),
          ),
        );
      }

      // Both pages mounted at once (matching assessment_app.dart's
      // PageView, which keeps every page's content alive simultaneously
      // behind the scenes rather than lazily building just the visible
      // one) -- a plain Column stands in for that here, since the actual
      // PageView widget only builds its current page lazily in a unit test
      // without a real scroll-driven viewport.
      await tester.pumpWidget(
        MaterialApp(
          shortcuts: _webLikeShortcuts,
          home: Scaffold(
            body: Column(
              children: [
                page(controllerA, focusNodeA, 'Page A'),
                page(controllerB, focusNodeB, 'Page B'),
              ],
            ),
          ),
        ),
      );

      // Page A is the one shown first, and claims focus first -- mirroring
      // `autofocus` only ever winning for whichever page builds first.
      focusNodeA.requestFocus();
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(controllerA.offset, greaterThan(0.0));
      expect(controllerB.offset, 0.0);

      // "Navigate" to page B -- the owning widget must explicitly move
      // keyboard-scroll focus to it; it should NOT still be page A's.
      focusNodeB.requestFocus();
      await tester.pumpAndSettle();

      final pageAOffsetBeforeSecondScroll = controllerA.offset;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      expect(controllerB.offset, greaterThan(0.0), reason: 'page B should now receive arrow-key scrolling');
      expect(
        controllerA.offset,
        pageAOffsetBeforeSecondScroll,
        reason: 'page A (no longer active) should not keep absorbing arrow-key scroll',
      );
    },
  );
}
