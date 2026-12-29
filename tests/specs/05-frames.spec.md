# A frame file's lines
# @weight 1

cast/frames: styles from their SGR parameters, rows from what a render
writes, and the lines of a frame file.

## styles

### one of the sixteen named colours is its number, any other xterm's colour for it

196 is the cube's brightest red, 231 its white, 232 and 255 the ends of
the greys.

```x
(import cast/frames cast-colour)
(List map (fn (_ n) (cast-colour n)) (list 9 16 196 208 231 232 255))
```
---
    (9 "#000000" "#ff0000" "#ff8700" "#ffffff" "#080808" "#eeeeee")

### SGR parameters are flags, a foreground and a background

Bold is 1 and underscore 8; reverse is 32; a bright colour is 8 to 15.

```x
(import cast/frames cast-style)
(List map (fn (_ p) (cast-style p)) (list "0" "0;1;4;31" "0;7;92;104" "0;38;5;208;48;2;1;2;3" "0;3;38;5;4"))
```
---
    ((0 () ()) (9 1 ()) (32 10 12) (0 "#ff8700" "#010203") (4 4 ()))

### a style is numbered as it is met, the plain one 0

```x
(import cast/frames cast-styles cast-style-number!)
(def styles (cast-styles))
(List map (fn (_ p) (cast-style-number! styles p)) (list "0;1" "0" "0;32" "0;1" "0;32"))
```
---
    (1 0 2 1 2)

## rows

### a render's rows are read as runs of a style and a text

The blank cells a row ends in are left out when their style is the
plain one, and kept when it is not; a row of blanks has no runs.

```x
(import cast/frames cast-frames-resolve! cast-styles cast-rows cast-frame)
(cast-frames-resolve!)
(cast-frame (cast-styles) 1500 (pair 1 4)
  (cast-rows "\x1b[2;1H\x1b[0m$ \x1b[0;1mls\x1b[0m      \x1b[3;1H\x1b[0m        \x1b[5;1H\x1b[0mab\x1b[0;44m  ")
  ())
```
---
    "[1500, 4, 1, [[1, [0, \"$ \", 1, \"ls\"]], [2, []], [4, [0, \"ab\", 2, \"  \"]]]]"

### a move inside a row is passed over

The render steps over a cell with a move to a column past the first.

```x
(import cast/frames cast-frames-resolve! cast-styles cast-rows cast-frame)
(cast-frames-resolve!)
(cast-frame (cast-styles) 0 () (cast-rows "\x1b[1;1H\x1b[0ma\x1b[1;4Hb  ") ())
```
---
    "[0, -1, -1, [[0, [0, \"a\", 0, \"b\"]]]]"

## the file

### a frame carries a new size after its rows

```x
(import cast/frames cast-styles cast-frame)
(cast-frame (cast-styles) 20 (pair 0 0) () (pair 90 30))
```
---
    "[20, 0, 0, [], 90, 30]"

### a "<" is written as its escape

```x
(import cast/frames cast-frames-resolve! cast-styles cast-rows cast-frame)
(cast-frames-resolve!)
(cast-frame (cast-styles) 0 () (cast-rows "\x1b[1;1H\x1b[0m</script>") ())
```
---
    "[0, -1, -1, [[0, [0, \"\\u003c/script>\"]]]]"

### the file starts with the size and ends with the styles and the length

```x
(import cast/frames cast-styles cast-style-number! cast-frames-head cast-frames-tail)
(def styles (cast-styles))
(cast-style-number! styles "0;1;31")
(list (cast-frames-head 80 24) (cast-frames-tail styles 1500))
```
---
    ("{\"version\": 1, \"cols\": 80, \"rows\": 24, \"frames\": [\n" "\n], \"styles\": [[0, null, null], [1, 1, null]], \"duration\": 1500}\n")
