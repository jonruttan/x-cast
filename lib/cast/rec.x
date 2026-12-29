; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/rec.x -- a program recorded
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The program runs on a pseudo-terminal of its own.  What is typed goes
; to it, what it writes goes to the terminal, and each read of what it
; writes is an event in the file, at the time it was read.  A change of
; the terminal's size is passed on and is an event as well.
(module cast/rec)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/pty)
(import x/sys/collect collect-ticks!)
(import x/repl/term)
(import x/core/doors str-make str->ptr ptr->int ptr-set! ptr-call str-byte-len ffi-dlopen ffi-dlsym)
(import cast/num cast-num)
(import cast/format cast-resolve! cast-header cast-event cast-output)

; libc, looked up as a recording starts: a handle is a fact of the
; process, and every read and write calls these.
(def %c-read ()) (def %c-write ())
(def %resolve!
  (fn (_)
    (def lib (ffi-dlopen () 1))
    (set! %c-read (ffi-dlsym lib "read"))
    (set! %c-write (ffi-dlsym lib "write"))
    (cast-resolve!)))

; A libc int answer: -1 comes back as 2^32 - 1.
(def %int (fn (_ r) (if (> r 2147483647) (- r 4294967296) r)))
(def %write (fn (_ fd text) (ptr-call %c-write fd (str->ptr text) (str-byte-len text))))

; Microseconds from START to now, both as (Sys time-of-day) answers.
(def %since
  (fn (_ start)
    (def now (Sys time-of-day))
    (+ (* (- (first now) (first start)) 1000000) (- (rest now) (rest start)))))

; The size of the terminal on FD as (COLS . ROWS), or nil when FD is no
; terminal.
(def %window (fn (_ fd) (if (if (< fd 0) #f (Term tty? fd)) (Term window fd) ())))

; The turns of a recording, until the program's side of the terminal
; closes.  IN is where keys come from, or -1 for none; OUT where the
; program's output is shown; FILE the recording; MASTER the program's
; terminal.  x collects only when asked: each turn and each byte recorded
; is a tick of x/sys/collect's pacer, since an event's cost is its length.
(def %turns
  (fn (_ in out file master start size)
    (def buf (str-make 4097))
    (def p (str->ptr buf))
    ((fn (self in size left)
       (collect-ticks! 1)
       (def ready
         (Sys poll (pair (pair master (list (lit in))) (if (< in 0) () (list (pair in (list (lit in)))))) 250))
       (def here? (fn (_ fd) (not (null? (List find (fn (_ r) (= (first r) fd)) ready)))))
       (def now ((fn (_ w) (if (null? w) size w)) (%window in)))
       (unless (if (= (first now) (first size)) (= (rest now) (rest size)) #f)
         (do (Pty window! master (first now) (rest now))
             (%write file
               (cast-event (%since start) "r" (Str8 append (cast-num (first now)) "x" (cast-num (rest now)))))))
       ; Keys: the end of the input is the end-of-file key to the program.
       (def typed (if (if (< in 0) #f (here? in)) (%int (ptr-call %c-read in p 4096)) 1))
       (def typed? (if (< in 0) #f (here? in)))
       (when (if typed? (< 0 typed) #f) (ptr-call %c-write master p typed))
       (when (if typed? (< typed 1) #f) (%write master "\x04"))
       (def got (if (here? master) (%int (ptr-call %c-read master p 4096)) 1))
       (match
         ((< got 1) ())
         ((not (here? master)) (self (if (< typed 1) -1 in) now left))
         (#t
           (do (ptr-set! p got 0 1)
               (ptr-call %c-write out p got)
               (collect-ticks! got)
               ((fn (_ lines)
                  (%write file (first lines))
                  (self (if (< typed 1) -1 in) now (rest lines)))
                (cast-output (%since start) (ptr->int p) got left))))))
     in size "")))

; PROGRAM run with ARGS on a terminal of SIZE, (COLS . ROWS), and
; recorded to PATH, which is made or emptied.  STAMP is the unix time
; in the header, COMMAND the header's command or nil.  Answers the
; program's exit status, or nil when the file or the terminal cannot be
; had.
(def cast-rec
  (fn (_ path program args command stamp in out size)
    (%resolve!)
    (def file (File open path (list (lit wronly) (lit creat) (lit trunc))))
    (def run (if (< file 0) () (Pty spawn program args (first size) (rest size) (list file))))
    (match
      ((< file 0) ())
      ((null? run) (do (File close file) ()))
      (#t
        (do (%write file
              (cast-header (first size) (rest size) stamp command
                (List filter (fn (_ e) (not (null? (rest e))))
                  (list (pair "SHELL" (Sys getenv "SHELL")) (pair "TERM" (Sys getenv "TERM"))))))
            (def start (Sys time-of-day))
            (%turns in out file (rest run) start size)
            (File close (rest run))
            (def status (Sys wait (first run)))
            (%write file (cast-event (%since start) "x" (cast-num status)))
            (File close file)
            status)))))

(provide cast/rec cast-rec)
