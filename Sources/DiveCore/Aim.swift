import CoreGraphics

/// Whose pointer it is. Sthyra moves the pointer to click, and then the place no longer shows what the owner means.
public enum Aim {
    /// The owner's own pointer, or nil when it still lies where Sthyra left it.
    public static func owners(_ pointer: CGPoint, left: CGPoint?) -> CGPoint? {
        guard let left else { return pointer }
        return hypot(pointer.x - left.x, pointer.y - left.y) < 3 ? nil : pointer
    }
}
