// Covers ComfortLevelAnswerMatcher: maps a computed level (int, 1-4) back
// to whichever answer text the active jurisdiction's TOML uses for it,
// by trailing-digit match rather than a hardcoded label table -- the
// same fix applied to the crash questions' "Could not match answer
// range" bug, for the same underlying reason (two jurisdictions word the
// same 1-4 scale differently: "Level 4" vs "BLTS-4").
import 'package:flutter_test/flutter_test.dart';
import 'package:decision_support_tool/data/static_data_models.dart';
import 'package:decision_support_tool/services/comfort_level_answer_matcher.dart';

Answer _answer(String text, double points) => Answer(text: text, points: points);

void main() {
  group('ComfortLevelAnswerMatcher', () {
    // Mirrors assets/question_info/comfort-level.toml exactly.
    final comfortLevelAnswers = [
      _answer('Level 4', 2.625),
      _answer('Level 3', 5.75),
      _answer('Level 2', 8.875),
      _answer('Level 1', 12.00),
    ];

    // Mirrors assets/question_info/comfort-level-washoe.toml -- same
    // levels, differently worded, same points. A hardcoded label table
    // could never match both wordings for the same computed level.
    final washoeAnswers = [
      _answer('BLTS-4', 2.625),
      _answer('BLTS-3', 5.75),
      _answer('BLTS-2', 8.875),
      _answer('BLTS-1', 12.00),
    ];

    test('matches each plain "Level N" answer by its number', () {
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 4), 0);
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 3), 1);
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 2), 2);
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 1), 3);
    });

    test('matches each Washoe "BLTS-N" answer by its number', () {
      expect(ComfortLevelAnswerMatcher.matchIndex(washoeAnswers, 4), 0);
      expect(ComfortLevelAnswerMatcher.matchIndex(washoeAnswers, 3), 1);
      expect(ComfortLevelAnswerMatcher.matchIndex(washoeAnswers, 2), 2);
      expect(ComfortLevelAnswerMatcher.matchIndex(washoeAnswers, 1), 3);
    });

    test(
      'same computed level matches a different index under each jurisdiction\'s '
      'identically-ordered-but-differently-worded answers consistently',
      () {
        for (final level in [1, 2, 3, 4]) {
          final plainIndex = ComfortLevelAnswerMatcher.matchIndex(
            comfortLevelAnswers,
            level,
          );
          final washoeIndex = ComfortLevelAnswerMatcher.matchIndex(
            washoeAnswers,
            level,
          );
          expect(comfortLevelAnswers[plainIndex].text, contains('$level'));
          expect(washoeAnswers[washoeIndex].text, contains('$level'));
        }
      },
    );

    test('returns -1 for a level with no matching answer', () {
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 5), -1);
      expect(ComfortLevelAnswerMatcher.matchIndex(comfortLevelAnswers, 0), -1);
    });

    test('returns -1 for an empty answer list', () {
      expect(ComfortLevelAnswerMatcher.matchIndex([], 1), -1);
    });
  });
}
