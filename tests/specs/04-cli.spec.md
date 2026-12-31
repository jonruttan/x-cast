# The command line
# @weight 1

cast/cli: the commands, their options, the help, and what is refused
before a file is touched.

## the help

### --help lists the commands and the options

```x
(import x/sys/opts)
(import cast/cli cast-options)
(Opts usage cast-options)
```
---
    "Usage: x -l cast -- COMMAND [OPTIONS] FILE\n\nRecord a terminal session, replay it, and render it for a web page.\n\nCommands:\n\trec FILE\t\t\tRecord the shell, or a command, to FILE\n\tplay FILE\t\t\tReplay FILE at the pace it was recorded\n\tcat FILE\t\t\tWrite what FILE recorded, with no waits\n\tpipe FILE\t\t\tRecord what is piped in to FILE\n\trender FILE\t\t\tWrite FILE as frames a page plays\n\tedit FILE\t\t\tWrite FILE again with other times\n\nOptions:\n\t-c,--command LINE\t\trec: run LINE with sh -c, not the shell\n\t--script SCRIPT\t\t\trec: type the keys SCRIPT lists\n\t--overwrite\t\t\trec, pipe: write over an existing FILE\n\t--render\t\t\trec: write the frames a page plays as well\n\t--size COLSxROWS\t\trec --script, pipe: the terminal's size\n\t--snapshot LINE\t\t\tpipe: sh -c LINE prints the starting screen\n\t--cursor COL,ROW\t\tpipe: cursor after --snapshot, from 0\n\t-s,--speed SPEED\t\tplay, edit: SPEED times the pace (default 1)\n\t-i,--idle-time-limit SECONDS\tplay, render, edit: longest wait, in seconds\n\t-o,--output OUT\t\t\trender, edit: write to OUT, not standard output\n\t--from SECONDS\t\t\tedit: begin at SECONDS of the recording\n\t--to SECONDS\t\t\tedit: end at SECONDS of the recording\n\t--page\t\t\t\trender: write a page that plays the frames\n\t--svg\t\t\t\trender: write an animated SVG picture\n\t--gif\t\t\t\trender: write an animated GIF\n\t--palette NAME\t\t\trender --page, --svg, --gif: harmonised or xterm\n\t-V,--version\t\t\tPrint the version and exit\n\t-h,--help\t\t\tPrint this help and exit\n"

## numbers

### a speed and a time are decimals

In thousandths, then in millionths.

```x
(import cast/num cast-decimal)
(list (cast-decimal "1" 3) (cast-decimal "2.5" 3) (cast-decimal "0.25" 3) (cast-decimal ".5" 3)
      (cast-decimal "1.23456" 3) (cast-decimal "2" 6) (cast-decimal "0.05" 6))
```
---
    (1000 2500 250 500 1234 2000000 50000)

### anything else is no number

```x
(import cast/num cast-decimal)
(list (cast-decimal "" 3) (cast-decimal "fast" 3) (cast-decimal "-1" 3) (cast-decimal "1.2.3" 3)
      (cast-decimal "1e3" 3) (cast-decimal "." 3))
```
---
    (() () () () () ())

## refused

### no command, an unknown command and an unknown option, each status 2

```x
(import cast/cli cast-main)
(list (cast-main ()) (cast-main (list "record" "a.cast")) (cast-main (list "play" "-z" "a.cast")))
```
---
    (2 2 2)

### no file, two files, a speed that is none and a time that is none, each status 2

```x
(import cast/cli cast-main)
(list (cast-main (list "rec")) (cast-main (list "play" "a.cast" "b.cast"))
      (cast-main (list "play" "-s" "0" "a.cast")) (cast-main (list "play" "-s" "fast" "a.cast"))
      (cast-main (list "play" "-i" "soon" "a.cast")))
```
---
    (2 2 2 2 2)

### a file that is there is not recorded over, status 1

