/// A copy of [list] with the item at [from] moved to position [to] (both
/// clamped to the list). Same rule as the web's `moveItem`.
List<T> moveItem<T>(List<T> list, int from, int to) {
  if (list.isEmpty || from < 0 || from >= list.length) return List.of(list);
  final target = to.clamp(0, list.length - 1);
  final copy = List.of(list);
  final item = copy.removeAt(from);
  copy.insert(target, item);
  return copy;
}
