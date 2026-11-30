public protocol Focusable {}
public protocol VectorDrawable: Drawable {}

public class Board: Canvas, Focusable {}

extension Board: Drawable {
    public func draw() -> String { "board" }
}
