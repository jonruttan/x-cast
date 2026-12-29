; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/frames.x -- a screen's changes as a frame file's lines
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A frame file is what a page needs to show a recording with no terminal
; of its own: the rows that changed at each moment, as text in runs of
; one style.  It is one JSON object, a frame a line:
;
;   {"version": 1, "cols": 80, "rows": 24, "frames": [
;   [0, 2, 0, [[0, [0, "$ "]]]],
;   [840, 4, 0, [[0, [0, "$ ", 1, "ls"]]]]
;   ], "styles": [[0, null, null], [1, 2, null]], "duration": 840}
;
; A frame is [MILLISECONDS, CURSOR-COLUMN, CURSOR-ROW, ROWS], the cursor
; -1, -1 when it is hidden, and [..., COLS, ROWS] after them when the
; terminal's size changed.  A row is [ROW, RUNS], rows and columns from
; 0, and RUNS is a style's number and a text, over and over; cells past
; the last run are blank.  A style is [FLAGS, FOREGROUND, BACKGROUND]:
; the flags are 1 bold, 2 dim, 4 italics, 8 underscore, 16 blink, 32
; reverse, 64 hidden, 128 strikethrough; a colour is null for the
; terminal's own, 0 to 15 for one of the sixteen named, which are the
; page's to choose, and "#rrggbb" for any other.
;
; The changed rows are read from x-lib-vt's render, which writes them as
; a terminal is sent them: a move to the row, then each run as its SGR
; and its text.
(module cast/frames)

(import x/codec/json)
(import x/core/doors str->ptr int->ptr ptr->int ptr-ref ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)
(import cast/num cast-num cast-int)

(def %c-strcspn ())
(def cast-frames-resolve!
  (fn (_) (set! %c-strcspn (ffi-dlsym (ffi-dlopen () 1) "strcspn"))))

(def %byte (fn (_ text i) (ptr-ref (str->ptr text) i 1)))

; How many bytes of TEXT from byte I on are none of SET's.
(def %span
  (fn (_ text i set)
    (ptr-call %c-strcspn (int->ptr (+ (ptr->int (str->ptr text)) i)) (str->ptr set))))

; --- styles -----------------------------------------------------------------

(def %hex
  (fn (_ n)
    (str-append (str-byte-sub "0123456789abcdef" (/ n 16) 1) (str-byte-sub "0123456789abcdef" (% n 16) 1))))
(def %rgb (fn (_ r g b) (Str8 append "#" (%hex r) (%hex g) (%hex b))))

