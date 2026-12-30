; # x-cast -- terminal recording and playback on x-lang
;
; ## tests/harness.x -- what the spec harness adds to the dialect
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The bundle kit's generator writes tests/lib/harness.gen.x: the dialect
; bundle.xon declares, the bundle's lib/ on the import path, then this
; file.  Each spec imports the modules it tests.  A recording is made in
; a temporary file, which the spec reads back and removes.

(import x/sys/posix)
(import x/sys/file)
(import x/core/doors str-make str->ptr ptr->int ptr-set!)
(import cast/format cast-resolve! cast-output cast-read-header cast-read-event)

; BYTES, a list of numbers, as a buffer with a NUL after them.
(def spec-buffer
  (fn (_ bytes)
    (def s (str-make (+ (List length bytes) 1)))
    ((fn (self i l)
       (if (null? l) (ptr-set! (str->ptr s) i 0 1)
         (do (ptr-set! (str->ptr s) i (first l) 1) (self (+ i 1) (rest l)))))
     0 bytes)
    s))

; BYTES, none of them 0, as a string.
(def spec-text (fn (_ bytes) (spec-buffer bytes)))

; The bytes of TEXT, as numbers.
(def spec-bytes
  (fn (_ text)
    ((fn (self i acc)
       (if (< i 0) acc (self (- i 1) (pair ((prim-ref (lit ptr) (lit ref)) (str->ptr text) i 1) acc))))
     (- ((prim-ref (lit str) (lit byte-len)) text) 1) ())))

; The event lines for BYTES read as output at time 0, LEFT left by the
; read before: (LINES . LEFT), as cast-output answers.
(def spec-output
  (fn (_ bytes left)
    (cast-resolve!)
    (def s (spec-buffer bytes))
    (cast-output 0 (ptr->int (str->ptr s)) (List length bytes) left)))

; A path no file is at.
(def spec-path
  (fn (_)
    (def t (File temp "/tmp/x-cast-spec-"))
    (File close (first t))
    (File unlink (rest t))
    (rest t)))

; The lines of the file at PATH.
(def spec-lines
  (fn (_ path)
    (List filter (fn (_ l) (not (str=? l ""))) (Str8 split "\n" (File read-all path)))))

; The recording at PATH as (HEADER OUTPUT EXITS): what cast-read-header
; answers, the bytes of the output events' text joined, and the text of
; each exit event.  The file is removed.
(def spec-recording
  (fn (_ path)
    (def lines (spec-lines path))
    (def events (List map (fn (_ l) (cast-read-event l)) (rest lines)))
    (def texts
      (fn (_ code)
        (List map (fn (_ e) (List ref 2 e)) (List filter (fn (_ e) (str=? (List ref 1 e) code)) events))))
    (File unlink path)
    (list (cast-read-header (first lines)) (spec-bytes (Str8 join "" (texts "o"))) (texts "x"))))

; PROGRAM run with ARGS under cast-rec on a terminal of SIZE, its keys
; from IN, its output shown nowhere: (STATUS . PATH).
(import cast/rec cast-rec)
(def spec-rec
  (fn (_ program args in size)
    (def path (spec-path))
    (def out (File open "/dev/null" (lit wronly)))
    (def answer (cast-rec path program args () 1504467315 in out size ()))
    (File close out)
    (pair (if (null? answer) () (first answer)) path)))

; PROGRAM run with ARGS under cast-rec on 80 columns by 24 rows, its
; keys typed by the script TEXT: ((STATUS . LATE) . PATH).
(import cast/script cast-script cast-script-begin)
(def spec-rec-script
  (fn (_ program args text)
    (def path (spec-path))
    (def out (File open "/dev/null" (lit wronly)))
    (def answer
      (cast-rec path program args () 1504467315 -1 out (pair 80 24)
        (cast-script-begin (rest (cast-script text)))))
    (File close out)
    (pair answer path)))

; The recording TEXT replayed by cast-play with SPEED and IDLE and no
; keys: (ANSWER . BYTES), BYTES what it wrote.
(import cast/play cast-play)
(def spec-play
  (fn (_ text speed idle)
    (def path (spec-file text))
    (def to (spec-path))
    (def out (File open to (list (lit wronly) (lit creat) (lit trunc))))
    (def answer (cast-play path out speed idle -1))
    (File close out)
    (def wrote (spec-bytes (File read-all to)))
    (File unlink path)
    (File unlink to)
    (pair answer wrote)))

; A file holding TEXT: its path.
(def spec-file
  (fn (_ text)
    (def path (spec-path))
    (File write-all path text)
    path))

; The recording TEXT rendered by cast-render with IDLE: (ANSWER . FILE),
; FILE the frame file's text.
(import cast/render cast-render)
(import cast/frames cast-frames-sink)
(def spec-render
  (fn (_ text idle)
    (def path (spec-file text))
    (def to (spec-path))
    (def out (File open to (list (lit wronly) (lit creat) (lit trunc))))
    (def answer (cast-render path out idle (cast-frames-sink "" "")))
    (File close out)
    (def wrote (File read-all to))
    (File unlink path)
    (File unlink to)
    (pair answer wrote)))

; The recording TEXT rendered by cast-render as an SVG: the picture.
(import cast/svg cast-svg-sink)
(def spec-svg
  (fn (_ text)
    (def path (spec-file text))
    (def to (spec-path))
    (def out (File open to (list (lit wronly) (lit creat) (lit trunc))))
    (cast-render path out () (cast-svg-sink))
    (File close out)
    (def wrote (File read-all to))
    (File unlink path)
    (File unlink to)
    wrote))

; TEXTS written to a pipe, its writing end closed, and the pipe recorded
; by cast-pipe on a terminal of SIZE with BEGIN first: (STATUS . PATH).
(import cast/pipe cast-pipe)
(def spec-pipe
  (fn (_ texts size begin)
    (def path (spec-path))
    (def ends (Sys pipe))
    (List for-each (fn (_ t) (Sys fd-write (rest ends) t)) texts)
    (File close (rest ends))
    (def status (cast-pipe path (first ends) 1504467315 size begin))
    (File close (first ends))
    (pair status path)))

; The recording TEXT written again by cast-edit between FROM and TO with
; IDLE and SPEED: (ANSWER . LINES), LINES the copy's.
(import cast/edit cast-edit)
(def spec-edit
  (fn (_ text from to idle speed)
    (def path (spec-file text))
    (def dest (spec-path))
    (def out (File open dest (list (lit wronly) (lit creat) (lit trunc))))
    (def answer (cast-edit path out from to idle speed))
    (File close out)
    (def wrote (spec-lines dest))
    (File unlink path)
    (File unlink dest)
    (pair answer wrote)))
