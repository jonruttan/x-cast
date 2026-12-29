; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/play.x -- a recording replayed
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The file is read a block at a time and its events taken a line at a
; time.  An output event's text is written when its time comes; the
; other events are passed over, a new size among them, since the
; terminal is the reader's.  While it waits, a key is read: space stops
; and starts it, q and C-c end it.
(module cast/play)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/collect collect-ticks!)
(import x/core/doors str-make str->ptr int->ptr ptr->int ptr->str ptr-ref ptr-set! ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)
(import cast/format cast-read-header cast-read-event)
(import cast/lines cast-reader cast-line!)

(def %c-read ()) (def %c-write ())
(def %resolve!
  (fn (_)
    (def lib (ffi-dlopen () 1))
    (set! %c-read (ffi-dlsym lib "read"))
    (set! %c-write (ffi-dlsym lib "write"))))

(def %int (fn (_ r) (if (> r 2147483647) (- r 4294967296) r)))
(def %write (fn (_ fd text) (ptr-call %c-write fd (str->ptr text) (str-byte-len text))))

; --- time -------------------------------------------------------------------

(def %now
  (fn (_)
    (def t (Sys time-of-day))
    (+ (* (first t) 1000000) (rest t))))

; A key from KEYS waited for up to MICROS: the byte, or nil when none
; comes.  With no keys, -1, the wait is a sleep.
(def %key
  (fn (_ keys micros)
    (def b (str-make 2))
    (if (< keys 0) (do (when (< 0 micros) (Sys usleep micros)) ())
      (if (null? (Sys poll (list (pair keys (list (lit in)))) (/ (+ micros 999) 1000))) ()
        (if (< 0 (%int (ptr-call %c-read keys (str->ptr b) 1))) (ptr-ref (str->ptr b) 0 1) 113)))))

; Stopped: waits for the key that starts it again.  Answers #f when the
; key ends the replay.
(def %stopped
  (fn (self keys)
    (def k (%key keys 1000000))
    (match ((null? k) (self keys)) ((= k 32) #t) ((if (= k 113) #t (= k 3)) #f) (#t (self keys)))))

; Waits until the clock reads DUE, reading keys.  Answers the time the
; replay was stopped for, in microseconds, or nil when a key ends it.
(def %wait
  (fn (self keys due held)
    (def left (- (+ due held) (%now)))
    (if (< left 1) held
      ((fn (_ k)
         (match
           ((null? k) (self keys due held))
           ((if (= k 113) #t (= k 3)) ())
           ((= k 32)
             ((fn (_ from) (if (%stopped keys) (self keys due (+ held (- (%now) from))) ())) (%now)))
           (#t (self keys due held))))
       (%key keys left)))))

; --- the replay -------------------------------------------------------------

; The gap from one event to the next as it is replayed: at most IDLE
; when IDLE is not nil, then divided by SPEED, in thousandths.
(def cast-gap
  (fn (_ micros idle speed)
    (/ (* (if (if (null? idle) #f (< idle micros)) idle micros) 1000) speed)))

; The recording at PATH replayed to OUT.  SPEED is in thousandths, 1000
; its own pace, and 0 writes it with no waits; IDLE the longest wait in
; microseconds, or nil; KEYS where keys are read, or -1.  Answers 0, or
; a message when PATH is no recording.
(def cast-play
  (fn (_ path out speed idle keys)
    (%resolve!)
    (def fd (File open path (lit rdonly)))
    (def r (if (< fd 0) () (cast-reader fd)))
    (def head (if (null? r) () ((fn (_ l) (if (null? l) () (cast-read-header l))) (cast-line! r))))
    (def answer
      (match
        ((< fd 0) (str-append path ": cannot be read"))
        ((null? head) (str-append path ": not a recording"))
        (#t
          ; AT is the recording's time at the last event, DUE the clock's
          ; time for it, HELD the time stopped.
          ((fn (self at due held)
             (def line (cast-line! r))
             (collect-ticks! (if (null? line) 1 (+ 1 (str-byte-len line))))
             (def e (if (null? line) () (cast-read-event line)))
             (match
               ((null? line) 0)
               ((null? e) (self at due held))
               (#t
                 ((fn (_ time)
                    ((fn (_ due)
                       ((fn (_ held)
                          (if (null? held) 0
                            (do (when (str=? (List ref 1 e) "o") (%write out (List ref 2 e)))
                                (self time due held))))
                        (if (= speed 0) held (%wait keys due held))))
                     (if (= speed 0) due (+ due (cast-gap (- time at) idle speed)))))
                  (if (= (first head) 3) (+ at (first e)) (first e))))))
           0 (%now) 0))))
    (unless (< fd 0) (File close fd))
    answer))

(provide cast/play cast-play cast-gap)