; Colour N of the 256: itself when it is one of the sixteen named, else
; xterm's colour for it, a 6x6x6 cube of the levels 0, 95, 135, 175, 215
; and 255, then 24 greys from 8 in steps of 10.
(def %level (fn (_ n) (if (= n 0) 0 (+ 55 (* 40 n)))))
(def cast-colour
  (fn (_ n)
    (match
      ((< n 16) n)
      ((< n 232)
        ((fn (_ c) (%rgb (%level (/ c 36)) (%level (% (/ c 6) 6)) (%level (% c 6)))) (- n 16)))
      (#t ((fn (_ v) (%rgb v v v)) (+ 8 (* 10 (- n 232))))))))

; The flag of the SGR parameter N, 1 to 9.
(def %flag
  (fn (_ n)
    (match ((= n 1) 1) ((= n 2) 2) ((= n 3) 4) ((= n 4) 8) ((= n 5) 16)
           ((= n 7) 32) ((= n 8) 64) ((= n 9) 128) (#t 0))))

; The colour after a 38 or a 48, PS the parameters that follow it:
; (COLOUR . REST), REST the parameters past it.
(def %extended
  (fn (_ ps)
    (match
      ((if (< 1 (List length ps)) (= (first ps) 5) #f)
        (pair (cast-colour (List ref 1 ps)) (rest (rest ps))))
      ((if (< 3 (List length ps)) (= (first ps) 2) #f)
        (pair (%rgb (List ref 1 ps) (List ref 2 ps) (List ref 3 ps)) (rest (rest (rest (rest ps))))))
      (#t (pair () ())))))

; A style's SGR parameters, "0;1;38;5;208", as (FLAGS FOREGROUND
; BACKGROUND).
(def cast-style
  (fn (_ params)
    ((fn (self ps flags fg bg)
       (def n (if (null? ps) 0 (first ps)))
       (match
         ((null? ps) (list flags fg bg))
         ((= n 0) (self (rest ps) 0 () ()))
         ((< n 10) (self (rest ps) (| flags (%flag n)) fg bg))
         ((if (< 29 n) (< n 38) #f) (self (rest ps) flags (- n 30) bg))
         ((if (< 39 n) (< n 48) #f) (self (rest ps) flags fg (- n 40)))
         ((if (< 89 n) (< n 98) #f) (self (rest ps) flags (- n 82) bg))
         ((if (< 99 n) (< n 108) #f) (self (rest ps) flags fg (- n 92)))
         ((= n 38) ((fn (_ e) (self (rest e) flags (first e) bg)) (%extended (rest ps))))
         ((= n 48) ((fn (_ e) (self (rest e) flags fg (first e))) (%extended (rest ps))))
         (#t (self (rest ps) flags fg bg))))
     (List map (fn (_ p) ((fn (_ v) (if (null? v) 0 v)) (cast-int p))) (Str8 split ";" params))
     0 () ())))

(def %colour-json
  (fn (_ c)
    (match ((null? c) "null") ((str? c) (Str8 append "\"" c "\"")) (#t (cast-num c)))))

; The styles a frame file has met: (SEEN COUNT), SEEN pairs of a style's
; parameters and its number, the newest first.  The plain style is 0.
(def cast-styles (fn (_) (list (list (pair "0" 0)) 1)))

; The number of the style with PARAMS, which is given the next one when
; it is new.
(def cast-style-number!
  (fn (_ styles params)
    (def hit (List find (fn (_ e) (str=? (first e) params)) (first styles)))
    (if (null? hit)
      ((fn (_ n)
         (%set-first! styles (pair (pair params n) (first styles)))
         (%set-first! (rest styles) (+ n 1))
         n)
       (List ref 1 styles))
      (rest hit))))

; --- rows -------------------------------------------------------------------

; TEXT without the blanks it ends in.
(def %trim
  (fn (_ text)
    ((fn (self n)
       (if (if (< 0 n) (= (%byte text (- n 1)) 32) #f) (self (- n 1)) (str-byte-sub text 0 n)))
     (str-byte-len text))))

; A row's runs, the last first, without the blank cells of the plain
; style it ends in.
(def %tail
  (fn (self runs)
    (if (if (null? runs) #t (not (str=? (first (first runs)) "0"))) runs
      ((fn (_ text) (if (str=? text "") (self (rest runs)) (pair (pair "0" text) (rest runs))))
       (%trim (rest (first runs)))))))

; The place a move names, "ROW;COL" from 1, as (ROW . COL) from 0.
(def %place
  (fn (_ body)
    (def semi (Str8 index-of ";" body))
    (pair (- (cast-int (str-byte-sub body 0 semi)) 1)
          (- (cast-int (str-byte-sub body (+ semi 1) (- (str-byte-len body) (+ semi 1)))) 1))))

; The rows in TEXT, what a render of a screen whose origin is the top
; left wrote: a list of (ROW . RUNS), each run (PARAMS . TEXT).  A move
; to a row's first column starts a row; a move elsewhere is the render
; stepping over a cell, and is passed over.
(def cast-rows
  (fn (_ text)
    (def n (str-byte-len text))
    (def add
      (fn (_ rows params run)
        (if (null? rows) rows
          (pair (pair (first (first rows)) (pair (pair params run) (rest (first rows)))) (rest rows)))))
    ((fn (self i params rows)
       (def esc (if (< i n) (= (%byte text i) 27) #f))
       (def j (match (esc (+ i (+ 2 (%span text (+ i 2) "Hm")))) ((< i n) (+ i (%span text i "\x1b"))) (#t i)))
       (match
         ((= i n)
           (List reverse (List map (fn (_ r) (pair (first r) (List reverse (%tail (rest r))))) rows)))
         ((if esc (= (%byte text j) 72) #f)
           ((fn (_ at) (self (+ j 1) params (if (= (rest at) 0) (pair (list (first at)) rows) rows)))
            (%place (str-byte-sub text (+ i 2) (- j (+ i 2))))))
         (esc (self (+ j 1) (str-byte-sub text (+ i 2) (- j (+ i 2))) rows))
         (#t (self j params (add rows params (str-byte-sub text i (- j i)))))))
     0 "0" ())))

; --- the file ---------------------------------------------------------------

(def %row
  (fn (_ styles row)
    (Str8 append "[" (cast-num (first row)) ", ["
      (Str8 join ", "
        (List map
          (fn (_ run)
            (Str8 append (cast-num (cast-style-number! styles (first run))) ", " (Json emit (rest run))))
          (rest row)))
      "]]")))

; A frame's line, with no newline: MILLIS its time, CURSOR (ROW . COL)
; or nil when it is hidden, ROWS as cast-rows answers, SIZE (COLS .
; ROWS) when the size changed, else nil.  A "<" is written as its
; escape, so that the file can sit inside a page's script element.
(def cast-frame
  (fn (_ styles millis cursor rows size)
    (def line
      (Str8 append "[" (cast-num millis) ", "
        (if (null? cursor) "-1, -1" (Str8 append (cast-num (rest cursor)) ", " (cast-num (first cursor))))
        ", [" (Str8 join ", " (List map (fn (_ r) (%row styles r)) rows)) "]"
        (if (null? size) "" (Str8 append ", " (cast-num (first size)) ", " (cast-num (rest size))))
        "]"))
    (if (null? (Str8 index-of "<" line)) line (Str8 replace "<" "\\u003c" line))))

; What a frame file starts with, for a screen COLS by ROWS.
(def cast-frames-head
  (fn (_ cols rows)
    (Str8 append "{\"version\": 1, \"cols\": " (cast-num cols) ", \"rows\": " (cast-num rows)
      ", \"frames\": [\n")))

; What it ends with: the styles its frames used, and its length.
(def cast-frames-tail
  (fn (_ styles millis)
    (Str8 append "\n], \"styles\": ["
      (Str8 join ", "
        (List map
          (fn (_ e)
            ((fn (_ s)
               (Str8 append "[" (cast-num (first s)) ", " (%colour-json (List ref 1 s)) ", "
                 (%colour-json (List ref 2 s)) "]"))
             (cast-style (first e))))
          (List reverse (first styles))))
      "], \"duration\": " (cast-num millis) "}\n")))


; What cast-render writes a frame file with, a sink: (HEAD FRAME TAIL),
; each a function that answers text.  HEAD is given the columns and the
; rows, FRAME what cast-frame is after the styles, and TAIL the length
; in milliseconds.  BEFORE and AFTER go around the file, for a page that
; holds it.
(def cast-frames-sink
  (fn (_ before after)
    (def styles (cast-styles))
    (def wrote (list #f))
    (list
      (fn (_ cols rows) (str-append before (cast-frames-head cols rows)))
      (fn (_ millis cursor rows size)
        ((fn (_ line) (%set-first! wrote #t) line)
         (str-append (if (first wrote) ",\n" "") (cast-frame styles millis cursor rows size))))
      (fn (_ millis) (str-append (cast-frames-tail styles millis) after)))))
(provide cast/frames cast-frames-resolve! cast-colour cast-style cast-styles cast-style-number!
  cast-rows cast-frame cast-frames-head cast-frames-tail cast-frames-sink)
