import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/comparison/domain/compare_selection.dart';

class CompareNotifier extends Notifier<CompareSelection> {
  @override
  CompareSelection build() => const CompareSelection();

  /// Returns false when the selection is full and [id] was not added.
  bool toggle(String id) {
    if (!state.contains(id) && state.isFull) return false;
    state = state.toggle(id);
    return true;
  }

  void remove(String id) => state = state.remove(id);
  void clear() => state = state.clear();
}

final compareProvider =
    NotifierProvider<CompareNotifier, CompareSelection>(CompareNotifier.new);
