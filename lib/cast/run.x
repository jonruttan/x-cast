; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/run.x -- the entry
;
; @description `x -l cast -- COMMAND [OPTIONS] FILE`
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
(module cast/run)
(import cast/cli cast-main)

(set! %lang-name "cast")
(set! %repl-prompt "cast> ")

; The flags x-os's launcher passes ahead of the operands, the engine's
; and not the program's.
(def %engine-flag?
  (fn (_ a) (List any? (fn (_ f) (str=? a f)) (list "--batch" "--quiet" "--no-color"))))
(def %operands
  (fn (self l) (if (if (null? l) #f (%engine-flag? (first l))) (self (rest l)) l)))

(def main
  (fn (_) (Sys exit (cast-main (%operands (rest (Sys args (lit program))))))))

(provide cast/run main)
