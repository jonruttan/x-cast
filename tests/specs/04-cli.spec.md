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
    "Usage: x -l cast -- COMMAND [OPTIONS] FILE\n\nRecord a terminal session to an asciicast file, and replay one.\n\nCommands:\n\trec FILE\t\t\tRecord the shell, or a command, to FILE\n\tplay FILE\t\t\tReplay FILE at the pace it was recorded\n\tcat FILE\t\t\tWrite what FILE recorded, with no waits\n\nOptions:\n\t-c,--command COMMAND\t\trec: run COMMAND, not the shell\n\t--overwrite\t\t\trec: write over FILE when it is there\n\t-s,--speed SPEED\t\tplay: SPEED times the pace (default 1)\n\t-i,--idle-time-limit SECONDS\tplay: the longest wait, in seconds\n\t-V,--version\t\t\tPrint the version and exit\n\t-h,--help\t\t\tPrint this help and exit\n"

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
