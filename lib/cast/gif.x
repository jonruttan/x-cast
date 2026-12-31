; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/gif.x -- a recording as an animated GIF
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A GIF plays where neither a script nor an SVG's animation does: a chat
; message, a slide, a mail.  It is pixels, so the text is drawn here, in
; Roboto Mono, the face x-lib-gfx ships, with its edges anti-aliased.
;
; The screen is a grid of tiles.  A tile is one cell's pixels, each a
; colour's index: a character in a style, drawn the first time it is met
; and kept.  A frame of the render changes cells; a cell whose tile is
; another is copied onto the picture, and the frame written is the
; rectangle that holds the cells that changed, left on the screen for
; the next (x/codec/gif).  The cursor is its cell drawn in a style of
; its own.
;
; A pixel's share of ink is rounded to one of %STEPS parts of the way
; from the background to the foreground, so a pair of colours takes
; %STEPS - 1 colours between them.  The colours are numbered as they are
; met, to the 256 a GIF has; one met after that is drawn as the nearest
; of them.  The table is not known until the end, so each frame carries
; the table so far as its own.
;
; A frame's delay is in hundredths of a second.  Browsers show a delay
; under two hundredths as ten, so frames closer than that are one.
;
; The picture keeps the size the recording began at.  One face is drawn:
; bold and italics look as plain text does, and a character Roboto Mono
; has not is its missing-glyph box.
(module cast/gif)

(import x/codec/bytes)
(import x/codec/gif)
(import x/core/doors str->ptr int->ptr ptr->int ptr-ref ptr-set! ptr-call obj-same?
  str-make str-byte-len str-byte-sub ffi-dlopen ffi-dlsym)
(import vt/width char-width)
(import gfx/face)
(import cast/frames cast-style)
(import cast/look cast-fg cast-bg cast-hold cast-paint cast-rgb)

; Pixels an em.  Roboto Mono's advance is 1229 of an em's 2048 units,
; which at 15 is 9.0015 pixels: a cell is a whole number of them.
(def %EM 15)

; The parts a pixel's share of ink is rounded to.
(def %STEPS 4)

; The least delay a browser shows as it is, in hundredths of a second.
(def %LEAST 2)

(def %c-memcpy ()) (def %c-memset ())
(def %resolve!
  (fn (_)
    (def lib (ffi-dlopen () 1))
    (set! %c-memcpy (ffi-dlsym lib "memcpy"))
    (set! %c-memset (ffi-dlsym lib "memset"))))

(def %byte (fn (_ s i) (ptr-ref (str->ptr s) i 1)))
(def %addr (fn (_ s i) (int->ptr (+ (ptr->int (str->ptr s)) i))))
(def %on? (fn (_ flags bit) (= bit (& flags bit))))

; V of 1/256 parts as whole ones, rounded up.
(def %up (fn (_ v) (/ (+ v 255) 256)))

; --- colours ----------------------------------------------------------------

; A table is (ENTRIES COUNT), ENTRIES pairs of a colour (R G B) and its
; index, the newest first.

