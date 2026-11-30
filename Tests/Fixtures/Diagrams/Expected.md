---
title: MermaidKitten fixture
---
classDiagram
    class Drawable {
        <<protocol>>
        ~draw() String
    }
    class Canvas {
        -count Int
        -total Int$
        +init()
    }
    class Paint {
        <<enum>>
        red
        green
        custom(Int)
    }
    note for Paint "The #34;paint#34; choices.<br>Literal #60;mixed#62; #38; #35;34;."
    class Finish {
        <<enum>>
        matte
    }
    note for Finish "A second, block-documented enum.<br>Both kinds should be accepted."
    class Shade {
        <<enum>>
        light
    }
    class Focusable {
        <<protocol>>
    }
    class VectorDrawable {
        <<protocol>>
    }
    VectorDrawable --|> Drawable
    class Board {
    }
    Board --|> Canvas
    Board ..|> Focusable
    Board ..|> Drawable : conforms
