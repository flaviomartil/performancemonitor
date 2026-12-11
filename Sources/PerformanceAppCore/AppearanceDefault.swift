/// Which appearance a user starts in when they have never picked one.
///
/// The dashboard look is designed dark-first, so a fresh install starts in Dark.
/// Someone who already uses the app and never touched the setting has been
/// seeing the System appearance; switching them on upgrade would change an app
/// they did not ask to have changed.
public enum AppearanceDefault {
    public static func startsDark(hasStoredChoice: Bool, isExistingUser: Bool) -> Bool {
        !hasStoredChoice && !isExistingUser
    }
}
