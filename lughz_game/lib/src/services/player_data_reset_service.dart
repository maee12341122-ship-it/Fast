/// Retired compatibility shim. Player progress must never be cleared on launch.
///
/// This class remains only so an older call site cannot fail to compile.
/// Calling resetOnce now reports success without touching local preferences,
/// allowing any legacy startup flow to continue normal cloud synchronization.
class PlayerDataResetService {
  PlayerDataResetService._();

  static void resetForTesting() {}

  @Deprecated('Player data reset is disabled to preserve player progress.')
  static Future<bool> resetOnce() async => true;
}
