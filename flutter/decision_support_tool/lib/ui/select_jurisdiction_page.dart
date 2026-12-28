import 'package:decision_support_tool/ui/assessment_view_model.dart';
import 'package:flutter/material.dart';

class SelectJurisdictionPage extends StatefulWidget {
  const SelectJurisdictionPage({
    super.key,
    required this.viewModel,
    required this.scrollFocusNode,
  });

  final AssessmentViewModel viewModel;

  /// Owned and focused by [AssessmentApp] whenever this page becomes the
  /// active one in its PageView, so arrow keys scroll it. See
  /// assessment_app.dart for why this can't just be `autofocus: true` here.
  final FocusNode scrollFocusNode;

  @override
  State<SelectJurisdictionPage> createState() => _SelectJurisdictionPageState();
}

class _SelectJurisdictionPageState extends State<SelectJurisdictionPage> {
  static const _nextButtonFontSize = 16.0;

  AssessmentViewModel get _viewModel => widget.viewModel;

  double get _screenWidth => MediaQuery.of(context).size.width;
  double get _screenHeight => MediaQuery.of(context).size.height;

  /// Below this width, a phone-sized screen rather than a desktop/tablet
  /// one — used to give the AppBar title and radio option labels enough
  /// room to read normally instead of truncating/breaking mid-word.
  static const double _narrowBreakpoint = 600;

  bool get _narrow => _screenWidth < _narrowBreakpoint;

  @override
  Widget build(BuildContext _) {
    // assert(widget.viewModel.staticData.value != null);
    // assert(widget.viewModel.formData.value != null);

    return Scaffold(
      appBar: AppBar(
        // A single line with manual spacing ("Jurisdiction:     Choose...")
        // has no room to wrap, so it just truncated with an ellipsis on
        // narrow screens. A real title/subtitle instead fits comfortably
        // at any width this app supports.
        toolbarHeight: 64,
        title: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jurisdiction', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(
              'Choose the appropriate jurisdiction',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        child: Focus(
          focusNode: widget.scrollFocusNode,
          canRequestFocus: true,
          skipTraversal: true,
          child: Center(
            child: ValueListenableBuilder(
              valueListenable: _viewModel.selectedJurisdictionIndex,
              builder: (_, selectedIndexValue, _) => RadioGroup<int>(
                groupValue: selectedIndexValue,
                onChanged: (index) => setState(() {
                  _viewModel.selectJurisdiction(index);
                }),
                child: Column(
                  children: [
                    // Padding above list of options
                    Padding(padding: EdgeInsets.only(top: _screenHeight * 0.15)),

                    // Radio group
                    for (final (i, (_, ai))
                        in _viewModel
                            .staticData!
                            .assessmentInfoPairsSorted
                            .indexed)
                      _buildWidgetRadioButtonContainer(i, ai.jurisdiction),

                    // Next button container
                    _buildWidgetNextButtonContainer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWidgetNextButtonContainer() => Align(
    alignment: Alignment.centerRight,
    child: Container(
      padding: EdgeInsets.only(right: _screenWidth * 0.0376),
      child: ValueListenableBuilder(
        valueListenable: widget.viewModel.selectedJurisdictionIndex,
        builder: (_, index, _) =>
            _buildWidgetNextButton(enabled: index != null),
      ),
    ),
  );

  Widget _buildWidgetNextButton({required bool enabled}) {
    final void Function()? onTap = (enabled)
        ? () async {
            await _viewModel.startAssessment();
            _viewModel.goToNextPage();
          }
        : null;

    return InkWell(
      enableFeedback: false,
      onTap: onTap,
      child: IntrinsicWidth(
        child: Container(
          height: _screenHeight * 0.047,
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          color: (enabled)
              ? const Color.fromARGB(255, 147, 88, 255)
              : const Color.fromARGB(255, 205, 192, 229),
          alignment: Alignment.center,
          child: Text(
            'Go To Step 1',
            style: TextStyle(
              fontSize: _nextButtonFontSize,
              color: (enabled)
                  ? null
                  : const Color.fromARGB(255, 103, 103, 103),
            ),
            softWrap: false,
          ),
        ),
      ),
    );
  }

  Widget _buildWidgetRadioButtonContainer(int index, String jurisdiction) {
    // These are already stacked one per line (not side-by-side), so the
    // width cap below is only cosmetic -- it just keeps each option from
    // stretching edge-to-edge on a wide desktop window. On a narrow
    // screen that same cap (e.g. 160px at a 400px-wide phone) leaves too
    // little room next to RadioListTile's own leading circle/padding for
    // longer names like "Henderson" to even wrap at a word boundary, so
    // they broke mid-word instead.
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: _narrow ? _screenWidth * 0.7 : _screenWidth * 0.15,
        maxWidth: _narrow ? _screenWidth * 0.92 : _screenWidth * 0.4,
      ),
      child: RadioListTile<int>(title: Text(jurisdiction), value: index),
    );
  }
}
