; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/num.x -- numbers to and from text
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The conversion and its types are fetched once, as the file loads: a
; fetch in the call costs more than the conversion, and every event
; written carries a time.
(module cast/num)

(import x/core/doors str-byte-len str-byte-sub str-append)

(def %convert (prim-ref (lit convert) (lit to)))
(def %STRING (Type named STRING))
(def %INTEGER (Type named INTEGER))

(def cast-num (fn (_ n) (%convert n %STRING 10)))

; Whether TEXT from byte I on is digits only.
(def %digits?
  (fn (self text i)
    (match
      ((= i (str-byte-len text)) #t)
      ((null? (Str8 index-of (str-byte-sub text i 1) "0123456789")) #f)
      (#t (self text (+ i 1))))))

; TEXT, digits only, as a number; nil when it is anything else.
(def cast-int
  (fn (_ text)
    (if (if (= 0 (str-byte-len text)) #t (not (%digits? text 0))) ()
      (guard (_ ()) (%convert text %INTEGER 10)))))

; DIGITS cut or filled with zeros to N of them.
(def %fill
  (fn (_ digits n)
    (def have (str-byte-len digits))
    (if (< have n)
      (str-append digits (str-byte-sub "000000" 0 (- n have)))
      (str-byte-sub digits 0 n))))

; The byte TEXT's first "." is at, or nil.
(def %dot
  (fn (self text i)
    (match
      ((= i (str-byte-len text)) ())
      ((str=? (str-byte-sub text i 1) ".") i)
      (#t (self text (+ i 1))))))

; A decimal as a whole number of its 10^-PLACES parts, PLACES at most 6:
; "1.5" in thousandths is 1500.  Digits past PLACES are dropped.  Nil
; when TEXT is not digits with at most one point among them.
(def cast-decimal
  (fn (_ text places)
    (def dot (%dot text 0))
    (def whole (if (null? dot) text (str-byte-sub text 0 dot)))
    (def part (if (null? dot) "" (str-byte-sub text (+ dot 1) (- (str-byte-len text) (+ dot 1)))))
    (def w (cast-int (if (if (str=? whole "") (not (str=? part "")) #f) "0" whole)))
    (def p (cast-int (%fill part places)))
    (def scale (cast-int (str-append "1" (%fill "" places))))
    (if (if (null? w) #t (null? p)) () (+ (* w scale) p))))

; N as text of at least WIDTH digits, zeros leading.
(def cast-pad
  (fn (_ n width)
    (def digits (cast-num n))
    (def have (str-byte-len digits))
    (if (< have width) (str-append (str-byte-sub "000000" 0 (- width have)) digits) digits)))


; Two whole numbers with SEP between them, "80x24" or "3,7", as (A . B);
; nil when TEXT is anything else.
(def cast-pair
  (fn (_ sep text)
    (def at (Str8 index-of sep text))
    (def a (if (null? at) () (cast-int (str-byte-sub text 0 at))))
    (def b (if (null? at) () (cast-int (str-byte-sub text (+ at 1) (- (str-byte-len text) (+ at 1))))))
    (if (if (null? a) #t (null? b)) () (pair a b))))
(provide cast/num cast-num cast-int cast-decimal cast-pad cast-pair)
