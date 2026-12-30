# A recording with other times
# @weight 1

cast/edit: a recording written again, its start and end cut, its waits
capped and its pace changed.  Times are in microseconds, a speed in
thousandths.

## a line

### an event line takes a new time and keeps the rest of itself

The line is cut at its first comma, so a comma in the text stays.

```x
(import cast/edit cast-retime)
(cast-retime "[1.5, \"o\", \"a,b\"]" 250000)
```
---
    "[0.250000, \"o\", \"a,b\"]\n"

## the pace

### with nothing asked, the header and the events are the file's

Each time is written to six places.

```x
(spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[2.0, \"o\", \"b\"]\n" 0 () () 1000)
```
---
    (0 "{\"version\": 2, \"width\": 80, \"height\": 24}" "[0.500000, \"o\", \"a\"]" "[2.000000, \"o\", \"b\"]")

### a speed divides every wait

At twice the pace 0.5 and 2 seconds are 0.25 and 1.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[2.0, \"o\", \"b\"]\n" 0 () () 2000)))
```
---
    ("[0.250000, \"o\", \"a\"]" "[1.000000, \"o\", \"b\"]")

### a wait longer than the idle limit is the limit

The wait of 1.5 seconds between the events is 1 second, and every event
after it is that much sooner.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[2.0, \"o\", \"b\"]\n[2.2, \"o\", \"c\"]\n" 0 () 1000000 1000)))
```
---
    ("[0.500000, \"o\", \"a\"]" "[1.500000, \"o\", \"b\"]" "[1.700000, \"o\", \"c\"]")

### the limit cuts a wait before the speed divides it

Waits of 0.5 and 1.5 seconds: the second is cut to 1, then both are
halved.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[2.0, \"o\", \"b\"]\n" 0 () 1000000 2000)))
```
---
    ("[0.250000, \"o\", \"a\"]" "[0.750000, \"o\", \"b\"]")

## the cuts

### a cut start keeps what made the screen, at time 0

Before second 1 the output and the new size are kept and the marker and
the key are not.  The events after count from the cut: 1.5 is 0.5 and 3
is 2.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.2, \"o\", \"a\"]\n[0.4, \"m\", \"mark\"]\n[0.6, \"r\", \"90x30\"]\n[0.8, \"i\", \"k\"]\n[1.5, \"o\", \"b\"]\n[3.0, \"x\", \"0\"]\n" 1000000 () () 1000)))
```
---
    ("[0.000000, \"o\", \"a\"]" "[0.000000, \"r\", \"90x30\"]" "[0.500000, \"o\", \"b\"]" "[2.000000, \"x\", \"0\"]")

### an event at the cut is after it

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[1.0, \"m\", \"here\"]\n" 1000000 () () 1000)))
```
---
    ("[0.000000, \"m\", \"here\"]")

### a cut end leaves out what is past it

The event at second 1 is kept; the one after and the exit status are
not.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[1.0, \"o\", \"b\"]\n[1.5, \"o\", \"c\"]\n[2.0, \"x\", \"0\"]\n" 0 1000000 () 1000)))
```
---
    ("[0.500000, \"o\", \"a\"]" "[1.000000, \"o\", \"b\"]")

### the cuts are in the recording's own time, whatever the pace

From second 1 to second 2.5 at twice the pace: 2 seconds is 1 past the
cut, so 0.5.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"a\"]\n[2.0, \"o\", \"b\"]\n[3.0, \"o\", \"c\"]\n" 1000000 2500000 () 2000)))
```
---
    ("[0.000000, \"o\", \"a\"]" "[0.500000, \"o\", \"b\"]")

## the file

### a version 3 recording stays one

Its times count from the event before, in the copy as in the file: the
events are at 0.5, 2 and 3 seconds, so from second 1 they are at 0, 1
and 2, each written as its wait.  A comment is left out.

```x
(spec-edit "{\"version\": 3, \"term\": {\"cols\": 80, \"rows\": 24}}\n# a note\n[0.5, \"o\", \"a\"]\n[1.5, \"o\", \"b\"]\n[1.0, \"o\", \"c\"]\n" 1000000 () () 1000)
```
---
    (0 "{\"version\": 3, \"term\": {\"cols\": 80, \"rows\": 24}}" "[0.000000, \"o\", \"a\"]" "[1.000000, \"o\", \"b\"]" "[1.000000, \"o\", \"c\"]")

### a text is kept as it was written

An escaped NUL, an escaped character and an escaped slash are not read
and written again.

```x
(rest (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.5, \"o\", \"\\u0000\\u00e9\\/\"]\n" 0 () () 1000)))
```
---
    ("[0.500000, \"o\", \"\\u0000\\u00e9\\/\"]")

### a header's other fields are kept

```x
(first (rest (spec-edit "{\"version\": 2, \"width\": 80, \"height\": 24, \"title\": \"a demo\", \"env\": {\"TERM\": \"xterm\"}}\n" 0 () () 1000)))
```
---
    "{\"version\": 2, \"width\": 80, \"height\": 24, \"title\": \"a demo\", \"env\": {\"TERM\": \"xterm\"}}"

## refused

### a file that is no recording, and no file

```x
(import cast/edit cast-edit)
(list (cast-edit "/dev/null" 1 0 () () 1000) (cast-edit "/no/such/file.cast" 1 0 () () 1000))
```
---
    ("/dev/null: not a recording" "/no/such/file.cast: cannot be read")
