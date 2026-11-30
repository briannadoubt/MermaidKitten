public protocol Drawable {
    func draw() -> String
}

public class Canvas {
    fileprivate var count: Int = 0
    private static var total: Int = 0
    public init() {}
}

public enum Paint {
    case red, green
    case custom(Int)
}
