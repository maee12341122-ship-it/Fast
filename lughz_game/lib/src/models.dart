import 'package:flutter/material.dart';

enum PuzzleType {
  pictureWord,
  letterGrid,
  proverb,
  crossword,
  treasure,
  password,
}

extension PuzzleTypeLabel on PuzzleType {
  String get label => switch (this) {
    PuzzleType.pictureWord => 'صورة وكلمة',
    PuzzleType.letterGrid => 'شبكة الحروف',
    PuzzleType.proverb => 'أمثال وحكم',
    PuzzleType.crossword => 'كلمات متقاطعة',
    PuzzleType.treasure => 'مهمة الكنز',
    PuzzleType.password => 'كلمة السر',
  };

  String get icon => switch (this) {
    PuzzleType.pictureWord => '🖼️',
    PuzzleType.letterGrid => '🔤',
    PuzzleType.proverb => '📜',
    PuzzleType.crossword => '🧩',
    PuzzleType.treasure => '🗝️',
    PuzzleType.password => '🔐',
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
