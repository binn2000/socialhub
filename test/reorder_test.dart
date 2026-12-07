import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_learning/utils/reorder.dart';

void main() {
  test(
    'moveItem moves forwards and backwards without touching the original',
    () {
      final list = ['a', 'b', 'c', 'd'];
      expect(moveItem(list, 0, 2), ['b', 'c', 'a', 'd']);
      expect(moveItem(list, 3, 0), ['d', 'a', 'b', 'c']);
      expect(list, ['a', 'b', 'c', 'd']);
    },
  );

  test('moveItem clamps the target and ignores a bad source', () {
    expect(moveItem(['a', 'b', 'c'], 0, 99), ['b', 'c', 'a']);
    expect(moveItem(['a', 'b', 'c'], 2, -5), ['c', 'a', 'b']);
    expect(moveItem(['a', 'b'], 5, 0), ['a', 'b']);
    expect(moveItem(<String>[], 0, 1), <String>[]);
  });
}
