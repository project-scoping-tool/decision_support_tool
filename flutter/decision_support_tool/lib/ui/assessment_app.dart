import 'package:decision_support_tool/ui/assessment_view_model.dart';
import 'package:decision_support_tool/ui/question_section_page.dart';
import 'package:decision_support_tool/ui/recommendations_page.dart';
import 'package:decision_support_tool/ui/select_jurisdiction_page.dart';
import 'package:flutter/material.dart';

class AssessmentApp extends StatefulWidget {
  const AssessmentApp({super.key, required this.viewModel});

  final AssessmentViewModel viewModel;

  @override
  State<AssessmentApp> createState() => _AssessmentAppState();
}

class _AssessmentAppState extends State<AssessmentApp> {
  AssessmentViewModel get _viewModel => widget.viewModel;

  late final PageController _pageController;

  // One keyboard-scroll focus node per PageView page (jurisdiction select,
  // step 1, step 2, recommendations). All four pages stay mounted at once
  // inside the single PageView, sharing one FocusScope, so a plain
  // `autofocus: true` on each page's own content (as used by the
  // standalone landing/instructions routes) only ever wins for whichever
  // page happens to build first -- it never moves to the page the user
  // actually navigates to. Explicitly requesting focus for the *active*
  // page's node here, on every page change, is what keeps arrow-key
  // scrolling targeting the page currently on screen.
  final List<FocusNode> _pageScrollFocusNodes = List.generate(
    4,
    (_) => FocusNode(debugLabel: 'pageScroll'),
  );

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    // Must happen before the listener below is attached, and before the
    // PageView is built: this PageController always starts at page 0, but
    // the view model is long-lived and may still have a stale non-zero
    // `page` left over from a previous time this widget was mounted (see
    // [AssessmentViewModel.resetToStart]). Resetting first keeps them in
    // sync from the start, so later [goToNextPage]/[goToPreviousPage]
    // calls compute their target relative to what's actually on screen.
    _viewModel.resetToStart();
    _viewModel.load(); // Asynchronously load static data from the view model.
    _viewModel.page.addListener(_onChangePage);
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestScrollFocusForActivePage());
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final node in _pageScrollFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ValueListenableBuilder(
        valueListenable: _viewModel.loaded,
        builder: (_, loadedValue, _) {
          if (loadedValue) {
            return PageView(
              controller: _pageController,
              children: [
                SelectJurisdictionPage(
                  viewModel: _viewModel,
                  scrollFocusNode: _pageScrollFocusNodes[0],
                ),
                ValueListenableBuilder(
                  valueListenable: _viewModel.hasStartedAssessment,
                  builder: (_, started, _) {
                    if (!started) return Placeholder();
                    return QuestionSectionPage(
                      viewModel: _viewModel.questionSectionViewModels[0],
                      sectionIndex: 0,
                      previousPageButtonText: 'Jurisdictions',
                      nextPageButtonText: 'Go to Step 2',
                      scrollFocusNode: _pageScrollFocusNodes[1],
                    );
                  },
                ),
                ValueListenableBuilder(
                  valueListenable: _viewModel.hasStartedAssessment,
                  builder: (_, started, _) {
                    if (!started) return Placeholder();
                    return QuestionSectionPage(
                      viewModel: _viewModel.questionSectionViewModels[1],
                      sectionIndex: 1,
                      previousPageButtonText: 'Go to Step 1',
                      nextPageButtonText: 'Go to Step 3',
                      scrollFocusNode: _pageScrollFocusNodes[2],
                    );
                  },
                ),
                ValueListenableBuilder(
                  valueListenable: _viewModel.hasStartedAssessment,
                  builder: (_, started, _) {
                    if (!started) return Placeholder();
                    return RecommendationsPage(
                      viewModel: _viewModel.recommendationsViewModel!,
                      scrollFocusNode: _pageScrollFocusNodes[3],
                    );
                  },
                ),
              ],
              physics: NeverScrollableScrollPhysics(),
            );
          } else {
            // When the view model has not loaded yet.
            return Center(child: CircularProgressIndicator());
          }
        },
      ),
    );
  }

  /// Called when the page changed.
  void _onChangePage() {
    _pageController.animateToPage(
      widget.viewModel.page.value,
      duration: Duration(milliseconds: 500),
      curve: Curves.easeInOutCirc,
    );
    _requestScrollFocusForActivePage();
  }

  void _requestScrollFocusForActivePage() {
    final node = _pageScrollFocusNodes[_viewModel.page.value];
    if (node.canRequestFocus) node.requestFocus();
  }
}