(def %rgb=?
  (fn (_ a b)
    (if (= (first a) (first b)) (if (= (List ref 1 a) (List ref 1 b)) (= (List ref 2 a) (List ref 2 b)) #f) #f)))

(def %far
  (fn (_ a b)
    (def d (fn (_ k) ((fn (_ v) (* v v)) (- (List ref k a) (List ref k b)))))
    (+ (d 0) (+ (d 1) (d 2)))))

; The index of the colour RGB in TABLE: the next one when it is new and
; there is one left, else that of the nearest colour.
(def cast-gif-index!
  (fn (_ table rgb)
    (def hit (List find (fn (_ e) (%rgb=? (first e) rgb)) (first table)))
    (match
      ((not (null? hit)) (rest hit))
      ((< (List ref 1 table) 256)
        ((fn (_ n)
           (%set-first! table (pair (pair rgb n) (first table)))
           (%set-first! (rest table) (+ n 1))
           n)
         (List ref 1 table)))
      (#t
        (rest
          (List fold
            (fn (_ best e) (if (< (%far (first e) rgb) (%far (first best) rgb)) e best))
            (first (first table)) (rest (first table))))))))

; A / B of the way from the colour FROM to the colour TO.
(def cast-gif-blend
  (fn (_ from to a b)
    (List map (fn (_ k) (/ (+ (* (List ref k from) (- b a)) (* (List ref k to) a)) b)) (list 0 1 2))))

; --- looks ------------------------------------------------------------------

; A look is how a style's cells are drawn: (LEVELS UNDER STRIKE HIDDEN
; ASCII OTHERS).  LEVELS is a vector of %STEPS + 1 indexes, from the
; background's to the foreground's.  ASCII is its tiles by a
; character's code, OTHERS a cell of ((TEXT . HALF) . TILE).

(def %look
  (fn (_ table fg bg under strike hidden)
    (def levels (Vector make (+ %STEPS 1) 0))
    ((fn (self k)
       (when (< k (+ %STEPS 1))
         (do (Vector set! k (cast-gif-index! table (cast-gif-blend bg fg k %STEPS)) levels)
             (self (+ k 1)))))
     0)
    (list levels under strike hidden (Vector make 128 ()) (list ()))))

; The look of the style with the SGR parameters PARAMS.  Reverse swaps
; the two colours; dim text is six tenths of the way to its colour.
(def cast-gif-look
  (fn (_ table params)
    (def s (cast-style params))
    (def flags (first s))
    (def of (fn (_ c own) (cast-rgb ((fn (_ p) (if (null? p) own p)) (cast-paint c)))))
    (def fg (of (List ref 1 s) (cast-fg)))
    (def bg (of (List ref 2 s) (cast-bg)))
    (def back (if (%on? flags 32) fg bg))
    (def ink (if (%on? flags 32) bg fg))
    (%look table (if (%on? flags 2) (cast-gif-blend back ink 6 10) ink) back
      (%on? flags 8) (%on? flags 128) (%on? flags 64))))

; The cursor's look: the terminal's background on six tenths of its
; foreground, as the animated SVG draws it.
(def %cursor-look
  (fn (_ table)
    (%look table (cast-rgb (cast-bg)) (cast-gif-blend (cast-rgb (cast-bg)) (cast-rgb (cast-fg)) 6 10) #f #f #f)))

; The look of PARAMS, from LOOKS, a cell of those met, or made.
(def %look!
  (fn (_ table looks params)
    (def hit (List find (fn (_ e) (str=? (first e) params)) (first looks)))
    (if (null? hit)
      ((fn (_ look) (%set-first! looks (pair (pair params look) (first looks))) look)
       (cast-gif-look table params))
      (rest hit))))

; --- tiles ------------------------------------------------------------------

; The cell's measures from FACE: (WIDTH HEIGHT BASELINE CAP), in pixels.
; The width is the advance of a character, the height the ascent and
; the descent, each rounded up.
(def cast-gif-cell
  (fn (_ face)
    (%resolve!)
    (def m (Face metrics face %EM))
    (list (%up (Face width face "M" %EM)) (+ (%up (first m)) (%up (List ref 1 m))) (%up (first m))
      (/ (List ref 3 m) 256))))

; The row Y of the tile PIXELS, WIDTH wide, filled with INDEX.
(def %rule!
  (fn (_ pixels width height y index)
    (when (if (< -1 y) (< y height) #f) (ptr-call %c-memset (%addr pixels (* y width)) index width))))

; A tile's pixels: TEXT, one character, in LOOK, its left half when HALF
; is 0 and its right when 1, a character two cells wide having both.
(def cast-gif-pixels
  (fn (_ face cell look text half)
    (def cw (first cell))
    (def ch (List ref 1 cell))
    (def base (List ref 2 cell))
    (def levels (first look))
    (def pixels (str-make (+ 1 (* cw ch))))
    (ptr-call %c-memset (str->ptr pixels) (Vector ref 0 levels) (* cw ch))
    (unless (if (List ref 3 look) #t (str=? text " "))
      ((fn (_ m)
         (def mw (first (first m)))
         (def mh (List ref 1 (first m)))
         (def ink (List ref 2 (first m)))
         (def dx (+ (List ref 1 m) (* half cw)))
         (def dy (- (List ref 2 m) base))
         ((fn (rows y)
            (when (< y ch)
              (do
                (when (if (< -1 (+ y dy)) (< (+ y dy) mh) #f)
                  ((fn (across x)
                     (when (< x cw)
                       (do
                         (when (< (+ x dx) mw)
                           ((fn (_ k)
                              (when (< 0 k) (ptr-set! (str->ptr pixels) (+ (* y cw) x) (Vector ref k levels) 1)))
                            (/ (+ (* %STEPS (%byte ink (+ 3 (* 4 (+ (* (+ y dy) mw) (+ x dx)))))) 127) 255)))
                         (across (+ x 1)))))
                   0))
                (rows (+ y 1)))))
          0))
       (Face mask face text %EM)))
    (when (List ref 1 look) (%rule! pixels cw ch (+ base 1) (Vector ref %STEPS levels)))
    (when (List ref 2 look) (%rule! pixels cw ch (- base (/ (List ref 3 cell) 2)) (Vector ref %STEPS levels)))
    pixels))

; A tile is a vector: its pixels, the tile its cell has under the
; cursor, once that is asked for, its text and its half.
(def %tile-of
  (fn (_ face cell look text half)
    ((fn (_ t)
       (Vector set! 0 (cast-gif-pixels face cell look text half) t)
       (Vector set! 2 text t)
       (Vector set! 3 half t)
       t)
     (Vector make 4 ()))))

; The tile of TEXT's half HALF in LOOK, kept there.
(def %tile!
  (fn (_ face cell look text half)
    (def ascii (if (= half 0) (if (= (str-byte-len text) 1) (< (%byte text 0) 128) #f) #f))
    (def others (List ref 5 look))
    (def hit
      (if ascii (Vector ref (%byte text 0) (List ref 4 look))
        ((fn (_ e) (if (null? e) () (rest e)))
         (List find (fn (_ e) (if (= (rest (first e)) half) (str=? (first (first e)) text) #f)) (first others)))))
    (if (null? hit)
      ((fn (_ t)
         (if ascii (Vector set! (%byte text 0) t (List ref 4 look))
           (%set-first! others (pair (pair (pair text half) t) (first others))))
         t)
       (%tile-of face cell look text half))
      hit)))

; --- text -------------------------------------------------------------------

; The character of TEXT, which is UTF-8, at byte I: (BYTES . CODE).
(def %char
  (fn (_ text i)
    (def b (%byte text i))
    (def more (fn (_ k) (& (%byte text (+ i k)) 63)))
    (def left (- (str-byte-len text) i))
    (match
      ((< b 128) (pair 1 b))
      ((if (< b 224) (< 1 left) #f) (pair 2 (+ (* (& b 31) 64) (more 1))))
      ((if (< b 240) (< 2 left) #f) (pair 3 (+ (* (& b 15) 4096) (+ (* (more 1) 64) (more 2)))))
      ((< 3 left) (pair 4 (+ (* (& b 7) 262144) (+ (* (more 1) 4096) (+ (* (more 2) 64) (more 3))))))
      (#t (pair 1 b)))))

; --- the picture ------------------------------------------------------------

; The state's places.
(def %COLS 0) (def %ROWS 1) (def %WIDE 2) (def %HIGH 3) (def %PICTURE 4) (def %PART 5)
(def %GRID 6) (def %CURSOR 7) (def %WHOLE 8) (def %SINCE 9)
(def %TOP 10) (def %BOTTOM 11) (def %LEFT 12) (def %RIGHT 13)

; A sink for cast-render that writes an animated GIF: HEAD, FRAME and
; TAIL each answer a region (BUF START LENGTH) of its bytes, or "".
;
; The picture is the screen with a cell's width around it.  A frame of
; the render is held until one two hundredths of a second or more after
; it comes, the frames between changing the same picture; it is then
; written with the time to that one as its delay.
(def cast-gif-sink
  (fn (_)
    (def face (Face shipped "RobotoMono-Regular"))
    (def cell (cast-gif-cell face))
    (def cw (first cell))
    (def ch (List ref 1 cell))
    (def table (list () 0))
    (def looks (list ()))
    (def plain (%look! table looks "0"))
    (def over (%cursor-look table))
    (def blank (%tile! face cell plain " " 0))
    (def s (Vector make 14 ()))
    (def at (fn (_ k) (Vector ref k s)))
    (def put! (fn (_ k v) (Vector set! k v s)))
    ; The tile TILE copied onto the picture at ROW and COL.
    (def draw!
      (fn (_ row col tile)
        (def left (* cw (+ col 1)))
        (def top (+ cw (* ch row)))
        ((fn (self y)
           (when (< y ch)
             (do (ptr-call %c-memcpy (%addr (at %PICTURE) (+ (* (+ top y) (at %WIDE)) left))
                   (%addr (Vector ref 0 tile) (* y cw)) cw)
                 (self (+ y 1)))))
         0)))
    ; The cell at ROW and COL is to be in the frame owed.
    (def mark!
      (fn (_ row col)
        (when (if (null? (at %TOP)) #t (< row (at %TOP))) (put! %TOP row))
        (when (if (null? (at %BOTTOM)) #t (< (at %BOTTOM) row)) (put! %BOTTOM row))
        (when (if (null? (at %LEFT)) #t (< col (at %LEFT))) (put! %LEFT col))
        (when (if (null? (at %RIGHT)) #t (< (at %RIGHT) col)) (put! %RIGHT col))))
    ; The cell takes TILE, and is drawn and marked when it had another.
    (def cell!
      (fn (_ row col tile)
        (def i (+ (* row (at %COLS)) col))
        (unless (obj-same? (Vector ref i (at %GRID)) tile)
          (do (Vector set! i tile (at %GRID)) (draw! row col tile) (mark! row col)))))
    ; TEXT in LOOK from COL of ROW on: the column after it.  A character
    ; with no width takes no cell.
    (def run!
      (fn (_ row col look text)
        (def n (str-byte-len text))
        ((fn (self i col)
           (if (< i n)
             ((fn (_ c)
                (def wide (if (< (rest c) 128) 1 (char-width (rest c))))
                (def one (if (= wide 0) "" (str-byte-sub text i (first c))))
                (when (if (< 0 wide) (< col (at %COLS)) #f) (cell! row col (%tile! face cell look one 0)))
                (when (if (= wide 2) (< (+ col 1) (at %COLS)) #f) (cell! row (+ col 1) (%tile! face cell look one 1)))
                (self (+ i (first c)) (+ col wide)))
              (%char text i))
             col))
         0 col)))
    ; ROW takes RUNS, each (PARAMS . TEXT); the cells past them are blank.
    (def row!
      (fn (_ row runs)
        ((fn (self col) (when (< col (at %COLS)) (do (cell! row col blank) (self (+ col 1)))))
         (List fold (fn (_ col r) (run! row col (%look! table looks (first r)) (rest r))) 0 runs))))
    ; The cursor's cell drawn with it, or without.
    (def cursor!
      (fn (_ cursor shown)
        (when (if (null? cursor) #f (if (< (first cursor) (at %ROWS)) (< (rest cursor) (at %COLS)) #f))
          ((fn (_ tile)
             (when (if shown (null? (Vector ref 1 tile)) #f)
               (Vector set! 1 (%tile-of face cell over (Vector ref 2 tile) (Vector ref 3 tile)) tile))
             (draw! (first cursor) (rest cursor) (if shown (Vector ref 1 tile) tile)))
           (Vector ref (+ (* (first cursor) (at %COLS)) (rest cursor)) (at %GRID))))))
    (def same?
      (fn (_ a b)
        (match ((null? a) (null? b)) ((null? b) #f) (#t (if (= (first a) (first b)) (= (rest a) (rest b)) #f)))))
    ; The frame owed, with DELAY hundredths of a second: the whole
    ; picture the first time, then the cells marked.
    (def owed
      (fn (_ delay)
        (def whole (at %WHOLE))
        (def none (null? (at %TOP)))
        (def left (if whole 0 (* cw (+ 1 (if none 0 (at %LEFT))))))
        (def top (if whole 0 (+ cw (* ch (if none 0 (at %TOP))))))
        (def wide (if whole (at %WIDE) (* cw (if none 1 (+ 1 (- (at %RIGHT) (at %LEFT)))))))
        (def high (if whole (at %HIGH) (* ch (if none 1 (+ 1 (- (at %BOTTOM) (at %TOP)))))))
        (unless whole
          ((fn (self y)
             (when (< y high)
               (do (ptr-call %c-memcpy (%addr (at %PART) (* y wide))
                     (%addr (at %PICTURE) (+ (* (+ top y) (at %WIDE)) left)) wide)
                   (self (+ y 1)))))
           0))
        (put! %WHOLE #f)
        (put! %TOP ()) (put! %BOTTOM ()) (put! %LEFT ()) (put! %RIGHT ())
        (Gif frame (list (if whole (at %PICTURE) (at %PART)) 0 (* wide high)) wide high left top
          (if (< delay 65535) delay 65535)
          (List map (fn (_ e) (first e)) (List reverse (first table))) ())))
    (list
      (fn (_ cols rows)
        (def wide (* cw (+ cols 2)))
        (def high (+ (* ch rows) (* 2 cw)))
        (put! %COLS cols) (put! %ROWS rows) (put! %WIDE wide) (put! %HIGH high)
        (put! %PICTURE (str-make (+ 1 (* wide high))))
        (put! %PART (str-make (+ 1 (* wide high))))
        (ptr-call %c-memset (str->ptr (at %PICTURE)) (Vector ref 0 (first plain)) (* wide high))
        (put! %GRID (Vector make (* cols rows) blank))
        (put! %WHOLE #t)
        (put! %SINCE 0)
        (Gif header wide high () 0))
      (fn (_ millis cursor rows resized)
        (def now (/ (+ millis 5) 10))
        (def out
          (if (< (- now (at %SINCE)) %LEAST) ""
            ((fn (_ frame) (put! %SINCE now) frame) (owed (- now (at %SINCE))))))
        (def moved (not (same? cursor (at %CURSOR))))
        (cursor! (at %CURSOR) #f)
        (when (if moved (not (null? (at %CURSOR))) #f)
          (when (if (< (first (at %CURSOR)) (at %ROWS)) (< (rest (at %CURSOR)) (at %COLS)) #f)
            (mark! (first (at %CURSOR)) (rest (at %CURSOR)))))
        (List for-each (fn (_ r) (when (< (first r) (at %ROWS)) (row! (first r) (rest r)))) rows)
        (cursor! cursor #t)
        (when (if moved (not (null? cursor)) #f)
          (when (if (< (first cursor) (at %ROWS)) (< (rest cursor) (at %COLS)) #f)
            (mark! (first cursor) (rest cursor))))
        (put! %CURSOR cursor)
        out)
      (fn (_ millis)
        (Bytes join (owed (+ (- (/ (+ millis 5) 10) (at %SINCE)) (/ cast-hold 10))) (Gif trailer))))))

(provide cast/gif cast-gif-sink cast-gif-index! cast-gif-blend cast-gif-look cast-gif-cell cast-gif-pixels)
