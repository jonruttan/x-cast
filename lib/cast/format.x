; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/format.x -- a recording's lines
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A recording is an asciicast file: a header line, a JSON object, then a
; line an event, a JSON array of a time in seconds, a code and a text.
; The codes are "o" what the terminal was sent, "i" what was typed, "r"
; a new size as "COLSxROWS", "m" a marker and "x" the exit status.
;
; Written: version 2, where an event's time counts from the start.
; Read: version 2, and version 3, where the size is under "term", a
; time counts from the event before, and a line starting "#" is a
; comment.
;
; Times are whole microseconds here.  JSON is Json's, of x/codec/json.
; An event's text is UTF-8, which a terminal's output need not be: a
; byte that is no part of a character is written as U+FFFD, a character
; cut by the end of a read waits for the rest, and a NUL, which no
; string carries, is an event of its own.
(module cast/format)

(import x/codec/json)
(import x/type/dict)
(import x/num/float)
(import x/core/math)
(import x/core/doors str-make str->ptr int->ptr ptr->int ptr->str ptr-ref ptr-set! ptr-call
  str-byte-len str-byte-sub str-append ffi-dlopen ffi-dlsym)
(import cast/num cast-num cast-pad)

; libc's strcspn and the bytes 128 to 255 it looks for, made when a
; recording starts: a handle is a fact of the process.
(def %c-strcspn ())
(def %high ())
(def cast-resolve!
  (fn (_)
    (set! %c-strcspn (ffi-dlsym (ffi-dlopen () 1) "strcspn"))
    (def s (str-make 129))
    ((fn (self i) (when (< i 128) (do (ptr-set! (str->ptr s) i (+ i 128) 1) (self (+ i 1))))) 0)
    (ptr-set! (str->ptr s) 128 0 1)
    (set! %high s)))

(def %replacement "\xef\xbf\xbd")

; MICROS as seconds, six places.
(def cast-time
  (fn (_ micros)
    (str-append (cast-num (/ micros 1000000)) (str-append "." (cast-pad (% micros 1000000) 6)))))

; The header line of a recording COLS by ROWS begun at the unix time
; STAMP.  COMMAND is what was run, or nil for the shell; ENV pairs of a
; name and a value.
(def cast-header
  (fn (_ cols rows stamp command env)
    (Str8 append "{\"version\": 2, \"width\": " (cast-num cols) ", \"height\": " (cast-num rows)
      ", \"timestamp\": " (cast-num stamp)
      (if (null? command) "" (str-append ", \"command\": " (Json emit command)))
      ", \"env\": {"
      (Str8 join ", "
        (List map (fn (_ e) (Str8 append (Json emit (first e)) ": " (Json emit (rest e)))) env))
      "}}\n")))

; The line of an event at MICROS: CODE and TEXT, which is UTF-8 with no
; NUL in it.
(def cast-event
  (fn (_ micros code text)
    (Str8 append "[" (cast-time micros) ", \"" code "\", " (Json emit text) "]\n")))

; --- UTF-8 ------------------------------------------------------------------

(def %byte (fn (_ text i) (ptr-ref (str->ptr text) i 1)))

