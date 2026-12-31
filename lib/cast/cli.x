; # x-cast -- terminal recording and playback on x-lang
;
; ## lib/cast/cli.x -- the command line, and the terminal
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
;   x -l cast -- rec [-c LINE] [--script SCRIPT] [--size COLSxROWS] [--overwrite] FILE
;   x -l cast -- play [-s SPEED] [-i SECONDS] FILE
;   x -l cast -- cat FILE
;   x -l cast -- pipe [--size COLSxROWS] [--snapshot LINE] [--cursor COL,ROW] FILE
;   x -l cast -- render [-i SECONDS] [-o OUT] [--page | --svg | --gif] FILE
;   x -l cast -- edit [--from SECONDS] [--to SECONDS] [-s SPEED] [-i SECONDS] [-o OUT] FILE
;
; rec takes the terminal raw while the program runs, so every key goes
; to the program, and gives it back as it was.  play takes it raw only
; to read its own keys.  Neither needs one: with no terminal, rec runs
; the program with no input on 80 columns by 24 rows, and play reads no
; keys.
;
; rec --script takes its keys from a file of steps (cast/script) and
; leaves the terminal's alone; --size is then the size recorded at.
;
; On a terminal rec says that it has begun and how it is ended, and that
; it has ended: the recorded shell's prompt is the one before it over
; again, and shows neither.  Both lines go to the terminal alone and are
; no part of the recording.
;
; pipe records what is piped to it, as tmux's pipe-pane pipes a pane
; (cast/pipe).
;
; render writes a frame file (cast/frames), which web/cast-player.js
; plays in a page; --page writes the page as well, the player and its
; stylesheet inside it; --svg writes an animated picture instead, which
; plays where no script runs (cast/svg); --gif writes an animated GIF,
; its text drawn here (cast/gif), which is loaded when first asked for.
;
; edit writes the recording again with other times (cast/edit): its
; start and end cut, its waits capped, its pace changed.
(module cast/cli)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/opts)
(import x/repl/term)
(import x/sys/bundle)
(import x/sys/proc)
(import x/core/doors str-byte-len str-byte-sub)
(import cast/num cast-num cast-decimal cast-pair)
(import cast/rec cast-rec)
(import cast/script cast-script cast-script-begin)
(import cast/play cast-play)
(import cast/pipe cast-pipe cast-snapshot)
(import cast/render cast-render)
(import cast/frames cast-frames-sink)
(import cast/svg cast-svg-sink)
(import cast/edit cast-edit)
(import cast/look cast-palette cast-palette! cast-palettes)

(def cast-version "0.1.0")

