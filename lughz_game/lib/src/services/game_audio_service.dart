import 'package:audioplayers/audioplayers.dart';

/// Small original UI sound effects. Volume is intentionally conservative.
class GameAudioService {
  GameAudioService._();
  static final AudioPlayer _player = AudioPlayer();

  static Future<void> _play(String name) async {
    try {
      await _player.play(AssetSource('audio/$name.wav'), volume: 0.24);
    } catch (_) {
      // Missing/unsupported audio must never interrupt a puzzle interaction.
    }
  }

  static Future<void> tap() => _play('tap');
  static Future<void> select() => _play('select');
  static Future<void> correct() => _play('correct');
  static Future<void> wrong() => _play('wrong');
  static Future<void> success() => _play('success');
  static Future<void> achievement() => _play('achievement');
  static Future<void> notification() => _play('notification');
}