```x
(import cast/cli cast-main)
(def path (spec-file "kept"))
(def status (cast-main (list "rec" "-c" "true" path)))
(def text (File read-all path))
(File unlink path)
(list status text)
```
---
    (1 "kept")

### a file that is no recording is not replayed, status 1

```x
(import cast/cli cast-main)
(def path (spec-file "kept\n"))
(def status (cast-main (list "cat" path)))
(File unlink path)
status
```
---
    1

## render

### render -o writes a frame file, status 0

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n"))
(def to (spec-path))
(def status (cast-main (list "render" "-o" to path)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status text)
```
---
    (0 "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[500, 2, 0, [[0, [0, \"hi\"]]]]\n], \"styles\": [[0, null, null]], \"duration\": 500}\n")

### render --page writes a page that holds the frames and the player

The page starts as a document, holds the frame, and has two script
elements: the frames, and the player.

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n"))
(def to (spec-path))
(def status (cast-main (list "render" "--page" "-o" to path)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status (Str8 index-of "<!doctype html>" text)
      (not (null? (Str8 index-of "[500, 2, 0, [[0, [0, \"hi\"]]]]" text)))
      (- (List length (Str8 split "</script>" text)) 1))
```
---
    (0 0 #t 2)

### a file that is no recording is not rendered, status 1, and no page is begun

```x
(import cast/cli cast-main)
(def path (spec-file "kept\n"))
(def to (spec-path))
(def status (cast-main (list "render" "--page" "-o" to path)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status text)
```
---
    (1 "")

### render --svg writes a picture, status 0

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n"))
(def to (spec-path))
(def status (cast-main (list "render" "--svg" "-o" to path)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status (Str8 index-of "<svg xmlns=" text) (not (null? (Str8 index-of ">hi</text>" text))))
```
---
    (0 0 #t)

### render --gif writes a GIF of the screen with a cell around it, status 0

A cell is 9 by 18: 20 columns and one each side are 198 across, 4 rows
and half a row above and below are 90 down.

```x
(import cast/cli cast-main)
(import x/codec/bytes)
(import x/codec/gif)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n"))
(def to (spec-path))
(def status (cast-main (list "render" "--gif" "-o" to path)))
(def bytes (Bytes of-file to))
(def size (Gif size (first bytes) (List ref 1 bytes) (List ref 2 bytes)))
(File unlink path)
(File unlink to)
(list status size)
```
---
    (0 (198 90))

### two of --page, --svg and --gif together are refused, status 2

```x
(import cast/cli cast-main)
(list (cast-main (list "render" "--page" "--svg" "a.cast"))
      (cast-main (list "render" "--svg" "--gif" "a.cast")))
```
---
    (2 2)

## pipe

### a size that is none and a cursor that is none are refused, status 2

```x
(import cast/cli cast-main)
(list (cast-main (list "pipe" "--size" "big" "a.cast")) (cast-main (list "pipe" "--size" "0x24" "a.cast"))
      (cast-main (list "pipe" "--cursor" "here" "a.cast")))
```
---
    (2 2 2)

## edit

### edit -o writes the recording with its new times, status 0

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"a\"]\n[4.5, \"o\", \"b\"]\n[9.0, \"o\", \"c\"]\n"))
(def to (spec-path))
(def status (cast-main (list "edit" "--to" "5" "-i" "1" "-s" "2" "-o" to path)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status text)
```
---
    (0 "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.250000, \"o\", \"a\"]\n[0.750000, \"o\", \"b\"]\n")

### a recording is not written over itself, status 1

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"a\"]\n"))
(def status (cast-main (list "edit" "-s" "2" "-o" path path)))
(def text (File read-all path))
(File unlink path)
(list status text)
```
---
    (1 "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"a\"]\n")

### a time that is none, and an end before the start, each status 2

```x
(import cast/cli cast-main)
(list (cast-main (list "edit" "--from" "soon" "a.cast")) (cast-main (list "edit" "--to" "late" "a.cast"))
      (cast-main (list "edit" "--from" "3" "--to" "2" "a.cast")))
```
---
    (2 2 2)

## palettes

### --palette names the colours a picture is drawn with

The recording writes `hi` in blue, the named colour 4: `#6868f5` in the
`harmonised` palette, which is the one used when none is named, and
`#0000ee` in `xterm`.

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"\\u001b[34mhi\"]\n"))
(def to (spec-path))
(def fill
  (fn (_ args)
    (def status (cast-main (List append (list "render" "--svg" "-o" to) (List append args (list path)))))
    (def text (File read-all to))
    (list status (not (null? (Str8 index-of "fill=\"#6868f5\"" text))) (not (null? (Str8 index-of "fill=\"#0000ee\"" text))))))
