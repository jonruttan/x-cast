; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/render.x -- a recording rendered: its screen at each moment
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The recording's output is fed to a screen of x-lib-vt, as a terminal
; would read it, and after each event the rows that changed are given
; to a sink, which writes them: a frame file's (cast/frames), an
; animated picture's (cast/svg) or a GIF's (cast/gif).  Events less
; than a display's refresh apart are one frame: no display shows the
; screen between them.  A new size makes a screen of that size with the
; old one's cells, drawn whole.
;
; The compiled engine is used where the host has it; x-lib-vt keeps the
; reference engine otherwise.
(module cast/render)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/collect collect-ticks!)
(import x/core/doors str-make str->ptr int->ptr ptr->int ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)
(import vt/vt vt-make vt-feed! vt-render! vt-out vt-cursor vt-cursor-shown? vt-carry vt-touch! vt-compiled?)
(import vt/jit vt-jit!)
(import cast/num cast-pair)
(import cast/format cast-read-header cast-read-event)
(import cast/lines cast-reader cast-line!)
(import cast/frames cast-frames-resolve! cast-rows)

; A sixtieth of a second, the refresh of a common display, in
; microseconds.
(def %REFRESH 16667)

(def %c-write ()) (def %c-memcpy ())
(def %resolve!
  (fn (_)
    (def lib (ffi-dlopen () 1))
    (set! %c-write (ffi-dlsym lib "write"))
    (set! %c-memcpy (ffi-dlsym lib "memcpy"))
    (cast-frames-resolve!)))

; What a sink answered written to FD: text, or a region (BUF START
; LENGTH) of bytes.
(def %write
  (fn (_ fd out)
    (if (str? out) (ptr-call %c-write fd (str->ptr out) (str-byte-len out))
      (ptr-call %c-write fd (int->ptr (+ (ptr->int (str->ptr (first out))) (List ref 1 out))) (List ref 2 out)))))

; What the screen H's render writes for the rows changed since the last.
(def %drawn
  (fn (_ h)
    (def n (vt-render! h))
    (def s (str-make (+ n 1)))
    (ptr-call %c-memcpy (str->ptr s) (vt-out h) n)
    (str-byte-sub s 0 n)))

; "COLSxROWS" as (COLS . ROWS), or nil.
(def %size
  (fn (_ text)
    ((fn (_ s) (if (null? s) () (if (if (< 0 (first s)) (< 0 (rest s)) #f) s ()))) (cast-pair "x" text))))

; The time of an event at MICROS when the event before was at LAST and
; came out at OUT: no further on than IDLE, when IDLE is not nil.
(def cast-shift
  (fn (_ micros last out idle)
    (+ out ((fn (_ gap) (if (if (null? idle) #f (< idle gap)) idle gap)) (- micros last)))))

; Whether the cursors A and B, each (ROW . COL) or nil, are the same.
(def %same?
  (fn (_ a b)
    (match ((null? a) (null? b)) ((null? b) #f)
           (#t (if (= (first a) (first b)) (= (rest a) (rest b)) #f)))))

; The recording at PATH written to OUT by SINK, (HEAD FRAME TAIL) as
; cast-frames-sink makes one.  IDLE is the longest gap between events,
; in microseconds, or nil.  Nothing is written until PATH is known to
; be a recording.  Answers 0, or a message when it is not one.
;
; The state is (H CURSOR SIZE): the screen, the cursor as the last frame
; had it, and the new size a frame has yet to carry.  OWED is whether
; the screen has been fed since the last frame, START the time of the
; event that began what is owed, AT the last event's time as recorded
; and SHOWN as written.
(def cast-render
  (fn (_ path out idle sink)
    (%resolve!)
    (unless (vt-compiled?) (vt-jit!))
    (def fd (File open path (lit rdonly)))
    (def r (if (< fd 0) () (cast-reader fd)))
    (def head (if (null? r) () ((fn (_ l) (if (null? l) () (cast-read-header l))) (cast-line! r))))
    ; The frame owed, written with the time MICROS when anything
    ; changed: the state after it.
    (def flush
      (fn (_ state micros)
        (def h (first state))
        (def rows (cast-rows (%drawn h)))
        (def now (if (vt-cursor-shown? h) (vt-cursor h) ()))
        (if (if (null? rows) (if (null? (List ref 2 state)) (%same? now (List ref 1 state)) #f) #f)
          state
          (do (%write out ((List ref 1 sink) (/ micros 1000) now rows (List ref 2 state)))
              (list h now ())))))
    ; A screen of the header's size.  A new screen has every row marked,
    ; and is blank, as the page's is: one render clears the marks.
    (def fresh (fn (_ rows cols) ((fn (_ h) (vt-render! h) h) (vt-make rows cols))))
    ; A screen of SIZE with H's cells, every row marked.
    (def resized (fn (_ h size) ((fn (_ n) (vt-touch! n) n) (vt-carry h (rest size) (first size)))))
    (def answer
      (match
        ((< fd 0) (str-append path ": cannot be read"))
        ((null? head) (str-append path ": not a recording"))
        (#t
          (do (%write out ((first sink) (List ref 1 head) (List ref 2 head)))
              ((fn (self state owed start at shown)
                 (def line (cast-line! r))
                 (collect-ticks! (if (null? line) 1 (+ 1 (str-byte-len line))))
                 (def e (if (null? line) () (cast-read-event line)))
                 (def code (if (null? e) "" (List ref 1 e)))
                 (def time (if (null? e) at (if (= (first head) 3) (+ at (first e)) (first e))))
                 (def then (cast-shift time at shown idle))
                 (def size (if (str=? code "r") (%size (List ref 2 e)) ()))
                 ; What is owed is written at the end, before a new
                 ; size, and before an event a refresh or more after the
                 ; one that began it.
                 (def due
                   (if owed
                     (match ((null? line) #t) ((null? e) #f) ((not (null? size)) #t)
                            (#t (not (< (- time start) %REFRESH))))
                     #f))
                 (def next (if due (flush state shown) state))
                 (def still (if due #f owed))
                 (match
                   ((null? line) (%write out ((List ref 2 sink) (/ shown 1000))))
                   ((str=? code "o")
                     (do (vt-feed! (first next) (ptr->int (str->ptr (List ref 2 e))) (str-byte-len (List ref 2 e)))
                         (self next #t (if still start time) time then)))
                   ((not (null? size))
                     (self (list (resized (first next) size) (List ref 1 next) size) #t time time then))
                   (#t (self next still start time then))))
               (list (fresh (List ref 2 head) (List ref 1 head)) (pair 0 0) ())
               #f 0 0 0)
              0))))
    (unless (< fd 0) (File close fd))
    answer))

(provide cast/render cast-render cast-shift)
