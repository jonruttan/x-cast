# A recording rendered to frames
# @weight 2

cast/render: a recording's output fed to a screen, and the rows that
changed written as frames.

## frames

### each event is a frame of the rows it changed

The first event writes row 0 and leaves the cursor after it; the second
ends the line and writes row 1 in bold green.  Times are milliseconds.

```x
(spec-render "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"$ ls\"]\n[1.25, \"o\", \"\\r\\n\\u001b[1;32mdir\\u001b[0m\"]\n" ())
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[500, 4, 0, [[0, [0, \"$ ls\"]]]],\n[1250, 3, 1, [[1, [1, \"dir\"]]]]\n], \"styles\": [[0, null, null], [1, 2, null]], \"duration\": 1250}\n")

### events less than a sixtieth of a second apart are one frame

The first two are 10 ms apart and are one frame, at the second's time;
the third is 30 ms after the first.

```x
(spec-render "{\"version\": 2, \"width\": 20, \"height\": 4}\n[1.0, \"o\", \"a\"]\n[1.01, \"o\", \"b\"]\n[1.03, \"o\", \"c\"]\n" ())
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[1010, 2, 0, [[0, [0, \"ab\"]]]],\n[1030, 3, 0, [[0, [0, \"abc\"]]]]\n], \"styles\": [[0, null, null]], \"duration\": 1030}\n")

### an event that changes nothing is no frame, and a hidden cursor is one

A bell changes nothing.  Hiding the cursor changes no row.

```x
(spec-render "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.1, \"o\", \"a\"]\n[0.2, \"o\", \"\\u0007\"]\n[0.3, \"o\", \"\\u001b[?25l\"]\n" ())
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[100, 1, 0, [[0, [0, \"a\"]]]],\n[300, -1, -1, []]\n], \"styles\": [[0, null, null]], \"duration\": 300}\n")

### a gap is cut to the idle limit

Five seconds between the events, written as one.

```x
(spec-render "{\"version\": 2, \"width\": 20, \"height\": 4}\n[1.0, \"o\", \"a\"]\n[6.0, \"o\", \"b\"]\n[6.5, \"x\", \"0\"]\n" 1000000)
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[1000, 1, 0, [[0, [0, \"a\"]]]],\n[2000, 2, 0, [[0, [0, \"ab\"]]]]\n], \"styles\": [[0, null, null]], \"duration\": 2500}\n")

### a new size is a frame of every row, with the size

The screen becomes 10 columns by 2 rows and keeps its text and its
cursor.  The frame is at the time of the new size.

```x
(spec-render "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.1, \"o\", \"hi\"]\n[0.5, \"r\", \"10x2\"]\n[0.9, \"o\", \"!\"]\n" ())
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[100, 2, 0, [[0, [0, \"hi\"]]]],\n[500, 2, 0, [[0, [0, \"hi\"]], [1, []]], 10, 2],\n[900, 3, 0, [[0, [0, \"hi!\"]]]]\n], \"styles\": [[0, null, null]], \"duration\": 900}\n")

### a version 3 recording's times count from the event before

```x
(spec-render "{\"version\": 3, \"term\": {\"cols\": 20, \"rows\": 4}}\n# one\n[0.5, \"o\", \"a\"]\n[0.5, \"o\", \"b\"]\n" ())
```
---
    (0 . "{\"version\": 1, \"cols\": 20, \"rows\": 4, \"frames\": [\n[500, 1, 0, [[0, [0, \"a\"]]]],\n[1000, 2, 0, [[0, [0, \"ab\"]]]]\n], \"styles\": [[0, null, null]], \"duration\": 1000}\n")

## refusals

### a file that is no recording is refused, and one that cannot be read

```x
(import cast/render cast-render)
(import cast/frames cast-frames-sink)
(list (cast-render "/dev/null" 1 () (cast-frames-sink "" ""))
      (cast-render "/no/such/file.cast" 1 () (cast-frames-sink "" "")))
```
---
    ("/dev/null: not a recording" "/no/such/file.cast: cannot be read")
