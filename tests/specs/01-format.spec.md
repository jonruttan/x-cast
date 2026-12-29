# The format
# @weight 1

cast/format: a recording's header and event lines, written as asciicast
version 2 and read as version 2 or 3, and a terminal's bytes made the
UTF-8 an event's text must be.

## written

### a time is seconds with six places

```x
(import cast/format cast-time)
(list (cast-time 0) (cast-time 248848) (cast-time 61000001))
```
---
    ("0.000000" "0.248848" "61.000001")

### the header carries the version, the size, the start and the environment

```x
(import cast/format cast-header)
(cast-header 80 24 1504467315 () (list (pair "SHELL" "/bin/zsh") (pair "TERM" "xterm-256color")))
```
---
    "{\"version\": 2, \"width\": 80, \"height\": 24, \"timestamp\": 1504467315, \"env\": {\"SHELL\": \"/bin/zsh\", \"TERM\": \"xterm-256color\"}}\n"

### the header carries the command when one was given

```x
(import cast/format cast-header)
(cast-header 100 50 7 "ls -l \"a b\"" ())
```
---
    "{\"version\": 2, \"width\": 100, \"height\": 50, \"timestamp\": 7, \"command\": \"ls -l \\\"a b\\\"\", \"env\": {}}\n"

### an event is its time, its code and its text

```x
(import cast/format cast-event)
(list (cast-event 2143733 "o" "Now... ") (cast-event 4050000 "r" "80x24") (cast-event 1500000 "m" ""))
```
---
    ("[2.143733, \"o\", \"Now... \"]\n" "[4.050000, \"r\", \"80x24\"]\n" "[1.500000, \"m\", \"\"]\n")

### control bytes in an event's text are escaped

```x
(import cast/format cast-event)
(cast-event 0 "o" (spec-text (list 27 91 49 109 104 105 13 10 9 34 92)))
```
---
    "[0.000000, \"o\", \"\\u001b[1mhi\\r\\n\\t\\\"\\\\\"]\n"

## UTF-8

### whole characters of two, three and four bytes pass as they are

```x
(import cast/format cast-resolve! cast-repair)
(cast-resolve!)
(def r (cast-repair (spec-text (list 104 195 169 226 130 172 240 159 152 128 33)) #f))
(list (spec-bytes (first r)) (spec-bytes (rest r)))
```
---
    ((104 195 169 226 130 172 240 159 152 128 33) ())

### a character the text ends inside is left for the next read

```x
(import cast/format cast-resolve! cast-repair)
(cast-resolve!)
(List map
  (fn (_ bytes)
    ((fn (_ r) (list (spec-bytes (first r)) (spec-bytes (rest r))))
     (cast-repair (spec-text bytes) #f)))
  (list (list 104 195) (list 226 130) (list 97 240 159 152)))
```
---
    (((104) (195)) (() (226 130)) ((97) (240 159 152)))

### at the last of the text a cut character is U+FFFD

```x
(import cast/format cast-resolve! cast-repair)
(cast-resolve!)
(def r (cast-repair (spec-text (list 104 195)) #t))
(list (spec-bytes (first r)) (spec-bytes (rest r)))
```
---
    ((104 239 191 189) ())

### a byte that is no part of a character is U+FFFD

A continuation byte alone, the long form of "/", a surrogate, a lead
byte past U+10FFFF, and a lead byte with a letter after it.

```x
(import cast/format cast-resolve! cast-repair)
(cast-resolve!)
(List map (fn (_ bytes) (spec-bytes (first (cast-repair (spec-text bytes) #f))))
  (list (list 97 128 98) (list 192 175) (list 237 160 128) (list 245 65) (list 195 65)))
```
---
    ((97 239 191 189 98) (239 191 189 239 191 189) (239 191 189 239 191 189 239 191 189) (239 191 189 65) (239 191 189 65))

## output

### a read of output is one event

```x
(spec-output (list 104 105 13 10) "")
```
---
    ("[0.000000, \"o\", \"hi\\r\\n\"]\n" . "")

### a NUL is an event of its own

```x
(spec-output (list 97 0 98) "")
```
---
    ("[0.000000, \"o\", \"a\"]\n[0.000000, \"o\", \"\\u0000\"]\n[0.000000, \"o\", \"b\"]\n" . "")

### a character cut by the end of a read is in the next read's event

```x
(import cast/format cast-read-event)
(def one (spec-output (list 195) ""))
(def two (spec-output (list 169 33) (rest one)))
(list (first one) (spec-bytes (rest one))
      (spec-bytes (List ref 2 (cast-read-event (first two)))) (spec-bytes (rest two)))
```
---
    ("" (195) (195 169 33) ())

### a character cut by a NUL is U+FFFD

```x
(import cast/format cast-read-event)
(def lines (Str8 split "\n" (first (spec-output (list 195 0) ""))))
(list (spec-bytes (List ref 2 (cast-read-event (first lines)))) (List ref 1 lines))
```
---
    ((239 191 189) "[0.000000, \"o\", \"\\u0000\"]")

## read

### a version 2 header gives the size

```x
(import cast/format cast-read-header)
(cast-read-header "{\"version\": 2, \"width\": 80, \"height\": 24}")
```
---
    (2 80 24)

### a version 3 header gives the size under term

```x
(import cast/format cast-read-header)
(cast-read-header "{\"version\": 3, \"term\": {\"cols\": 90, \"rows\": 30, \"type\": \"xterm-256color\"}, \"timestamp\": 1504467315}")
```
---
    (3 90 30)

### a line that is no header of either version is refused

```x
(import cast/format cast-read-header)
(List map (fn (_ l) (cast-read-header l))
  (list "{\"version\": 1, \"width\": 80, \"height\": 24, \"stdout\": []}" "{\"version\": 2}"
        "{\"version\": 3, \"width\": 80, \"height\": 24}" "[0.5, \"o\", \"hi\"]" "hello" ""))
```
---
    (() () () () () ())

### an event's time is read in microseconds

```x
(import cast/format cast-read-event)
(List map (fn (_ l) (cast-read-event l))
  (list "[0.248848, \"o\", \"Hello\"]" "[1.5, \"m\", \"\"]" "[5, \"r\", \"100x50\"]" "[0.887, \"x\", \"0\"]"))
```
---
    ((248848 "o" "Hello") (1500000 "m" "") (5000000 "r" "100x50") (887000 "x" "0"))

### a blank line, a comment and a line that is no event are passed over

```x
(import cast/format cast-read-event)
(List map (fn (_ l) (cast-read-event l))
  (list "" "# terminal window resized" "[1, 2]" "[1.0, \"o\", 5]" "{\"version\": 2}" "nonsense"))
```
---
    (() () () () () ())

### an event written is the event read

```x
(import cast/format cast-event cast-read-event)
(def e (cast-read-event (cast-event 123456789 "o" (spec-text (list 27 91 72 195 169 34 92 10)))))
(list (first e) (List ref 1 e) (spec-bytes (List ref 2 e)))
```
---
    (123456789 "o" (27 91 72 195 169 34 92 10))
