import 'package:flutter/material.dart';

/// Wrap a page's scrollable content in this (as the direct child of its
/// `SingleChildScrollView`) so arrow-key presses scroll the page.
///
/// Flutter resolves a keyboard `ScrollIntent` via
/// `Scrollable.maybeOf(primaryFocus.context)`, which only looks *upward*
/// from wherever focus currently is -- it never finds a `Scrollable` that's
/// a descendant of the focused node. Tapping a button doesn't move focus in
/// Flutter (only explicit keyboard navigation, e.g. Tab, does), so
/// `primaryFocus` otherwise stays on the route's own `FocusScopeNode`, which
/// sits *above* every page's `SingleChildScrollView`, and arrow keys do
/// nothing without this.
///
/// Only safe for a page that's the sole content of its route (landing,
/// instructions): `autofocus` only claims focus if nothing in the route's
/// FocusScope already has it, so it can't be used for pages that share one
/// FocusScope with others that stay mounted at the same time (e.g. the
/// PageView in assessment_app.dart) -- see `scrollFocusNode` on
/// SelectJurisdictionPage/QuestionSectionPage/RecommendationsPage instead.
class KeyboardScrollFocus extends StatelessWidget {
  const KeyboardScrollFocus({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Focus(autofocus: true, canRequestFocus: true, skipTraversal: true, child: child);
  }
}
