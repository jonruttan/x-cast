# Keys and waits from a file
# @weight 1

cast/script: a script read into steps, the steps taken as time passes
and the program writes, and a program recorded with a script at its
keys.

## the reading

### type is a key and a wait for each character

The wait is the pace, 0.2 seconds here.  A character of two bytes is
one key.

```x
(import cast/script cast-script)
(def show (fn (_ s) (if (str=? (first s) "k") (spec-bytes (List ref 1 s)) (rest s))))
(List map show (rest (cast-script "pace 0.2\ntype h\xc3\xa9\n")))
```
---
    ((104) (200000) (195 169) (200000))

### key sends what the named keys send

```x
(import cast/script cast-script)
(def keys "key enter tab escape space backspace up down right left ctrl-c ctrl-z\n")
(List map (fn (_ s) (spec-bytes (List ref 1 s)))
  (List filter (fn (_ s) (str=? (first s) "k")) (rest (cast-script keys))))
```
---
    ((13) (9) (27) (32) (127) (27 91 65) (27 91 66) (27 91 67) (27 91 68) (3) (26))

### wait and until are steps; a comment, a blank line and a setting are none

The until carries its limit, 2 seconds, and its line, the fourth.

```x
(import cast/script cast-script)
(cast-script "# a comment\n\nlimit 2\nuntil $ \nwait 1.5\n")
```
---
    (() ("u" "$ " 2000000 4) ("w" 1500000))

### a line that is no step is answered by its number

An unknown word, an unknown key, a wait that is no number, a type of
nothing, and a control key that is no letter.

```x
(import cast/script cast-script)
(List map (fn (_ text) (first (cast-script text)))
  (list "type a\nbogus 1\n" "key enter\nkey nokey\n" "wait soon\n" "type\n" "key ctrl-1\n"))
```
---
    (2 2 1 1 1)

## the playing

### a turn sends the keys that are due and stops at a wait

At 0 the first key goes and the pace, a tenth of a second, begins.
Half way through it nothing is due.  At its end the second key goes.
The script is done when the wait after it has passed too.

```x
(import cast/script cast-script cast-script-begin cast-script-turn cast-script-done?)
(def a (cast-script-turn (cast-script-begin (rest (cast-script "pace 0.1\ntype ab\n"))) 0))
(def b (cast-script-turn (List ref 1 a) 50000))
(def c (cast-script-turn (List ref 1 b) 100000))
(def d (cast-script-turn (List ref 1 c) 200000))
(list (first a) (first b) (first c) (cast-script-done? (List ref 1 c) 100000)
      (cast-script-done? (List ref 1 d) 200000))
```
---
    ("a" "" "b" #f #t)

### an until waits for what the program writes, across its writes

```x
(import cast/script cast-script cast-script-begin cast-script-turn cast-script-heard)
(def a (cast-script-turn (cast-script-begin (rest (cast-script "until ready\ntype x\n"))) 0))
(def b (cast-script-turn (cast-script-heard (List ref 1 a) "not yet") 1000))
(def c (cast-script-turn (cast-script-heard (cast-script-heard (List ref 1 b) " rea") "dy.") 2000))
(list (first a) (first b) (first c))
```
---
    ("" "" "x")

### what was written before a key does not answer an until after it

The first until is answered by the "a" already written.  The key
forgets it, so the second waits for another.

```x
(import cast/script cast-script cast-script-begin cast-script-turn cast-script-heard cast-script-done?)
(def s (cast-script-begin (rest (cast-script "pace 0\nuntil a\ntype b\nuntil a\n"))))
(def a (cast-script-turn (cast-script-heard s "a") 0))
(def b (cast-script-turn (cast-script-heard (List ref 1 a) "a") 1))
(list (first a) (cast-script-done? (List ref 1 a) 0) (cast-script-done? (List ref 1 b) 1))
```
---
    ("b" #f #t)

### an until past its limit answers its line

The limit is a second from the turn the until was first met.

```x
(import cast/script cast-script cast-script-begin cast-script-turn)
(def a (cast-script-turn (cast-script-begin (rest (cast-script "limit 1\nuntil never\n"))) 0))
(def b (cast-script-turn (List ref 1 a) 1000000))
(def c (cast-script-turn (List ref 1 b) 1000001))
(list (null? (List ref 2 a)) (null? (List ref 2 b)) (List ref 2 c))
```
---
    (#t #t 2)

### the sleep before the next step is no longer than asked

A key due now is no sleep.  A tenth of a second to the next key is 101
milliseconds, so the turn after it is not early.  Five seconds is the
most asked for, 250.

```x
(import cast/script cast-script cast-script-begin cast-script-turn cast-script-wait)
(def s (cast-script-begin (rest (cast-script "pace 0.1\ntype ab\n"))))
(def a (List ref 1 (cast-script-turn s 0)))
(def long (List ref 1 (cast-script-turn (cast-script-begin (rest (cast-script "wait 5\ntype a\n"))) 0)))
(list (cast-script-wait s 0 250) (cast-script-wait a 0 250) (cast-script-wait a 100000 250)
      (cast-script-wait long 0 250))
```
---
    (0 101 0 250)

## the recording

### a script's keys reach the program

The shell reads a line and answers it.  The terminal echoes what is
typed, then the shell's line follows, and the shell ends by itself:
status 0, and no until was late.

```x
(def r (spec-rec-script "/bin/sh" (list "-c" "read a; echo got $a")
         "type hi\nkey enter\nuntil got hi\nwait 5\n"))
(list (first r) (spec-recording (rest r)))
```
---
    ((0) ((2 80 24) (104 105 13 10 103 111 116 32 104 105 13 10) ("0")))

### the end of the script is the end of the recording

cat would read on.  The recording has the echo of the one key and no
exit event, and the status is 0: the program did not end.

```x
(def r (spec-rec-script "/bin/cat" () "type a\nwait 0.3\n"))
(list (first r) (rest (spec-recording (rest r))))
```
---
    ((0) ((97) ()))

### a wait at the end of the script is part of the recording

The script's last step is a wait of three tenths of a second.  The
recording's last event writes nothing, and is at the moment the script
ended, three tenths of a second or more after the start.

```x
(def r (spec-rec-script "/bin/cat" () "type a\nwait 0.3\n"))
(def lines (spec-lines (rest r)))
(def last (cast-read-event (List ref (- (List length lines) 1) lines)))
(File unlink (rest r))
(list (List ref 1 last) (List ref 2 last) (not (< (first last) 300000)))
```
---
    ("o" "" #t)

### an until that is never answered ends the recording with its line

```x
(def r (spec-rec-script "/bin/cat" () "limit 0.2\nuntil never\n"))
(File unlink (rest r))
(rest (first r))
```
---
    2

## the command line

### a script that cannot be read, or has a line that is no step, fails

```x
(import cast/cli cast-main)
(def path (spec-path))
(def bad (spec-file "type a\nbogus\n"))
(def answers
  (list (cast-main (list "rec" "--script" "/no/such/script" path))
        (cast-main (list "rec" "--script" bad path))))
(File unlink bad)
(list answers (File exists? path))
```
---
    ((1 1) #f)
