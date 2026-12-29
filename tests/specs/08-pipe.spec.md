# What is piped in, recorded
# @weight 1

cast/pipe: a pipe's bytes as output events, and the snapshot a recording
can begin with.

## the recording

### what the pipe carries is recorded until it ends

The header has the size given; there is no exit event, since no program
was run.

```x
(def r (spec-pipe (list "hi\r\n" "there") (pair 100 30) ""))
(list (first r) (spec-recording (rest r)))
```
---
    (0 ((2 100 30) (104 105 13 10 116 104 101 114 101) ()))

### the text it begins with is the first event, at time 0

```x
(def r (spec-pipe (list "later") (pair 80 24) "AB"))
(def lines (spec-lines (rest r)))
(File unlink (rest r))
(list (first r) (List length lines) (List ref 1 lines))
```
---
    (0 3 "[0.000000, \"o\", \"AB\"]")

### a file that cannot be made answers nil

```x
(import cast/pipe cast-pipe)
(null? (cast-pipe "/no/such/directory/x.cast" 0 0 (pair 80 24) ""))
```
---
    #t

## the snapshot

### a screen's lines are drawn from the top of a cleared screen

Home and clear, the rows with a carriage return and a line feed between
them, and the style put back.  With no cursor given, the blank rows the
screen ends in are left out, so the cursor is left after the last row
written.

```x
(import cast/pipe cast-snapshot)
(spec-bytes (cast-snapshot "$ ls\na\n\n\n" ()))
```
---
    (27 91 72 27 91 50 74 36 32 108 115 13 10 97 27 91 48 109)

### a cursor given is where the cursor is put, every row kept

Column 3 of row 1 is the move to 2;4.  The newline the lines end in is
not drawn: on a full screen it would scroll it.

```x
(import cast/pipe cast-snapshot)
(spec-bytes (cast-snapshot "a\nb\n\n" (pair 3 1)))
```
---
    (27 91 72 27 91 50 74 97 13 10 98 13 10 27 91 48 109 27 91 50 59 52 72)

### no lines are no snapshot

```x
(import cast/pipe cast-snapshot)
(cast-snapshot "" (pair 0 0))
```
---
    ""

## numbers

### a size and a place are two whole numbers

```x
(import cast/num cast-pair)
(list (cast-pair "x" "80x24") (cast-pair "," "3,7") (cast-pair "x" "80") (cast-pair "x" "ax4") (cast-pair "x" "8x"))
```
---
    ((80 . 24) (3 . 7) () () ())