(def cast-options
  (Opts declare "x -l cast --" "COMMAND [OPTIONS] FILE"
    "Record a terminal session, replay it, and render it for a web page."
    (list (Opts text "Commands:")
          (Opts text "\trec FILE\t\t\tRecord the shell, or a command, to FILE")
          (Opts text "\tplay FILE\t\t\tReplay FILE at the pace it was recorded")
          (Opts text "\tcat FILE\t\t\tWrite what FILE recorded, with no waits")
          (Opts text "\tpipe FILE\t\t\tRecord what is piped in to FILE")
          (Opts text "\trender FILE\t\t\tWrite FILE as frames a page plays")
          (Opts text "\tedit FILE\t\t\tWrite FILE again with other times")
          (Opts text "")
          (Opts text "Options:")
          (Opts arg "-c" "--command" "LINE" "rec: run LINE with sh -c, not the shell")
          (Opts arg "--script" "SCRIPT" "rec: type the keys SCRIPT lists")
          (Opts flag "--overwrite" "rec, pipe: write over an existing FILE")
          (Opts flag "--render" "rec: write the frames a page plays as well")
          (Opts arg "--size" "COLSxROWS" "rec --script, pipe: the terminal's size")
          (Opts arg "--snapshot" "LINE" "pipe: sh -c LINE prints the starting screen")
          (Opts arg "--cursor" "COL,ROW" "pipe: cursor after --snapshot, from 0")
          (Opts arg "-s" "--speed" "SPEED" "play, edit: SPEED times the pace (default 1)")
          (Opts arg "-i" "--idle-time-limit" "SECONDS" "play, render, edit: longest wait, in seconds")
          (Opts arg "-o" "--output" "OUT" "render, edit: write to OUT, not standard output")
          (Opts arg "--from" "SECONDS" "edit: begin at SECONDS of the recording")
          (Opts arg "--to" "SECONDS" "edit: end at SECONDS of the recording")
          (Opts flag "--page" "render: write a page that plays the frames")
          (Opts flag "--svg" "render: write an animated SVG picture")
          (Opts flag "--gif" "render: write an animated GIF")
          (Opts arg "--palette" "NAME" "render --page, --svg, --gif: harmonised or xterm")
          (Opts flag "-V" "--version" "Print the version and exit")
          (Opts flag "-h" "--help" "Print this help and exit"))
    (pair (lit help) #f)))

(def %say (fn (_ fd text) (Sys fd-write fd text)))
(def %refuse (fn (_ text) (%say 2 (Str8 append "x-cast: " text "\n")) 2))
(def %fail (fn (_ text) (%say 2 (Str8 append "x-cast: " text "\n")) 1))

; The terminal, where there is one: the launcher parks it on descriptor
; 3 while the program's text holds 0, and it is taken back.  Answers
; whether 0 and 1 are a terminal.
(def %terminal!
  (fn (_)
    (guard (_ ()) (when (Sys isatty 3) (do (Sys dup2 3 0) (Sys close 3))))
    (if (Term tty? 0) (Sys isatty 1) #f)))

; The script at PATH read: (() . STATE) to record with, or (MESSAGE)
; when it cannot be read or a line of it is no step.
(def %script
  (fn (_ path)
    (def text (guard (_ ()) (File read-all path)))
    (def read (if (null? text) () (cast-script text)))
    (match
      ((null? text) (pair (Str8 append path ": cannot be read") ()))
      ((not (null? (first read)))
        (pair (Str8 append path ": line " (cast-num (first read)) ": not a step") ()))
      (#t (pair () (cast-script-begin (rest read)))))))

; Where the frames of the recording at PATH go when it is rendered as it
; is recorded: beside it, ".frames.json" in the place of a last ".cast",
; or after the name when it has none.
(def cast-frames-path
  (fn (_ path)
    (def n (str-byte-len path))
    (def stem
      (if (if (< n 5) #f (str=? (str-byte-sub path (- n 5) 5) ".cast")) (str-byte-sub path 0 (- n 5)) path))
    (Str8 append stem ".frames.json")))

; The recording at PATH rendered to the frame file beside it, after a
; recording that ended with STATUS: the status, or 1 when the frames
; cannot be written.
(def %render-beside
  (fn (_ path idle status)
    (def to (cast-frames-path path))
    (def out (File open to (list (lit wronly) (lit creat) (lit trunc))))
    (def answer
      (if (< out 0) (Str8 append to ": cannot be written")
        (guard (_ "the render failed") (cast-render path out idle (cast-frames-sink "" "")))))
    (unless (< out 0) (File close out))
    (if (str? answer) (%fail answer) status)))

; The program recorded to PATH.  With a script the keys are the
; script's and the terminal's are left alone; SIZE is the size asked
; for, or nil for the terminal's.  -c's line is run and not written to
; the header: a recording is published, and the line names the paths
; of the machine it was made on.  With --render a recording that was
; made is rendered beside itself, its gaps cut to IDLE.
(def %rec
  (fn (_ opts path size idle)
    (def command (Opts value opts "-c"))
    (def shell ((fn (_ s) (if (null? s) "/bin/sh" s)) (Sys getenv "SHELL")))
    (def script ((fn (_ s) (if (null? s) (pair () ()) (%script s))) (Opts value opts "--script")))
    (def scripted (not (null? (rest script))))
    (match
      ((if (File exists? path) (not (Opts on? opts "--overwrite")) #f)
        (%fail (Str8 append path " is there already: --overwrite writes over it")))
      ((not (null? (first script))) (%fail (first script)))
      (#t
        (do (def tty (%terminal!))
            (def told (if tty (not scripted) #f))
            (when told
              (%say 2 (Str8 append "x-cast: recording to " path
                        (if (null? command) ": exit the shell to end it\r\n" "\r\n"))))
            (def token (if (if tty (not scripted) #f) (Term raw! 0) ()))
            (def answer
              (guard (_ ())
                (cast-rec path (if (null? command) shell "/bin/sh")
                  (if (null? command) () (list "-c" command))
                  () (Sys now) (if (if tty (not scripted) #f) 0 -1) 1
                  (match
                    ((if scripted (not (null? size)) #f) size)
                    (tty (Term window 0))
                    (#t (pair 80 24)))
                  (rest script))))
            (unless (null? token) (Term restore! 0 token))
            (when told (%say 2 (Str8 append "x-cast: recording ended: " path "\r\n")))
            (match
              ((null? answer) (%fail (Str8 append path ": cannot be recorded to")))
              ((not (null? (rest answer)))
                (%fail (Str8 append (Opts value opts "--script") ": line " (cast-num (rest answer))
                         ": what it waits for was not written")))
              ((Opts on? opts "--render") (%render-beside path idle (first answer)))
              (#t (first answer))))))))

(def %play
  (fn (_ path speed idle)
    (def tty (if (= speed 0) #f (%terminal!)))
    (def token (if tty (Term raw! 0) ()))
    (def answer (guard (_ "the replay failed") (cast-play path 1 speed idle (if tty 0 -1))))
    (unless (null? token) (Term restore! 0 token))
    (if (str? answer) (%fail answer) answer)))



; What is piped in recorded to PATH: the launcher keeps what it was
; started with as its input on descriptor 3.  The snapshot command's
; output, when one is given, is the first event.
(def %pipe
  (fn (_ opts path size cursor)
    (def command (Opts value opts "--snapshot"))
    (def piped (guard (_ #f) (not (Sys isatty 3))))
    (def shot
      (if (if (null? command) #t (not piped)) ""
        (guard (_ "") (rest (Proc capture (list "/bin/sh" "-c" command))))))
    (match
      ((if (File exists? path) (not (Opts on? opts "--overwrite")) #f)
        (%fail (Str8 append path " is there already: --overwrite writes over it")))
      ((not piped) (%fail "pipe: nothing is piped in"))
      (#t
        ((fn (_ status) (if (null? status) (%fail (Str8 append path ": cannot be recorded to")) status))
         (guard (_ ()) (cast-pipe path 3 (Sys now) size (cast-snapshot shot cursor))))))))
; A file the bundle ships under web/, as text.
(def %web (fn (_ name) (File read-all (Str8 append (Bundle root "cast") "/web/" name))))

; The palette named NAME as a rule that sets the player's colours, or ""
; for the first palette, which the stylesheet has already.
(def %palette-rule
  (fn (_ name)
    (def p (cast-palette name))
    (def named (List ref 3 p))
    (if (str=? name (first (cast-palettes))) ""
      (Str8 append ".x-cast {\n  --x-cast-fg: " (List ref 1 p) ";\n  --x-cast-bg: " (List ref 2 p) ";\n"
        (Str8 join ""
          (List map (fn (_ n) (Str8 append "  --x-cast-c" (cast-num n) ": " (List ref n named) ";\n"))
            (List range 0 16)))
        "}\n"))))

; What a page that holds a frame file has before it and after it: the
; stylesheet, and the player.  TITLE is the page's, and PALETTE the
; name of its colours.
(def %page-before
  (fn (_ title palette)
    (Str8 append "<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
      "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>"
      (Str8 replace "<" "&lt;" (Str8 replace "&" "&amp;" title))
      "</title>\n<style>\n" (%web "cast-player.css") (%palette-rule palette)
      "</style>\n</head>\n<body class=\"x-cast-page\">\n"
      "<div class=\"x-cast\"><script type=\"application/json\">\n")))
(def %page-after
  (fn (_)
    (Str8 append "</script></div>\n<script>\n" (%web "cast-player.js") "</script>\n</body>\n</html>\n")))

; PATH after its last "/".
(def %name
  (fn (_ path)
    ((fn (_ at) (if (null? at) path (str-byte-sub path (+ at 1) (- (str-byte-len path) (+ at 1)))))
     (Str8 last-index-of "/" path))))

; A GIF's sink.  The module draws text, with the graphics library: it
; is loaded here, by the first render that asks for a GIF.
(def %gif-sink
  (fn (_)
    (import cast/gif cast-gif-sink)
    (cast-gif-sink)))

; The recording at PATH rendered to -o's file, or to descriptor 1: a
; frame file, with --page a page that holds one and plays it, with
; --svg an animated picture, or with --gif an animated GIF.  PALETTE
; names the colours of those three.
(def %render
  (fn (_ opts path idle palette)
    (def to (Opts value opts "-o"))
    (def page (Opts on? opts "--page"))
    (cast-palette! palette)
    (def around
      (guard (_ ()) (if page (pair (%page-before (%name path) palette) (%page-after)) (pair "" ""))))
    (def out
      (match ((null? around) -1) ((null? to) 1)
             (#t (File open to (list (lit wronly) (lit creat) (lit trunc))))))
    (def answer
      (match
        ((null? around) "the player's files are not with the bundle")
        ((< out 0) (Str8 append to ": cannot be written"))
        (#t
          (guard (_ "the render failed")
            (cast-render path out idle
              (match
                ((Opts on? opts "--svg") (cast-svg-sink))
                ((Opts on? opts "--gif") (%gif-sink))
                (#t (cast-frames-sink (first around) (rest around)))))))))
    (unless (if (null? to) #t (< out 0)) (File close out))
    (if (str? answer) (%fail answer) answer)))

; The recording at PATH written again to -o's file, or to descriptor 1,
; with the times FROM, TO, IDLE and SPEED make of its own.  It is not
; written over itself: the copy would be begun before it was read.
(def %edit
  (fn (_ opts path from to idle speed)
    (def dest (Opts value opts "-o"))
    (def same (if (null? dest) #f (str=? dest path)))
    (def out
      (match (same -1) ((null? dest) 1)
             (#t (File open dest (list (lit wronly) (lit creat) (lit trunc))))))
    (def answer
      (match
        (same (Str8 append path ": cannot be written over itself"))
        ((< out 0) (Str8 append dest ": cannot be written"))
        (#t (guard (_ "the edit failed") (cast-edit path out from to idle speed)))))
    (unless (if (null? dest) #t (< out 0)) (File close out))
    (if (str? answer) (%fail answer) answer)))

; ARGS, the command line after the launcher's options: the exit status.
(def cast-main
  (fn (_ args)
    (def opts (Opts parse cast-options args))
    (def words (Opts operands opts))
    (def command (if (null? words) "" (first words)))
    (def path (if (if (null? words) #t (null? (rest words))) () (first (rest words))))
    (def speed (cast-decimal (Opts value opts "-s" "1") 3))
    (def idle ((fn (_ i) (if (null? i) () (cast-decimal i 6))) (Opts value opts "-i")))
    (def size ((fn (_ s) (if (null? s) () (if (if (< 0 (first s)) (< 0 (rest s)) #f) s ())))
               (cast-pair "x" (Opts value opts "--size" "80x24"))))
    (def cursor ((fn (_ c) (if (null? c) () (cast-pair "," c))) (Opts value opts "--cursor")))
    (def moment (fn (_ name) ((fn (_ t) (if (null? t) () (cast-decimal t 6))) (Opts value opts name))))
    (def palette (Opts value opts "--palette" (first (cast-palettes))))
    (def from (moment "--from"))
    (def to (moment "--to"))
    (match
      ((not (null? (Opts unknown opts)))
        (do (%refuse (Str8 append "no such option: " (Opts unknown opts)))
            (%say 2 (Opts usage cast-options))
            2))
      ((Opts on? opts "-h") (do (%say 1 (Opts usage cast-options)) 0))
      ((Opts on? opts "-V") (do (%say 1 (Str8 append "x-cast " cast-version "\n")) 0))
      ((null? (List find (fn (_ c) (str=? c command)) (list "rec" "play" "cat" "pipe" "render" "edit")))
        (do (%refuse (if (str=? command "") "no command" (Str8 append "no such command: " command)))
            (%say 2 (Opts usage cast-options))
            2))
      ((< 1 (List length (List filter (fn (_ f) (Opts on? opts f)) (list "--page" "--svg" "--gif"))))
        (%refuse "one of --page, --svg and --gif"))
      ((null? (cast-palette palette)) (%refuse (Str8 append "no such palette: " palette)))
      ((if (null? (Opts value opts "--palette")) #f
         (null? (List find (fn (_ f) (Opts on? opts f)) (list "--page" "--svg" "--gif"))))
        (%refuse "--palette: with --page, --svg or --gif"))
      ((null? path) (%refuse (Str8 append command ": no file")))
      ((not (null? (rest (rest words)))) (%refuse (Str8 append command ": one file")))
      ((if (null? speed) #t (= speed 0)) (%refuse (Str8 append "no such speed: " (Opts value opts "-s"))))
      ((if (null? (Opts value opts "-i")) #f (null? idle))
        (%refuse (Str8 append "no such time: " (Opts value opts "-i"))))
      ((if (null? (Opts value opts "--from")) #f (null? from))
        (%refuse (Str8 append "no such time: " (Opts value opts "--from"))))
      ((if (null? (Opts value opts "--to")) #f (null? to))
        (%refuse (Str8 append "no such time: " (Opts value opts "--to"))))
      ((if (if (null? from) #t (null? to)) #f (< to from)) (%refuse "--to is before --from"))
      ((null? size) (%refuse (Str8 append "no such size: " (Opts value opts "--size"))))
      ((if (null? (Opts value opts "--cursor")) #f (null? cursor))
        (%refuse (Str8 append "no such place: " (Opts value opts "--cursor"))))
      ((str=? command "rec") (%rec opts path (if (null? (Opts value opts "--size")) () size) idle))
      ((str=? command "play") (%play path speed idle))
      ((str=? command "pipe") (%pipe opts path size cursor))
      ((str=? command "render") (%render opts path idle palette))
      ((str=? command "edit") (%edit opts path (if (null? from) 0 from) to idle speed))
      (#t (%play path 0 ())))))

(provide cast/cli cast-main cast-options cast-version cast-frames-path)
