; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/edit.x -- a recording with other times
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A recording written again with its start and its end cut, its waits
; capped and its pace changed: what play does with -s and -i, kept in a
; file.
;
; Only an event's time is written anew.  The header line and the rest
; of each event line are the file's own bytes, so the copy is of the
; version the file is, and a text is escaped as it was.
;
; A cut start is not dropped: the screen at the cut is the work of what
; was written before it.  Its output and its new sizes are kept, all at
; time 0, and its other events are left out.  Events past a cut end are
; left out, the exit status among them.
(module cast/edit)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/collect collect-ticks!)
(import x/core/doors str-byte-len str-byte-sub str-append)
(import cast/format cast-time cast-read-header cast-read-event)
(import cast/lines cast-reader cast-line!)
(import cast/play cast-gap)

; The event line LINE with MICROS as its time, a newline after it.
(def cast-retime
  (fn (_ line micros)
    (def at (Str8 index-of "," line))
    (Str8 append "[" (cast-time micros) (str-byte-sub line at (- (str-byte-len line) at)) "\n")))

; Whether an event of CODE makes the screen what it is.
(def %screen? (fn (_ code) (if (str=? code "o") #t (str=? code "r"))))

; The recording at PATH written to OUT.  FROM and TO are the times kept
; between, in microseconds of the recording, TO nil for its end; IDLE
; the longest wait, or nil; SPEED in thousandths, 1000 its own pace.
; Answers 0, or a message when PATH is no recording.
(def cast-edit
  (fn (_ path out from to idle speed)
    (def fd (File open path (lit rdonly)))
    (def r (if (< fd 0) () (cast-reader fd)))
    (def first-line (if (null? r) () (cast-line! r)))
    (def head (if (null? first-line) () (cast-read-header first-line)))
    (def relative (if (null? head) #f (= (first head) 3)))
    (def answer
      (match
        ((< fd 0) (str-append path ": cannot be read"))
        ((null? head) (str-append path ": not a recording"))
        (#t
          (do (Sys fd-write out (str-append first-line "\n"))
              ; AT is the recording's time at the last event read, WAS
              ; its time at the last event kept, NEW that event's time
              ; in the copy.
              ((fn (self at was new)
                 (def line (cast-line! r))
                 (collect-ticks! (if (null? line) 1 (+ 1 (str-byte-len line))))
                 (def e (if (null? line) () (cast-read-event line)))
                 (def time (if (null? e) at (if relative (+ at (first e)) (first e))))
                 (match
                   ((null? line) 0)
                   ((null? e) (self at was new))
                   ((if (null? to) #f (< to time)) 0)
                   ((< time from)
                     (do (when (%screen? (List ref 1 e)) (Sys fd-write out (cast-retime line 0)))
                         (self time was new)))
                   (#t
                     ((fn (_ next)
                        (Sys fd-write out (cast-retime line (if relative (- next new) next)))
                        (self time time next))
                      (+ new (cast-gap (- time was) idle speed))))))
               0 from 0)))))
    (unless (< fd 0) (File close fd))
    answer))

(provide cast/edit cast-edit cast-retime)
