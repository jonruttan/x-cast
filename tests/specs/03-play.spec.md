# A recording replayed
# @weight 1

cast/play: a recording's output events written in order, each when its
time comes.

## the pace

### a gap is divided by the speed

The speed is in thousandths: 1000 is the recorded pace.

```x
(import cast/play cast-gap)
(list (cast-gap 2000000 () 1000) (cast-gap 2000000 () 2000) (cast-gap 2000000 () 500))
```
---
    (2000000 1000000 4000000)

### a gap is cut to the idle limit before the speed divides it

```x
(import cast/play cast-gap)
(list (cast-gap 5000000 1000000 1000) (cast-gap 500000 1000000 1000) (cast-gap 5000000 1000000 2000))
```
---
    (1000000 500000 500000)

### the replay takes the time the recording did

Two events 0.3 seconds apart take at least that long, at least half of
it at twice the speed, and at least 0.1 seconds under that idle limit.

```x
(def text "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.0, \"o\", \"a\"]\n[0.3, \"o\", \"b\"]\n")
(def clock (fn (_) ((fn (_ t) (+ (* (first t) 1000000) (rest t))) (Sys time-of-day))))
(def timed
  (fn (_ speed idle least)
    (def from (clock))
    (def r (spec-play text speed idle))
    (list (rest r) (< (- (clock) from) least))))
(list (timed 1000 () 300000) (timed 2000 () 150000) (timed 1000 100000 100000))
```
---
    (((97 98) #f) ((97 98) #f) ((97 98) #f))

## the events

### output is written in order, and the other events are passed over

```x
(spec-play "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.1, \"o\", \"one \"]\n[0.2, \"m\", \"mark\"]\n[0.3, \"r\", \"90x30\"]\n[0.4, \"i\", \"k\"]\n[0.5, \"o\", \"two\\r\\n\"]\n[0.6, \"x\", \"0\"]\n" 0 ())
```
---
    (0 111 110 101 32 116 119 111 13 10)

### a version 3 recording is replayed, its comments passed over

```x
(spec-play "{\"version\": 3, \"term\": {\"cols\": 80, \"rows\": 24}}\n# the events\n[0.1, \"o\", \"one \"]\n# resized\n[0.1, \"r\", \"90x30\"]\n[0.1, \"o\", \"two\"]\n[0.1, \"x\", \"0\"]\n" 0 ())
```
---
    (0 111 110 101 32 116 119 111)

### version 3 times count from the event before

Three events 0.1 seconds apart take at least 0.3 seconds.

```x
(def text "{\"version\": 3, \"term\": {\"cols\": 80, \"rows\": 24}}\n[0.1, \"o\", \"a\"]\n[0.1, \"m\", \"\"]\n[0.1, \"o\", \"b\"]\n")
(def clock (fn (_) ((fn (_ t) (+ (* (first t) 1000000) (rest t))) (Sys time-of-day))))
(def from (clock))
(def r (spec-play text 1000 ()))
(list (rest r) (< (- (clock) from) 300000))
```
---
    ((97 98) #f)

### a last line with no newline is an event

```x
(spec-play "{\"version\": 2, \"width\": 80, \"height\": 24}\n[0.1, \"o\", \"end\"]" 0 ())
```
---
    (0 101 110 100)

### a recording longer than a block of the file is read whole

Four thousand events, each writing two bytes.

```x
(def text
  (Str8 join ""
    (pair "{\"version\": 2, \"width\": 80, \"height\": 24}\n"
      (List map (fn (_ i) "[1.000000, \"o\", \"ab\"]\n") (List range 0 4000)))))
(def r (spec-play text 0 ()))
(list (first r) (List length (rest r)))
```
---
    (0 8000)

## refused

### a file that is no recording, and no file

```x
(import cast/play cast-play)
(list (cast-play "/dev/null" 1 0 () -1) (cast-play "/no/such/file.cast" 1 0 () -1))
```
---
    ("/dev/null: not a recording" "/no/such/file.cast: cannot be read")
