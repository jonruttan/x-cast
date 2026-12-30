; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/look.x -- what a picture of a recording is drawn with
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The colours a picture has no page to ask for, and how long it holds
; its last frame: what the animated SVG (cast/svg) and the GIF
; (cast/gif) share.
(module cast/look)

(import x/core/doors str->ptr ptr-ref)

; The terminal's own colours, and the sixteen named: xterm's.
(def cast-fg "#e5e5e5")
(def cast-bg "#000000")
(def %NAMED
  (list "#000000" "#cd0000" "#00cd00" "#cdcd00" "#0000ee" "#cd00cd" "#00cdcd" "#e5e5e5"
        "#7f7f7f" "#ff0000" "#00ff00" "#ffff00" "#5c5cff" "#ff00ff" "#00ffff" "#ffffff"))

; How long the last frame is held before the picture starts again, in
; milliseconds.
(def cast-hold 2000)

; A style's colour as "#rrggbb": nil for the terminal's own, one of the
; sixteen named by its number, any other as it is.
(def cast-paint (fn (_ c) (match ((null? c) ()) ((str? c) c) (#t (List ref c %NAMED)))))

; The hex digit that is the byte B, either case.
(def %digit (fn (_ b) (if (< b 58) (- b 48) (- (| b 32) 87))))

; "#rrggbb" as (R G B).
(def cast-rgb
  (fn (_ text)
    (def at (fn (_ i) (+ (* 16 (%digit (ptr-ref (str->ptr text) i 1))) (%digit (ptr-ref (str->ptr text) (+ i 1) 1)))))
    (list (at 1) (at 3) (at 5))))

(provide cast/look cast-fg cast-bg cast-hold cast-paint cast-rgb)
