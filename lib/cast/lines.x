; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/lines.x -- a file's lines, a block read at a time
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A recording can be long, and each of its events is a line: the file is
; read a block at a time and a line cut from what was read.
(module cast/lines)

(import x/core/doors str-make str->ptr int->ptr ptr->int ptr->str ptr-set! ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)

(def %c-read ()) (def %c-strchr ())

(def %int (fn (_ r) (if (> r 2147483647) (- r 4294967296) r)))

; A reader of FD's lines: (FD BLOCK AT), BLOCK the text read and not yet
; taken, AT the byte the next line starts at.
(def cast-reader
  (fn (_ fd)
    (def lib (ffi-dlopen () 1))
    (set! %c-read (ffi-dlsym lib "read"))
    (set! %c-strchr (ffi-dlsym lib "strchr"))
    (list fd "" 0)))

; The byte the next newline of TEXT is at, from byte AT on, or nil.
(def %newline
  (fn (_ text at)
    (def base (ptr->int (str->ptr text)))
    (def hit (ptr->int (ptr-call %c-strchr (int->ptr (+ base at)) 10)))
    (if (= hit 0) () (- hit base))))

; The next block of FD as text, or nil at its end.
(def %block
  (fn (_ fd)
    (def buf (str-make 65537))
    (def n (%int (ptr-call %c-read fd (str->ptr buf) 65536)))
    (if (< n 1) ()
      (do (ptr-set! (str->ptr buf) n 0 1) (ptr->str (str->ptr buf))))))

; The reader R's next line, without its newline, or nil at the end of
; the file.  A last line with no newline is a line.
(def cast-line!
  (fn (self r)
    (def text (List ref 1 r))
    (def at (List ref 2 r))
    (def nl (%newline text at))
    (if (null? nl)
      ((fn (_ more)
         (match
           ((not (null? more))
             (do (%set-first! (rest r) (str-append (str-byte-sub text at (- (str-byte-len text) at)) more))
                 (%set-first! (rest (rest r)) 0)
                 (self r)))
           ((< at (str-byte-len text))
             (do (%set-first! (rest (rest r)) (str-byte-len text))
                 (str-byte-sub text at (- (str-byte-len text) at))))
           (#t ())))
       (%block (first r)))
      (do (%set-first! (rest (rest r)) (+ nl 1))
          (str-byte-sub text at (- nl at))))))

(provide cast/lines cast-reader cast-line!)
