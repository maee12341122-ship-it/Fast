/// Retired compatibility shim. Player progress must never be cleared on launch.
///
/// This class remains only so an older call site cannot fail to compile; its
/// methods are deliberately non-destructive and no longer modify preferences.
class PlayerDataResetService {
  PlayerDataResetService._();

  static void resetForTesting() {}

  @Deprecated('Player data reset is disabled to preserve player progress.')
  static Future<bool> resetOnce() async => false;
}
