```dart
import 'package:flutter/material.dart';

enum PuzzleType {
  pictureWord, letterGrid, proverb, crossword, treasure, password,
  numberPattern, mathChallenge, memoryMatch, visualPattern, quickChoice,
  logicRiddle, mazePath, oddOneOut, sequenceChallenge, pictureLogic, connectPairs,
}

extension PuzzleTypeLabel on PuzzleType {
  String get label => switch (this) {
    PuzzleType.pictureWord => 'صورة وكلمة',
    PuzzleType.letterGrid => 'شبكة الحروف',
    PuzzleType.proverb => 'أمثال وحكم',
    PuzzleType.crossword => 'كلمات متقاطعة',
    PuzzleType.treasure => 'مهمة الكنز',
    PuzzleType.password => 'كلمة السر',
    PuzzleType.numberPattern => 'تسلسل منطقي',
    PuzzleType.mathChallenge => 'تحدي رياضي',
    PuzzleType.memoryMatch => 'اختبار الذاكرة',
    PuzzleType.visualPattern => 'نمط بصري',
    PuzzleType.quickChoice => 'تحدي سريع',
    PuzzleType.logicRiddle => 'لغز استنتاج',
    PuzzleType.mazePath => 'متاهة المسار',
    PuzzleType.oddOneOut => 'اكتشف المختلف',
    PuzzleType.sequenceChallenge => 'أكمل التسلسل',
    PuzzleType.pictureLogic => 'منطق الصور',
    PuzzleType.connectPairs => 'توصيل العلاقات',
  };

  String get icon => switch (this) {
    PuzzleType.pictureWord => '🖼️',
    PuzzleType.letterGrid => '🔤',
    PuzzleType.proverb => '📜',
    PuzzleType.crossword => '🧩',
    PuzzleType.treasure => '🗝️',
    PuzzleType.password => '🔐',
    PuzzleType.numberPattern => '🔢',
    PuzzleType.mathChallenge => '➗',
    PuzzleType.memoryMatch => '🧠',
    PuzzleType.visualPattern => '🔷',
    PuzzleType.quickChoice => '⚡',
    PuzzleType.logicRiddle => '🕵️',
    PuzzleType.mazePath => '🧭',
    PuzzleType.oddOneOut => '👀',
    PuzzleType.sequenceChallenge => '🔁',
    PuzzleType.pictureLogic => '🧩',
    PuzzleType.connectPairs => '🔗',
  };
}

class PuzzleLevel {
  const PuzzleLevel({
    required this.id,
    required this.world,
    required this.number,
    required this.type,
    required this.difficulty,
    required this.title,
    required this.clue,
    required this.emoji,
    required this.letters,
    required this.answer,
    required this.hint,
    this.options = const [],
    this.correctChoice = 0,
    this.memoryCards = const [],
    this.mazeRows = 3,
    this.mazeCols = 3,
    this.mazeBlocked = const [],
    this.mazeStart = 0,
    this.mazeEnd = 8,
  });

  final String id;
  final int world;
  final int number;
  final PuzzleType type;
  final int difficulty;
  final String title;
  final String clue;
  final String emoji;
  final List<String> letters;
  final String answer;
  final String hint;
  final List<String> options;
  final int correctChoice;
  final List<String> memoryCards;
  final int mazeRows;
  final int mazeCols;
  final List<int> mazeBlocked;
  final int mazeStart;
  final int mazeEnd;
}

class WorldInfo {
  const WorldInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.emoji,
    required this.color,
    required this.levelCount,
  });

  final int id;
  final String name;
  final String subtitle;
  final String emoji;
  final Color color;
  final int levelCount;
}
