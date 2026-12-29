; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/script.x -- keys and waits from a file
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A script stands in for the person at the keys of a recording.  It is
; text, a line a step:
;
;     type TEXT       TEXT, a character at a time
;     key NAME ...    enter tab escape space backspace up down left right,
;                     and ctrl-a to ctrl-z
;     wait SECONDS    nothing, for that long
;     until TEXT      nothing, until the program has written TEXT since
;                     the last key
;     pace SECONDS    the wait after each key from here on
;     limit SECONDS   the longest an until waits, from here on
;
; A line that is blank or begins with # is no step.  When the script
; ends, the recording does.
;
; The reading makes a list of plain steps, (CODE VALUE ...): "k" with
; the bytes of one key, "w" with microseconds, "u" with the text, its
; limit in microseconds and its line.  The playing is a state a
; recording carries through its turns: the steps left, when the next is
; due, what the program has written since the last key, and since when
; an until has waited.
(module cast/script)

(import x/core/doors str->ptr ptr-ref str-byte-len str-byte-sub str-append)
(import cast/num cast-decimal)

; The wait after a key and the longest an until waits, in microseconds,
; when a script sets neither.
(def %PACE 50000)
(def %LIMIT 30000000)

; What an until looks through is no longer than a read of the recorder.
(def %SEEN 4096)

(def %byte (fn (_ text i) (ptr-ref (str->ptr text) i 1)))

; TEXT from byte I to its end.
(def %from (fn (_ text i) (str-byte-sub text i (- (str-byte-len text) i))))

(def %KEYS
  (list (pair "enter" "\r") (pair "tab" "\t") (pair "escape" "\x1b") (pair "space" " ")
        (pair "backspace" "\x7f") (pair "up" "\x1b[A") (pair "down" "\x1b[B")
        (pair "right" "\x1b[C") (pair "left" "\x1b[D")))

; The control characters of a to z, in order.
(def %CONTROL
  "\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a")

