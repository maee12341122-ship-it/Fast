/// Retired compatibility shim. Player progress must never be cleared on launch.
///
/// This class remains only so an older call site cannot fail to compile.
/// Calling resetOnce reports that no reset was performed and never touches
/// local preferences, protecting player progress from accidental deletion.
class PlayerDataResetService {
  PlayerDataResetService._();

  static void resetForTesting() {}

  @Deprecated('Player data reset is disabled to preserve player progress.')
  static Future<bool> resetOnce() async => false;
}