(def plain (fill ()))
(def xterm (fill (list "--palette" "xterm")))
(def named (fill (list "--palette" "harmonised")))
(File unlink path)
(File unlink to)
(list plain xterm named)
```
---
    ((0 #t #f) (0 #f #t) (0 #t #f))

### --page with another palette carries a rule that sets the player's colours

The stylesheet in the page has the `harmonised` blue; with `--palette
xterm` a rule after it sets `--x-cast-c4` to xterm's.

```x
(import cast/cli cast-main)
(def path (spec-file "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n"))
(def to (spec-path))
(def has
  (fn (_ args)
    (cast-main (List append (list "render" "--page" "-o" to) (List append args (list path))))
    (not (null? (Str8 index-of "--x-cast-c4: #0000ee;" (File read-all to))))))
(def plain (has ()))
(def xterm (has (list "--palette" "xterm")))
(File unlink path)
(File unlink to)
(list plain xterm)
```
---
    (#f #t)

### a palette that is not one, and --palette for a frame file, are refused, status 2

A frame file holds no colour of the sixteen, only its number: the page
that plays it has them.

```x
(import cast/cli cast-main)
(list (cast-main (list "render" "--svg" "--palette" "vt100" "a.cast"))
      (cast-main (list "render" "--palette" "xterm" "a.cast")))
```
---
    (2 2)

### rec leaves -c's line out of the header

The line is run, and the file's first line, the header, does not hold
the word command.

```x
(import cast/cli cast-main)
(def path (spec-path))
(def status (cast-main (list "rec" "-c" "true" path)))
(def header (first (spec-lines path)))
(File unlink path)
(list status (null? (Str8 index-of "command" header)))
```
---
    (0 #t)

### the frames of a recording go beside it

`.frames.json` takes the place of a last `.cast`, and follows a name
that has none.

```x
(import cast/cli cast-frames-path)
(List map (fn (_ p) (cast-frames-path p)) (list "casts/demo.cast" "demo" "a.cast.txt" "b.CAST"))
```
---
    ("casts/demo.frames.json" "demo.frames.json" "a.cast.txt.frames.json" "b.CAST.frames.json")

### rec --render writes the frames as well, with the program's status

The program writes nothing and exits with 3.  The recording and its
frame file are both there, the frame file is one of 80 columns by 24
rows, and the status is the program's.

```x
(import cast/cli cast-main cast-frames-path)
(def path (Str8 append (spec-path) ".cast"))
(def to (cast-frames-path path))
(def status (cast-main (list "rec" "--render" "-c" "exit 3" path)))
(def there (list (File exists? path) (File exists? to)))
(def text (File read-all to))
(File unlink path)
(File unlink to)
(list status there (Str8 index-of "{\"version\": 1, \"cols\": 80, \"rows\": 24, " text))
```
---
    (3 (#t #t) 0)

### rec --render writes no frames when nothing was recorded

The file is there already and is not written over: status 1, and no
frame file.

```x
(import cast/cli cast-main cast-frames-path)
(def path (spec-file "kept"))
(def status (cast-main (list "rec" "--render" "-c" "true" path)))
(def there (File exists? (cast-frames-path path)))
(File unlink path)
(list status there)
```
---
    (1 #f)