; How many bytes follow the lead byte B, or 0 when B leads nothing.
(def %follow
  (fn (_ b)
    (match ((< b 194) 0) ((< b 224) 1) ((< b 240) 2) ((< b 245) 3) (#t 0))))

; Whether C may be the byte after the lead byte B: a continuation byte,
; within the bounds that keep out the long forms, the surrogates and
; what is past U+10FFFF.
(def %second?
  (fn (_ b c)
    (match
      ((= b 224) (if (< 159 c) (< c 192) #f))
      ((= b 237) (if (< 127 c) (< c 160) #f))
      ((= b 240) (if (< 143 c) (< c 192) #f))
      ((= b 244) (if (< 127 c) (< c 144) #f))
      (#t (if (< 127 c) (< c 192) #f)))))

; The sequence at byte I of TEXT, N bytes long: its length when it is a
; whole character, 0 when it is not one, and -1 when the text ends
; inside what may be one.
(def %sequence
  (fn (_ text i n)
    (def b (%byte text i))
    (def need (%follow b))
    ((fn (self k)
       (match
         ((= need 0) 0)
         ((< need k) (+ need 1))
         ((= (+ i k) n) -1)
         ((if (= k 1) (%second? b (%byte text (+ i k)))
            ((fn (_ c) (if (< 127 c) (< c 192) #f)) (%byte text (+ i k))))
           (self (+ k 1)))
         (#t 0)))
     1)))

; The first byte of 128 or more in TEXT at or after byte I, or N.
(def %next-high
  (fn (_ text i)
    (+ i (ptr-call %c-strcspn (int->ptr (+ (ptr->int (str->ptr text)) i)) (str->ptr %high)))))

; TEXT as UTF-8: (CLEAN . LEFT).  A byte that is no part of a character
; is U+FFFD in CLEAN.  LEFT is the start of a character the text ends
; inside, for the next read to finish, or "" -- always "" when LAST,
; where a cut character is U+FFFD as well.
(def cast-repair
  (fn (_ text last)
    (def n (str-byte-len text))
    ((fn (self from i acc)
       (def j (if (< i n) (%next-high text i) n))
       (def run (fn (_ to) (pair (str-byte-sub text from (- to from)) acc)))
       (def done (fn (_ parts left) (pair (Str8 join "" (List reverse parts)) left)))
       (if (= j n) (done (run n) "")
         ((fn (_ len)
            (match
              ((< 0 len) (self from (+ j len) acc))
              ((if (= len -1) (not last) #f) (done (run j) (str-byte-sub text j (- n j))))
              ((= len -1) (done (pair %replacement (run j)) ""))
              (#t (self (+ j 1) (+ j 1) (pair %replacement (run j))))))
          (%sequence text j n))))
     0 0 ())))

; --- output -----------------------------------------------------------------

; The event lines for N bytes of output at the address P, a NUL after
; them, at MICROS: (LINES . LEFT).  LEFT is what cast-repair leaves, to
; be given as LEFT with the next bytes.
(def cast-output
  (fn (_ micros p n left)
    ((fn (self off left acc)
       (def piece (str-append left (ptr->str (int->ptr (+ p off)))))
       (def end (+ off (- (str-byte-len piece) (str-byte-len left))))
       (def fixed (cast-repair piece (< end n)))
       (def lines (if (str=? (first fixed) "") acc (pair (cast-event micros "o" (first fixed)) acc)))
       (if (< end n)
         (self (+ end 1) "" (pair (Str8 append "[" (cast-time micros) ", \"o\", \"\\u0000\"]\n") lines))
         (pair (Str8 join "" (List reverse lines)) (rest fixed))))
     0 left ())))

; --- reading ----------------------------------------------------------------

; A header line as (VERSION COLS ROWS), or nil when it is not the header
; of a recording this reads.
(def cast-read-header
  (fn (_ line)
    (def d (guard (_ ()) (Json parse line)))
    (def version (if (Dict dict? d) (d get "version") ()))
    (def term (if (if (Dict dict? d) (Dict dict? (d get "term")) #f) (d get "term") ()))
    (def size
      (match
        ((not (Num int? version)) ())
        ((= version 2) (pair (d get "width") (d get "height")))
        ((if (= version 3) (not (null? term)) #f) (pair (term get "cols") (term get "rows")))
        (#t ())))
    (if (if (null? size) #f (if (Num int? (first size)) (Num int? (rest size)) #f))
      (list version (first size) (rest size))
      ())))

; Seconds, as Json read them, in microseconds.
(def %micros
  (fn (_ seconds)
    (if (Num int? seconds) (* seconds 1000000)
      (Float ->int (Float round (Float * seconds 1000000))))))

; An event line as (MICROS CODE TEXT), or nil for a blank line, a
; comment and a line that is no event.
(def cast-read-event
  (fn (_ line)
    (def e (if (if (str=? line "") #t (str=? (str-byte-sub line 0 1) "#")) ()
             (guard (_ ()) (Json parse line))))
    (guard (_ ())
      (if (if (Dict dict? e) #f (if (pair? e) (= 3 (List length e)) #f))
        (if (if (str? (List ref 1 e)) (str? (List ref 2 e)) #f)
          (list (%micros (first e)) (List ref 1 e) (List ref 2 e))
          ())
        ()))))

(provide cast/format cast-resolve! cast-time cast-header cast-event cast-repair cast-output
  cast-read-header cast-read-event)
