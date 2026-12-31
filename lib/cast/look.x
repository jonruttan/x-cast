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

; A palette is (NAME FG BG NAMED): the terminal's own two colours, and
; the sixteen named.
;
; xterm's, as xterm draws them.
(def %XTERM
  (list "xterm" "#e5e5e5" "#000000"
    (list "#000000" "#cd0000" "#00cd00" "#cdcd00" "#0000ee" "#cd00cd" "#00cdcd" "#e5e5e5"
          "#7f7f7f" "#ff0000" "#00ff00" "#ffff00" "#5c5cff" "#ff00ff" "#00ffff" "#ffffff")))

; xterm's made to be read on its black.  A colour whose contrast with
; the background is under 4.5 to 1, what WCAG 2 asks of text, is mixed
; toward white by the fewest thirty-seconds that bring it there: red,
; blue, magenta and bright blue.  Black, which is the background, and
; the twelve that were there already are xterm's.
(def %HARMONISED
  (list "harmonised" "#e5e5e5" "#000000"
    (list "#000000" "#d83838" "#00cd00" "#cdcd00" "#6868f5" "#cf08cf" "#00cdcd" "#e5e5e5"
          "#7f7f7f" "#ff0000" "#00ff00" "#ffff00" "#6161ff" "#ff00ff" "#00ffff" "#ffffff")))

; The palettes, the first the one a picture has unless another is asked
; for.
(def %PALETTES (list %HARMONISED %XTERM))
(def cast-palettes (fn (_) (List map first %PALETTES)))

; The palette named NAME: (NAME FG BG NAMED), or nil.
(def cast-palette (fn (_ name) (List find (fn (_ p) (str=? (first p) name)) %PALETTES)))

; The palette pictures are drawn with, and the one named NAME made it:
; #f when there is none of that name.
(def %in-use (pair %HARMONISED ()))
(def cast-palette!
  (fn (_ name)
    ((fn (_ p) (if (null? p) #f (do (%set-first! %in-use p) #t))) (cast-palette name))))

; The terminal's own colours.
(def cast-fg (fn (_) (List ref 1 (first %in-use))))
(def cast-bg (fn (_) (List ref 2 (first %in-use))))

; How long the last frame is held before the picture starts again, in
; milliseconds.
(def cast-hold 2000)

; A style's colour as "#rrggbb": nil for the terminal's own, one of the
; sixteen named by its number, any other as it is.
(def cast-paint
  (fn (_ c) (match ((null? c) ()) ((str? c) c) (#t (List ref c (List ref 3 (first %in-use)))))))

; The hex digit that is the byte B, either case.
(def %digit (fn (_ b) (if (< b 58) (- b 48) (- (| b 32) 87))))

; "#rrggbb" as (R G B).
(def cast-rgb
  (fn (_ text)
    (def at (fn (_ i) (+ (* 16 (%digit (ptr-ref (str->ptr text) i 1))) (%digit (ptr-ref (str->ptr text) (+ i 1) 1)))))
    (list (at 1) (at 3) (at 5))))

(provide cast/look cast-fg cast-bg cast-hold cast-paint cast-rgb cast-palette cast-palette! cast-palettes)
