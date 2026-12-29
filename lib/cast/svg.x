; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/svg.x -- a recording as an animated picture
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; An SVG file that plays by itself, for a place that runs no script: a
; README shown on a code host, where the picture is an image.  It is
; animated by CSS alone.
;
; Each time a row changes, the row as it then is becomes a group of the
; picture: a text element a run, and a rectangle behind a run with a
; background.  A group is hidden but from the moment its row took that
; form to the moment it changed again, which its keyframes say as parts
; of the whole length; so the picture holds each form of each row once,
; and nothing is drawn twice.  The cursor is one rectangle moved by
; keyframes.  The picture plays, holds its last frame, and starts again.
;
; Lengths are in units of a tenth of the text's height: a cell is 6 by
; 13, the 0.6 em a character of the common monospace faces advances and
; the player's line of 1.3.  Each run is given its length in cells
; (textLength), so the columns hold in any face.  Blanks are kept by
; white-space: pre, and by xml:space where a reader knows only that.
; The picture keeps the size the recording began at: rows a later size
; adds are not drawn.
(module cast/svg)

(import x/core/doors str->ptr ptr-ref str-byte-len str-byte-sub str-append)
(import vt/width char-width)
(import cast/num cast-num cast-pad)
(import cast/frames cast-style)

(def %W 6) (def %H 13) (def %ASCENT 10) (def %PAD 6)

; How long the last frame is held before the picture starts again, in
; milliseconds.
(def %HOLD 2000)

; The terminal's own colours, and the sixteen named: xterm's.
(def %FG "#e5e5e5")
(def %BG "#000000")
(def %NAMED
  (list "#000000" "#cd0000" "#00cd00" "#cdcd00" "#0000ee" "#cd00cd" "#00cdcd" "#e5e5e5"
        "#7f7f7f" "#ff0000" "#00ff00" "#ffff00" "#5c5cff" "#ff00ff" "#00ffff" "#ffffff"))

(def %byte (fn (_ text i) (ptr-ref (str->ptr text) i 1)))
(def %on? (fn (_ flags bit) (= bit (& flags bit))))

; --- text -------------------------------------------------------------------

; How many cells TEXT, which is UTF-8, takes.
(def %cells
  (fn (_ text)
    (def n (str-byte-len text))
    (def more (fn (_ i) (& (%byte text i) 63)))
    ((fn (self i cells)
       (if (< i n)
         ((fn (_ b)
            (match
              ((< b 128) (self (+ i 1) (+ cells 1)))
              ((< b 224) (self (+ i 2) (+ cells (char-width (+ (* (& b 31) 64) (more (+ i 1)))))))
              ((< b 240)
                (self (+ i 3)
                  (+ cells (char-width (+ (* (& b 15) 4096) (+ (* (more (+ i 1)) 64) (more (+ i 2))))))))
              (#t
                (self (+ i 4)
                  (+ cells
                    (char-width
                      (+ (* (& b 7) 262144)
                         (+ (* (more (+ i 1)) 4096) (+ (* (more (+ i 2)) 64) (more (+ i 3)))))))))))
          (%byte text i))
         cells))
     0 0)))