; The bytes the key NAME sends, or nil when there is no such key.
(def %key
  (fn (_ name)
    (def known (List find (fn (_ k) (str=? (first k) name)) %KEYS))
    (def letter (if (= (str-byte-len name) 6) (- (%byte name 5) 97) -1))
    (match
      ((not (null? known)) (rest known))
      ((if (= (str-byte-len name) 6) (str=? (str-byte-sub name 0 5) "ctrl-") #f)
        (if (if (< letter 0) #t (< 25 letter)) () (str-byte-sub %CONTROL letter 1)))
      (#t ()))))

; The bytes of the character at byte I of TEXT: a UTF-8 lead byte and
; the continuation bytes after it.
(def %width
  (fn (self text i n)
    (if (if (< (+ i n) (str-byte-len text)) ((fn (_ b) (if (< 127 b) (< b 192) #f)) (%byte text (+ i n))) #f)
      (self text i (+ n 1))
      n)))

; LISTS, a list of lists, as one list.
(def %concat (fn (_ lists) (List fold (fn (_ all l) (List append l all)) () (List reverse lists))))

; A key and the wait after it, for each of KEYS.
(def %typed
  (fn (_ keys pace)
    (%concat (List map (fn (_ k) (list (list "k" k) (list "w" pace))) keys))))

(def %chars
  (fn (self text i)
    (if (= i (str-byte-len text)) ()
      ((fn (_ n) (pair (str-byte-sub text i n) (self text (+ i n)))) (%width text i 1)))))

; The steps of one LINE, numbered N, as (STEPS PACE LIMIT), the two
; settings as the line leaves them; nil when the line is no step.
(def %line
  (fn (_ line n pace limit)
    (def at (Str8 index-of " " line))
    (def word (if (null? at) line (str-byte-sub line 0 at)))
    (def arg (if (null? at) "" (%from line (+ at 1))))
    (def seconds (cast-decimal arg 6))
    (def keys
      (List map (fn (_ name) (%key name)) (List filter (fn (_ w) (not (str=? w ""))) (Str8 split " " arg))))
    (match
      ((if (str=? line "") #t (= (%byte line 0) 35)) (list () pace limit))
      ((str=? arg "") ())
      ((str=? word "type") (list (%typed (%chars arg 0) pace) pace limit))
      ((str=? word "key")
        (if (if (null? keys) #t (not (null? (List filter (fn (_ k) (null? k)) keys)))) ()
          (list (%typed keys pace) pace limit)))
      ((str=? word "until") (list (list (list "u" arg limit n)) pace limit))
      ((null? seconds) ())
      ((str=? word "wait") (list (list (list "w" seconds)) pace limit))
      ((str=? word "pace") (list () seconds limit))
      ((str=? word "limit") (list () pace seconds))
      (#t ()))))

; LINE without the carriage return it may end in.
(def %chomp
  (fn (_ line)
    (def n (str-byte-len line))
    (if (if (< 0 n) (= (%byte line (- n 1)) 13) #f) (str-byte-sub line 0 (- n 1)) line)))

; TEXT, a script, as (() . STEPS); (N) when its line N is no step.
(def cast-script
  (fn (_ text)
    ((fn (self lines n pace limit steps)
       (if (null? lines) (pair () (%concat (List reverse steps)))
         ((fn (_ read)
            (if (null? read) (pair n ())
              (self (rest lines) (+ n 1) (List ref 1 read) (List ref 2 read) (pair (first read) steps))))
          (%line (%chomp (first lines)) n pace limit))))
     (Str8 split "\n" text) 1 %PACE %LIMIT ())))

; --- the playing ------------------------------------------------------------

; The state STEPS begin in: the first is due at once.
(def cast-script-begin (fn (_ steps) (list steps 0 "" ())))

; Whether STATE has no step left at NOW: the last wait has passed too.
(def cast-script-done?
  (fn (_ state now) (if (null? (first state)) (not (< now (List ref 1 state))) #f)))

; STATE after the program wrote TEXT.
(def cast-script-heard
  (fn (_ state text)
    (def all (str-append (List ref 2 state) text))
    (def over (- (str-byte-len all) %SEEN))
    (list (first state) (List ref 1 state) (if (< 0 over) (%from all over) all) (List ref 3 state))))

; The milliseconds a recording may sleep before STATE has a step due at
; NOW, MOST at most.  An until is woken by what the program writes.
(def cast-script-wait
  (fn (_ state now most)
    (def left (- (List ref 1 state) now))
    (match
      ((< left 1)
        (if (if (null? (first state)) #t (str=? (first (first (first state))) "u")) most 0))
      ((< (* most 1000) left) most)
      (#t (+ 1 (/ left 1000))))))

; The steps of STATE that are due at NOW, in microseconds, taken:
; (KEYS STATE LATE), KEYS the bytes to send, "" for none, and LATE the
; line of an until whose limit has passed, or nil.
(def cast-script-turn
  (fn (_ state now)
    ((fn (self steps due seen since keys)
       (def step (if (null? steps) () (first steps)))
       (def code (if (null? step) "" (first step)))
       (def found (if (str=? code "u") (Str8 index-of (List ref 1 step) seen) ()))
       (match
         ((if (null? steps) #t (< now due)) (list keys (list steps due seen since) ()))
         ((str=? code "k") (self (rest steps) due "" () (str-append keys (List ref 1 step))))
         ((str=? code "w") (self (rest steps) (+ now (List ref 1 step)) seen () keys))
         ((not (null? found))
           (self (rest steps) due (%from seen (+ found (str-byte-len (List ref 1 step)))) () keys))
         ((null? since) (list keys (list steps due seen now) ()))
         ((< (List ref 2 step) (- now since)) (list keys (list steps due seen since) (List ref 3 step)))
         (#t (list keys (list steps due seen since) ()))))
     (first state) (List ref 1 state) (List ref 2 state) (List ref 3 state) "")))

(provide cast/script cast-script cast-script-begin cast-script-done? cast-script-heard cast-script-wait
  cast-script-turn)
