# A recording as an animated GIF
# @weight 2

cast/gif: the screen as tiles of colour indexes, a tile a cell, and the
cells that changed written as a frame.

## colours

### a colour is numbered when it is first met, and has that number after

```x
(import cast/gif cast-gif-index!)
(def table (list () 0))
(list (cast-gif-index! table (list 0 0 0)) (cast-gif-index! table (list 229 229 229))
      (cast-gif-index! table (list 0 0 0)) (List ref 1 table))
```
---
    (0 1 0 2)

### a colour met when 256 are numbered is the nearest of them

The table is the greys, 0 to 255.  A red of 200 with nothing else is
(200 - v)^2 + 2 v^2 from the grey v, which is least at 66.7: 26667 for
67 against 26668 for 66.  A grey that is numbered is itself.

```x
(import cast/gif cast-gif-index!)
(def table (list () 0))
((fn (self v) (when (< v 256) (do (cast-gif-index! table (list v v v)) (self (+ v 1))))) 0)
(list (List ref 1 table) (cast-gif-index! table (list 200 0 0)) (cast-gif-index! table (list 7 7 7))
      (List ref 1 table))
```
---
    (256 67 7 256)

### a blend is a part of the way from one colour to another

A quarter and three quarters of the way from black to the terminal's
foreground, and six tenths of the way from white to black.

```x
(import cast/gif cast-gif-blend)
(list (cast-gif-blend (list 0 0 0) (list 229 229 229) 1 4)
      (cast-gif-blend (list 0 0 0) (list 229 229 229) 3 4)
      (cast-gif-blend (list 255 255 255) (list 0 0 0) 6 10))
```
---
    ((57 57 57) (171 171 171) (102 102 102))

## looks

### a look's levels are indexes from the background's to the foreground's

The plain style is the terminal's foreground on its background, five
levels.  Red on the same background shares the background's index and
takes four more.  Reversed, the plain style's levels run the other way,
and number nothing new.

