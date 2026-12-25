import Foundation

/// Decides whether keys may go out now, from which app macOS says has the keyboard.
public enum KeyOwner {
    /// With other requests running, the wanted app must have the keyboard for certain.
    /// Alone, only another ordinary app in the way stops the keys. An unknown answer, or a system panel
    /// such as a save dialog, counts as the front app, as macOS does not name an owner for every app.
    /// `steady`: the wanted app has been in front for a while. Then that rule holds with other requests running too, since only the one
    /// that has the hands brings apps to the front. Without it, keys for an app macOS names no owner for would never go out.
    public static func ready(owner: Int32?, wanted: Int32, ownerIsApp: Bool, alone: Bool, steady: Bool = false) -> Bool {
        if owner == wanted { return true }
        return (alone || steady) && (owner == nil || !ownerIsApp)
    }
}
