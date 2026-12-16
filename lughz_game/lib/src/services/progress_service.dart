import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ProgressService {
  static const _completedKey = 'lughz_completed_levels_v1';
  static const _coinsKey = 'lughz_coins_v1';
  static const _hintKey = 'lughz_hints_v1';

  Future<Set<String>> completed() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_completedKey) ?? <String>[]).toSet();
  }

  Future<int> coins() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_coinsKey) ?? 30;
  }

  Future<int> hintsUsed() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_hintKey) ?? 0;
  }

  Future<void> complete(String levelId, {int reward = 5}) async {
    final p = await SharedPreferences.getInstance();
    final set = (p.getStringList(_completedKey) ?? <String>[]).toSet();
    if (set.add(levelId)) {
      await p.setStringList(_completedKey, set.toList());
      await p.setInt(_coinsKey, (p.getInt(_coinsKey) ?? 30) + reward);
    }
  }

  Future<bool> spendCoins(int amount) async {
    final p = await SharedPreferences.getInstance();
    final current = p.getInt(_coinsKey) ?? 30;
    if (current < amount) return false;
    await p.setInt(_coinsKey, current - amount);
    await p.setInt(_hintKey, (p.getInt(_hintKey) ?? 0) + 1);
    return true;
  }

  Future<void> resetForTesting() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_completedKey);
    await p.remove(_coinsKey);
    await p.remove(_hintKey);
  }
}
