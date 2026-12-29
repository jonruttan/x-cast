; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/pipe.x -- what is piped in, recorded
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A recording of a terminal some other program holds: what that program
; sends its terminal is piped here, and each read is an event with the
; time it came.  tmux's pipe-pane is such a pipe, of one pane.
;
; A pipe carries what is written from now on, and the screen it is
; written to is not blank.  So a recording can begin with a snapshot:
; the screen's lines as text, which are recorded as its first event, at
; time 0, drawn from the top of a cleared screen, the cursor then put
; where the screen's was.
(module cast/pipe)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/collect collect-ticks!)
(import x/core/doors str-make str->ptr ptr->int ptr-ref ptr-set! ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)
(import cast/num cast-num)
(import cast/format cast-resolve! cast-header cast-output)

(def %c-read ()) (def %c-write ())
(def %resolve!
  (fn (_)
    (def lib (ffi-dlopen () 1))
    (set! %c-read (ffi-dlsym lib "read"))
    (set! %c-write (ffi-dlsym lib "write"))
    (cast-resolve!)))

(def %int (fn (_ r) (if (> r 2147483647) (- r 4294967296) r)))
(def %write (fn (_ fd text) (ptr-call %c-write fd (str->ptr text) (str-byte-len text))))

(def %since
  (fn (_ start)
    (def now (Sys time-of-day))
    (+ (* (- (first now) (first start)) 1000000) (- (rest now) (rest start)))))

; --- the snapshot -----------------------------------------------------------

; TEXT without the one newline it ends in.
(def %chomp
  (fn (_ text)
    (def n (str-byte-len text))
    (if (if (< 0 n) (= (ptr-ref (str->ptr text) (- n 1) 1) 10) #f) (str-byte-sub text 0 (- n 1)) text)))

; TEXT without the newlines and blanks it ends in.
(def %trim
  (fn (_ text)
    ((fn (self n)
       (if (if (< 0 n) ((fn (_ b) (if (= b 10) #t (if (= b 13) #t (= b 32)))) (ptr-ref (str->ptr text) (- n 1) 1)) #f)
         (self (- n 1))
         (str-byte-sub text 0 n)))
     (str-byte-len text))))

; A screen's LINES, text with a newline between rows, as what draws
; them: the screen cleared, each row from its first column, and the
; cursor put at CURSOR, (COL . ROW) from 0.  With no CURSOR it is left
; after the last row that is not blank.  "" when LINES is "".
(def cast-snapshot
  (fn (_ lines cursor)
    (if (str=? lines "") ""
      (Str8 append "\x1b[H\x1b[2J"
        (Str8 replace "\n" "\r\n" (Str8 replace "\r" "" (if (null? cursor) (%trim lines) (%chomp lines))))
        "\x1b[0m"
        (if (null? cursor) ""
          (Str8 append "\x1b[" (cast-num (+ (rest cursor) 1)) ";" (cast-num (+ (first cursor) 1)) "H"))))))

; --- the recording ----------------------------------------------------------

; What IN carries recorded to PATH, which is made or emptied, until IN
; ends.  SIZE is the terminal's, (COLS . ROWS), STAMP the unix time in
; the header, and BEGIN the first event's text, or "" for none.  Answers
; 0, or nil when the file cannot be had.
(def cast-pipe
  (fn (_ path in stamp size begin)
    (%resolve!)
    (def file (File open path (list (lit wronly) (lit creat) (lit trunc))))
    (def buf (str-make 4097))
    (def p (str->ptr buf))
    (if (< file 0) ()
      (do (%write file
            (cast-header (first size) (rest size) stamp ()
              (List filter (fn (_ e) (not (null? (rest e)))) (list (pair "TERM" (Sys getenv "TERM"))))))
          (unless (str=? begin "")
            (%write file (first (cast-output 0 (ptr->int (str->ptr begin)) (str-byte-len begin) ""))))
          ((fn (self start left)
             (def got (%int (ptr-call %c-read in p 4096)))
             (collect-ticks! (+ 1 (if (< got 0) 0 got)))
             (when (< 0 got)
               (do (ptr-set! p got 0 1)
                   ((fn (_ lines) (%write file (first lines)) (self start (rest lines)))
                    (cast-output (%since start) (ptr->int p) got left)))))
           (Sys time-of-day) "")
          (File close file)
          0))))

(provide cast/pipe cast-pipe cast-snapshot)