(def %blank?
  (fn (_ text)
    ((fn (self i) (if (< i (str-byte-len text)) (if (= (%byte text i) 32) (self (+ i 1)) #f) #t)) 0)))

; TEXT as an element's content.
(def %escape
  (fn (_ text)
    ((fn (_ t) (if (null? (Str8 index-of "<" t)) t (Str8 replace "<" "&lt;" t)))
     (if (null? (Str8 index-of "&" text)) text (Str8 replace "&" "&amp;" text)))))

; --- styles -----------------------------------------------------------------

(def %paint (fn (_ c) (match ((null? c) ()) ((str? c) c) (#t (List ref c %NAMED)))))

; How the style with the SGR parameters PARAMS is drawn: (BACK ATTRS
; HIDDEN), the fill of the rectangle behind it or nil, its text
; element's attributes, and whether its text is not drawn.
(def %look
  (fn (_ params)
    (def s (cast-style params))
    (def flags (first s))
    (def fg (%paint (List ref 1 s)))
    (def bg (%paint (List ref 2 s)))
    (def fill (if (%on? flags 32) (if (null? bg) %BG bg) fg))
    (def lines
      (Str8 join " "
        (List filter (fn (_ l) (not (str=? l "")))
          (list (if (%on? flags 8) "underline" "") (if (%on? flags 128) "line-through" "")))))
    (list (if (%on? flags 32) (if (null? fg) %FG fg) bg)
      (Str8 append
        (if (null? fill) "" (Str8 append " fill=\"" fill "\""))
        (if (%on? flags 1) " font-weight=\"bold\"" "")
        (if (%on? flags 2) " opacity=\"0.6\"" "")
        (if (%on? flags 4) " font-style=\"italic\"" "")
        (if (str=? lines "") "" (Str8 append " text-decoration=\"" lines "\"")))
      (%on? flags 64))))

; The look of PARAMS, from LOOKS, a cell of those met, or made.
(def %look!
  (fn (_ looks params)
    (def hit (List find (fn (_ e) (str=? (first e) params)) (first looks)))
    (if (null? hit)
      ((fn (_ look) (%set-first! looks (pair (pair params look) (first looks))) look) (%look params))
      (rest hit))))

; --- rows -------------------------------------------------------------------

; A run of CELLS cells at COL of ROW: a rectangle when it has a
; background, and its text unless it is blank or hidden.
(def %run
  (fn (_ look row col cells text)
    (Str8 append
      (if (null? (first look)) ""
        (Str8 append "<rect x=\"" (cast-num (* col %W)) "\" y=\"" (cast-num (* row %H))
          "\" width=\"" (cast-num (* cells %W)) "\" height=\"" (cast-num %H)
          "\" fill=\"" (first look) "\"/>"))
      (if (if (List ref 2 look) #t (%blank? text)) ""
        (Str8 append "<text x=\"" (cast-num (* col %W)) "\" y=\"" (cast-num (+ (* row %H) %ASCENT))
          "\" textLength=\"" (cast-num (* cells %W)) "\"" (List ref 1 look) ">" (%escape text)
          "</text>")))))

; ROW drawn from RUNS, each (PARAMS . TEXT): "" for a blank row.
(def cast-svg-row
  (fn (_ looks row runs)
    ((fn (self runs col acc)
       (if (null? runs) (Str8 join "" (List reverse acc))
         ((fn (_ cells)
            (self (rest runs) (+ col cells)
              (pair (%run (%look! looks (first (first runs))) row col cells (rest (first runs))) acc)))
          (%cells (rest (first runs))))))
     runs 0 ())))

; --- time -------------------------------------------------------------------

; MILLIS of TOTAL as a keyframe's place, to four places.
(def cast-svg-percent
  (fn (_ millis total)
    ((fn (_ n) (Str8 append (cast-num (/ n 10000)) "." (cast-pad (% n 10000) 4) "%"))
     (/ (* millis 1000000) total))))

; A form of a row, (START END BODY), as its keyframes and its group, N
; its number: (KEYFRAMES . GROUP).  END is nil for the form the row has
; at the end, which is also what a reader who asks for no motion sees.
(def %form
  (fn (_ n form total)
    (def name (str-append "k" (cast-num n)))
    (def end (List ref 1 form))
    (pair
      (Str8 append "@keyframes " name "{" (cast-svg-percent (first form) total) "{visibility:visible}"
        (if (null? end) "" (Str8 append (cast-svg-percent end total) "{visibility:hidden}"))
        "}")
      (Str8 append "<g class=\"" (if (null? end) "r e" "r") "\" style=\"animation-name:" name "\">"
        (List ref 2 form) "</g>\n"))))

; The cursor's keyframe at MILLIS: where it is, or that it is hidden.
(def %cursor
  (fn (_ millis cursor total)
    (Str8 append (cast-svg-percent millis total)
      (if (null? cursor) "{visibility:hidden}"
        (Str8 append "{visibility:visible;transform:translate(" (cast-num (* (rest cursor) %W)) "px,"
          (cast-num (* (first cursor) %H)) "px)}")))))

; --- the picture ------------------------------------------------------------

; A sink for cast-render that writes an animated SVG.  Nothing can be
; written before the end, where the length the keyframes are parts of
; is known: HEAD and FRAME answer "" and TAIL the picture.
;
; ALIVE is each row's form now, (ROW START BODY); DONE the forms that
; ended, the last first; MOVES the cursor's keyframes' (MILLIS .
; CURSOR), the last first.
(def cast-svg-sink
  (fn (_)
    (def size (list 0 0))
    (def looks (list ()))
    (def alive (list ()))
    (def done (list ()))
    (def moves (list ()))
    ; ROW takes the form RUNS at MILLIS: the form it had ends.
    (def change!
      (fn (_ millis row runs)
        (def was (List find (fn (_ a) (= (first a) row)) (first alive)))
        (unless (if (null? was) #t (str=? (List ref 2 was) ""))
          (%set-first! done (pair (list (List ref 1 was) millis (List ref 2 was)) (first done))))
        (%set-first! alive
          (pair (list row millis (cast-svg-row looks row runs))
            (List filter (fn (_ a) (not (= (first a) row))) (first alive))))))
    (list
      (fn (_ cols rows) (%set-first! size cols) (%set-first! (rest size) rows) "")
      (fn (_ millis cursor rows resized)
        (List for-each (fn (_ r) (when (< (first r) (List ref 1 size)) (change! millis (first r) (rest r)))) rows)
        (%set-first! moves (pair (pair millis cursor) (first moves)))
        "")
      (fn (_ millis)
        (def total (+ millis %HOLD))
        (def width (+ (* (first size) %W) (* 2 %PAD)))
        (def height (+ (* (List ref 1 size) %H) (* 2 %PAD)))
        (def forms
          (List append (List reverse (first done))
            (List map (fn (_ a) (list (List ref 1 a) () (List ref 2 a)))
              (List filter (fn (_ a) (not (str=? (List ref 2 a) ""))) (List reverse (first alive))))))
        (def drawn
          ((fn (self n forms acc)
             (if (null? forms) (List reverse acc)
               (self (+ n 1) (rest forms) (pair (%form n (first forms) total) acc))))
           0 forms ()))
        (Str8 append
          "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 " (cast-num width) " " (cast-num height)
          "\" width=\"" (cast-num (/ (* width 14) 10)) "\" height=\"" (cast-num (/ (* height 14) 10))
          "\" font-family=\"ui-monospace,SFMono-Regular,Menlo,Consolas,'Liberation Mono',monospace\""
          " font-size=\"10\" fill=\"" %FG "\" xml:space=\"preserve\">\n<style>"
          ".r,.c{animation-duration:" (cast-num (/ total 1000)) "." (cast-pad (% total 1000) 3)
          "s;animation-timing-function:step-end;animation-iteration-count:infinite}"
          "text{white-space:pre}.r{visibility:hidden}.c{animation-name:c}"
          "@media (prefers-reduced-motion:reduce){.r,.c{animation:none}.e{visibility:visible}.c{visibility:hidden}}\n"
          "@keyframes c{"
          (Str8 join "" (List map (fn (_ m) (%cursor (first m) (rest m) total)) (List reverse (first moves))))
          "}\n"
          (Str8 join "\n" (List map (fn (_ d) (first d)) drawn))
          "</style>\n<rect width=\"100%\" height=\"100%\" rx=\"4\" fill=\"" %BG "\"/>\n"
          "<g transform=\"translate(" (cast-num %PAD) "," (cast-num %PAD) ")\">\n"
          (Str8 join "" (List map (fn (_ d) (rest d)) drawn))
          "<rect class=\"c\" width=\"" (cast-num %W) "\" height=\"" (cast-num %H) "\" fill=\"" %FG
          "\" opacity=\"0.6\"/>\n</g>\n</svg>\n")))))

(provide cast/svg cast-svg-sink cast-svg-row cast-svg-percent)
