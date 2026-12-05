/// Ordered set of property ids chosen for side-by-side comparison.
class CompareSelection {
  const CompareSelection([this.ids = const []]);

  static const maxItems = 3;

  final List<String> ids;

  bool contains(String id) => ids.contains(id);
  bool get isFull => ids.length >= maxItems;
  bool get canCompare => ids.length >= 2;

  /// Removes [id] if present; otherwise adds it unless the selection is full.
  /// Check [isFull] first to explain why nothing was added.
  CompareSelection toggle(String id) {
    if (contains(id)) return CompareSelection([...ids]..remove(id));
    if (isFull) return this;
    return CompareSelection([...ids, id]);
  }

  CompareSelection remove(String id) => CompareSelection([...ids]..remove(id));
  CompareSelection clear() => const CompareSelection();
}
