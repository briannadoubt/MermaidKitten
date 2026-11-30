public protocol Drawable {
    func draw() -> String
}

public class Canvas {
    fileprivate var count: Int = 0
    private static var total: Int = 0
    public init() {}
}

/// The "paint" choices.
/// Literal <mixed> & #34;.
public enum Paint {
    case red, green
    case custom(Int)
}

/**
 * A second, block-documented enum.
 * Both kinds should be accepted.
 */
public enum Finish {
    case matte
}

// An ordinary comment is not documentation.
public enum Shade {
    case light
}
