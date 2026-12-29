# A program recorded
# @weight 1

cast/rec: a program run on a pseudo-terminal of its own, what it writes
kept as events, its exit status the recording's last event.

## the recording

### what the program writes is the output, as its terminal sent it

The terminal turns the program's line feed into a carriage return and a
line feed.

```x
(def r (spec-rec "/bin/sh" (list "-c" "printf 'hi\\n'") -1 (pair 80 24)))
(list (first r) (spec-recording (rest r)))
```
---
    (0 ((2 80 24) (104 105 13 10) ("0")))

### the program's exit status is answered, and is the last event

```x
(def r (spec-rec "/bin/sh" (list "-c" "exit 3") -1 (pair 80 24)))
(list (first r) (spec-recording (rest r)))
```
---
    (3 ((2 80 24) () ("3")))

### the program's terminal has the size given, which the header carries

```x
(def r (spec-rec "/bin/sh" (list "-c" "stty size") -1 (pair 100 30)))
(spec-recording (rest r))
```
---
    ((2 100 30) (51 48 32 49 48 48 13 10) ("0"))

### the header carries the command and the start

```x
(import x/codec/json)
(import cast/rec cast-rec)
(def path (spec-path))
(def out (File open "/dev/null" (lit wronly)))
(cast-rec path "/bin/sh" (list "-c" "true") "true" 1504467315 -1 out (pair 80 24) ())
(File close out)
(def d (Json parse (first (spec-lines path))))
(File unlink path)
(list (d get "version") (d get "command") (d get "timestamp"))
```
---
    (2 "true" 1504467315)

## keys

### what is typed goes to the program, and the end of the input ends it

The terminal echoes the line, and cat writes it again.  A terminal may
echo the end-of-file key as well, as Darwin's does: "^D" and two
backspaces, before cat's line or after it.  Those bytes are left out.

```x
(def keys (Sys pipe))
(Sys fd-write (rest keys) "abc\n")
(File close (rest keys))
(def r (spec-rec "/bin/cat" () (first keys) (pair 80 24)))
(File close (first keys))
(def rec (spec-recording (rest r)))
(def out (List ref 1 rec))
(list (first r) (List filter (fn (_ b) (not (if (= b 94) #t (if (= b 68) #t (= b 8))))) out)
      (List ref 2 rec))
```
---
    (0 (97 98 99 13 10 97 98 99 13 10) ("0"))

## refused

### a file that cannot be made answers nil

```x
(import cast/rec cast-rec)
(null? (cast-rec "/no/such/directory/x.cast" "/bin/sh" (list "-c" "true") () 0 -1 1 (pair 80 24) ()))
```
---
    #t
