import 'package:decision_support_tool/data/static_data_models.dart';

/// Maps a computed comfort level (an int, 1-4) back to whichever answer
/// text the active jurisdiction's TOML uses for it ("Level 4" in
/// `comfort-level.toml`, "BLTS-4" in `comfort-level-washoe.toml`) by
/// matching the trailing digit in each answer's text, rather than
/// hardcoding either jurisdiction's label format in the drawing service.
///
/// This mirrors [AnswerRangeMatcher]'s fix for the pedestrian/bicycle
/// crash questions: a hardcoded label table silently breaks the moment
/// either TOML's wording changes, and can never work for two differently
/// worded jurisdiction variants at once.
class ComfortLevelAnswerMatcher {
  static int matchIndex(List<Answer> answers, int level) {
    final trailingDigits = RegExp(r'(\d+)\s*$');
    for (var i = 0; i < answers.length; i++) {
      final match = trailingDigits.firstMatch(answers[i].text.trim());
      if (match == null) continue;
      if (int.tryParse(match.group(1)!) == level) return i;
    }
    return -1;
  }
}