```x
(import cast/gif cast-gif-look)
(def table (list () 0))
(def plain (first (cast-gif-look table "0")))
(def red (first (cast-gif-look table "0;31")))
(def back (first (cast-gif-look table "0;7")))
(list plain red back (List ref 1 table))
```
---
    (#(0 1 2 3 4) #(0 5 6 7 8) #(4 3 2 1 0) 9)

### underscore, strikethrough and hidden are the look's, not its colours'

```x
(import cast/gif cast-gif-look)
(def table (list () 0))
(List map
  (fn (_ p) ((fn (_ look) (list (List ref 1 look) (List ref 2 look) (List ref 3 look))) (cast-gif-look table p)))
  (list "0" "0;4" "0;9" "0;8"))
```
---
    ((#f #f #f) (#t #f #f) (#f #t #f) (#f #f #t))

## tiles

### a cell is Roboto Mono's advance by its ascent and descent, at 15 pixels an em

An em is 2048 units.  The advance is 1229, 9.0015 pixels, kept as 9
and no part.  The ascent is 1900, 13.92 pixels, and the descent 500,
3.66: rounded up, 14 and 4, so a cell is 18 high with its baseline 14
down.  The capitals are 1456 high, 10 whole pixels.

```x
(import gfx/face)
(import cast/gif cast-gif-cell)
(cast-gif-cell (Face shipped "RobotoMono-Regular"))
```
---
    (9 18 14 10)

### a blank's tile is the background; a character's has its ink

The tile of a blank is 162 pixels of the look's first level, and a
hidden character's is the same.  The tile of "l" has pixels of the last
level, where its stem is.

```x
(import gfx/face)
(import x/core/doors str->ptr ptr-ref)
(import cast/gif cast-gif-cell cast-gif-look cast-gif-pixels)
(def face (Face shipped "RobotoMono-Regular"))
(def cell (cast-gif-cell face))
(def table (list () 0))
(def count
  (fn (_ pixels index)
    ((fn (self i n) (if (< i 162) (self (+ i 1) (if (= (ptr-ref (str->ptr pixels) i 1) index) (+ n 1) n)) n)) 0 0)))
(list (count (cast-gif-pixels face cell (cast-gif-look table "0") " " 0) 0)
      (count (cast-gif-pixels face cell (cast-gif-look table "0;8") "l" 0) 0)
      (< 0 (count (cast-gif-pixels face cell (cast-gif-look table "0") "l" 0) 4)))
```
---
    (162 162 #t)

### an underscore is the row below the baseline; a strikethrough is half the capitals' height above it

The baseline is 14 rows down, so the underscore is row 15, and the
strikethrough row 14 - 5.  Each is 9 pixels of the last level, and a
blank has no others.

```x
(import gfx/face)
(import x/core/doors str->ptr ptr-ref)
(import cast/gif cast-gif-cell cast-gif-look cast-gif-pixels)
(def face (Face shipped "RobotoMono-Regular"))
(def cell (cast-gif-cell face))
(def table (list () 0))
(def rows
  (fn (_ pixels)
    ((fn (self y acc)
       (if (< y 18)
         (self (+ y 1)
           (if (= (ptr-ref (str->ptr pixels) (* y 9) 1) 4)
             (if (= (ptr-ref (str->ptr pixels) (+ 8 (* y 9)) 1) 4) (pair y acc) acc) acc))
         (List reverse acc)))
     0 ())))
(list (rows (cast-gif-pixels face cell (cast-gif-look table "0;4") " " 0))
      (rows (cast-gif-pixels face cell (cast-gif-look table "0;9") " " 0)))
```
---
    ((15) (9))

## frames

### the header is the screen with a cell around it, and loops for ever

4 columns by 2 rows of cells 9 by 18: 6 x 9 across, 54, and 2 x 18
and 2 x 9 down, 54.  The header is GIF89a, the two sizes low byte
first, no global table, and the 19 bytes of the loop block: 32 bytes.

```x
(import x/codec/bytes)
(import cast/gif cast-gif-sink)
(def sink (cast-gif-sink))
(def head ((first sink) 4 2))
(list (List ref 2 head) (Bytes hex (list (first head) (List ref 1 head) 10)))
```
---
    (32 "47494638396136003600")

### frames under two hundredths of a second apart are one, written when the next comes

The frames at 0 and 10 ms are one picture.  The frame at 500 ms writes
it: the whole picture, 54 by 54 at 0 0, with a delay of 50 hundredths,
0x32, left in place (the 04 after the block's size), and a table of its
own.  The table is the plain style's five levels and the cursor's four
more, nine, so it is written as sixteen: 0x80 and 3.

The end, at 1000 ms, writes what the frame at 500 ms changed: the
cursor left the first cell for the third, so cells 0 to 2 of row 0, 27
by 18 at 9 9.  Its delay is the 50 hundredths left and the 200 the last
frame is held, 250, 0xfa.  The last byte is the trailer.

```x
(import x/codec/bytes)
(import cast/gif cast-gif-sink)
(def sink (cast-gif-sink))
((first sink) 4 2)
(def frame (List ref 1 sink))
(def a (frame 0 (pair 0 0) (list (pair 0 (list (pair "0" "hi")))) ()))
(def b (frame 10 (pair 0 0) (list (pair 0 (list (pair "0" "hi!")))) ()))
(def c (frame 500 (pair 0 2) () ()))
(def d ((List ref 2 sink) 1000))
(def start (fn (_ r) (Bytes hex (list (first r) (List ref 1 r) 18))))
(list a b (start c) (start d)
  (Bytes hex (list (first d) (+ (List ref 1 d) (- (List ref 2 d) 1)) 1)))
```
---
    ("" "" "21f90404320000002c000000003600360083" "21f90404fa0000002c090009001b00120083" "3b")

### the picture decoded: the cursor's cell, the text's ink, and the cell around the screen

The first frame of the case above, decoded.  The pixel at 0 0 is the
background, in the cell around the screen.  The cursor is on the first
cell, whose top left pixel is at 9 9: six tenths of the foreground,
137.  The second cell, "i", has pixels of the foreground, 229.

```x
(import x/codec/bytes)
(import x/codec/gif)
(import x/core/doors str->ptr ptr-ref)
(import cast/gif cast-gif-sink)
(def sink (cast-gif-sink))
(def head ((first sink) 4 2))
((List ref 1 sink) 0 (pair 0 0) (list (pair 0 (list (pair "0" "hi")))) ())
(def all (Bytes join head ((List ref 2 sink) 1000)))
(def image (Gif decode (first all) (List ref 1 all) (List ref 2 all)))
(def rgba (List ref 2 image))
(def at (fn (_ x y k) (ptr-ref (str->ptr rgba) (+ k (* 4 (+ x (* y 54)))) 1)))
(def inked
  ((fn (self i n)
     (if (< i 162) (self (+ i 1) (if (= (at (+ 18 (% i 9)) (+ 9 (/ i 9)) 0) 229) (+ n 1) n)) n))
   0 0))
(list (first image) (List ref 1 image)
  (list (at 0 0 0) (at 0 0 3)) (list (at 9 9 0) (at 9 9 1) (at 9 9 2) (at 9 9 3)) (< 0 inked))
```
---
    (54 54 (0 255) (137 137 137 255) #t)

### a row and a cursor past the size the recording began at are not drawn

The frame at 500 ms writes the blank picture, then changes row 5 of a
screen of 2 and puts the cursor there.  Nothing of the picture changed,
so the end writes the least a frame can be, the first cell: 9 by 18 at
9 9.

```x
(import x/codec/bytes)
(import cast/gif cast-gif-sink)
(def sink (cast-gif-sink))
((first sink) 4 2)
((List ref 1 sink) 500 (pair 5 9) (list (pair 5 (list (pair "0" "below")))) ())
(def d ((List ref 2 sink) 1000))
(Bytes hex (list (first d) (List ref 1 d) 18))
```
---
    "21f90404fa0000002c090009000900120083"
