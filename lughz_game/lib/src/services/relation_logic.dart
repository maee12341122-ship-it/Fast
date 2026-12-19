import 'dart:math';
import '../models.dart';

/// Pure game rules for the relation-style engines (connectPairs, commonLink,
/// multiSelect, sequenceOrder). Kept free of widgets so it can be unit tested
/// and reused by the SQL migration generator.

/// Stable 32-bit FNV-1a hash. Unlike `String.hashCode` it is identical on every
/// platform and Dart version, so shuffles stay the same between app launches.
int stableSeed(String value) {
  var hash = 0x811C9DC5;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// Deterministic permutation of `0..length-1`. When [length] >= 2 the result
/// is never the identity, and it prefers permutations with no fixed points.
List<int> deterministicOrder(int length, String seed) {
  final base = List<int>.generate(length, (i) => i);
  if (length < 2) return base;
  final root = stableSeed(seed);
  List<int>? fallback;
  for (var attempt = 0; attempt < 64; attempt++) {
    final candidate = [...base]..shuffle(Random(root + attempt * 7919));
    final identity = List<int>.generate(length, (i) => i);
    var same = true;
    var fixedPoints = 0;
    for (var i = 0; i < length; i++) {
      if (candidate[i] != identity[i]) {
        same = false;
      } else {
        fixedPoints++;
      }
    }
    if (same) continue;
    fallback ??= candidate;
    if (fixedPoints == 0) return candidate;
  }
  return fallback ?? (base.reversed.toList());
}

/// Canonical answer of a connectPairs level: `left=right|left=right|...`.
String pairsAnswer(List<PairItem> pairs) =>
    pairs.map((p) => '${p.left}=${p.right}').join('|');

/// Canonical answer of a multiSelect level: the correct items in list order.
String selectionAnswer(List<String> items, List<int> correctIndexes) {
  final sorted = [...correctIndexes]..sort();
  return sorted.map((i) => items[i]).join('|');
}

/// Canonical answer of a sequenceOrder level: items in their correct order.
String orderAnswer(List<String> itemsInCorrectOrder) =>
    itemsInCorrectOrder.join('|');

/// Answer string the server stores for [level] in `private.level_answers`.
/// Memory and maze levels have no server-verifiable answer and return null.
String? serverAnswerFor(PuzzleLevel level) {
  switch (level.type) {
    case PuzzleType.memoryMatch:
    case PuzzleType.mazePath:
      return null;
    case PuzzleType.connectPairs:
      return pairsAnswer(level.pairs);
    case PuzzleType.multiSelect:
      return selectionAnswer(level.groupItems, level.correctIndexes);
    case PuzzleType.sequenceOrder:
      return orderAnswer(level.groupItems);
    default:
      return level.answer;
  }
}

/// Whether the player's [selected] indexes equal the [correct] set exactly.
bool selectionIsCorrect(Set<int> selected, List<int> correct) =>
    selected.length == correct.length && selected.containsAll(correct);

/// Hint about a wrong multiSelect attempt without revealing the answer set.
/// Returns `extra` when something chosen does not belong, otherwise `missing`.
String selectionDiagnosis(Set<int> selected, List<int> correct) {
  final answer = correct.toSet();
  return selected.any((i) => !answer.contains(i)) ? 'extra' : 'missing';
}

/// Whether [placed] (item indexes in the order tapped) is the correct order.
bool orderIsCorrect(List<int> placed, int itemCount) {
  if (placed.length != itemCount) return false;
  for (var i = 0; i < itemCount; i++) {
    if (placed[i] != i) return false;
  }
  return true;
}

/// Whether [leftIndex] and [rightIndex] (both indexes into `level.pairs`) are
/// a valid relation. Using indexes keeps duplicates in the right column safe.
bool pairMatches(int leftIndex, int rightIndex) => leftIndex == rightIndex;
