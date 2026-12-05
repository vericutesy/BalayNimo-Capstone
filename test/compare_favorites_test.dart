import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/comparison/domain/compare_selection.dart';
import 'package:balaynimo/features/favorites/domain/favorites_repository.dart';

void main() {
  group('CompareSelection', () {
    test('adds, removes and toggles', () {
      var s = const CompareSelection();
      s = s.toggle('a');
      expect(s.ids, ['a']);
      expect(s.canCompare, isFalse);
      s = s.toggle('b');
      expect(s.canCompare, isTrue);
      s = s.toggle('a');
      expect(s.ids, ['b']);
    });

    test('is capped at 3 and ignores additions when full', () {
      var s = const CompareSelection().toggle('a').toggle('b').toggle('c');
      expect(s.isFull, isTrue);
      expect(s.toggle('d').ids, ['a', 'b', 'c']);
      // but a selected item can still be removed when full
      expect(s.toggle('b').ids, ['a', 'c']);
    });

    test('remove and clear', () {
      final s = const CompareSelection(['a', 'b']);
      expect(s.remove('a').ids, ['b']);
      expect(s.clear().ids, isEmpty);
    });
  });

  test('favorite doc id is deterministic', () {
    expect(FavoritesRepository.docId('u1', 'p9'), 'u1_p9');
  });
}

