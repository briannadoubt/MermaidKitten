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
    class Board {
    }
    Board --|> Canvas
    Board ..|> Drawable : conforms
