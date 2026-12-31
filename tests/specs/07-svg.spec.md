# A recording as an animated picture
# @weight 2

cast/svg: each form a row takes drawn once, shown by keyframes for the
time it lasted.

## time

### a moment is a part of the whole length, to four places

```x
(import cast/svg cast-svg-percent)
(list (cast-svg-percent 500 2000) (cast-svg-percent 1 3000) (cast-svg-percent 0 1000))
```
---
    ("25.0000%" "0.0333%" "0.0000%")

## rows

### a run is a text element at its column, and a rectangle when it has a background

A cell is 6 by 13 and the text sits 10 below its row's top.  Row 2: two
plain cells, two in bold red, two blank on blue, which need no text,
and one reversed, which is the terminal's colours changed over.

```x
(import cast/svg cast-svg-row)
(cast-svg-row (list ()) 2
  (list (pair "0" "$ ") (pair "0;1;31" "ls") (pair "0;44" "  ") (pair "0;7" "x")))
```
---
    "<text x=\"0\" y=\"36\" textLength=\"12\">$ </text><text x=\"12\" y=\"36\" textLength=\"12\" fill=\"#d83838\" font-weight=\"bold\">ls</text><rect x=\"24\" y=\"26\" width=\"12\" height=\"13\" fill=\"#6868f5\"/><rect x=\"36\" y=\"26\" width=\"6\" height=\"13\" fill=\"#e5e5e5\"/><text x=\"36\" y=\"36\" textLength=\"6\" fill=\"#000000\">x</text>"

### text is escaped, and a wide character is two cells

Six cells of ASCII and two characters two cells wide are ten cells; the
run after them starts at the eleventh.

```x
(import cast/svg cast-svg-row)
(def body (cast-svg-row (list ()) 0 (list (pair "0" "a<b&c \xe6\x97\xa5\xe6\x9c\xac") (pair "0;1" "z"))))
(list (not (null? (Str8 index-of "textLength=\"60\">a&lt;b&amp;c " body)))
      (not (null? (Str8 index-of "<text x=\"60\" y=\"10\" textLength=\"6\" font-weight=\"bold\">z</text>" body))))
```
---
    (#t #t)

### underscore and strikethrough are one attribute, and hidden text is not drawn

```x
(import cast/svg cast-svg-row)
(cast-svg-row (list ()) 0 (list (pair "0;4;9" "a") (pair "0;8" "b") (pair "0;2;3" "c")))
```
---
    "<text x=\"0\" y=\"10\" textLength=\"6\" text-decoration=\"underline line-through\">a</text><text x=\"12\" y=\"10\" textLength=\"6\" opacity=\"0.6\" font-style=\"italic\">c</text>"

## the picture

### each form of a row is a group shown from its moment to the next

Row 0 is "hi" at 0.5 seconds and "ho" at 1; with the 2 seconds the last
frame is held, the whole is 3.  The first form shows from a sixth of the
way to a third, the second from a third on, and the cursor is moved at
both.  The picture is 20 cells by 4 with 6 around them, drawn at 1.4
times its units.

```x
(spec-svg "{\"version\": 2, \"width\": 20, \"height\": 4}\n[0.5, \"o\", \"hi\"]\n[1.0, \"o\", \"\\rho\"]\n")
```
---
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 132 64\" width=\"184\" height=\"89\" font-family=\"ui-monospace,SFMono-Regular,Menlo,Consolas,'Liberation Mono',monospace\" font-size=\"10\" fill=\"#e5e5e5\" xml:space=\"preserve\">\n<style>.r,.c{animation-duration:3.000s;animation-timing-function:step-end;animation-iteration-count:infinite}text{white-space:pre}.r{visibility:hidden}.c{animation-name:c}@media (prefers-reduced-motion:reduce){.r,.c{animation:none}.e{visibility:visible}.c{visibility:hidden}}\n@keyframes c{16.6666%{visibility:visible;transform:translate(12px,0px)}33.3333%{visibility:visible;transform:translate(12px,0px)}}\n@keyframes k0{16.6666%{visibility:visible}33.3333%{visibility:hidden}}\n@keyframes k1{33.3333%{visibility:visible}}</style>\n<rect width=\"100%\" height=\"100%\" rx=\"4\" fill=\"#000000\"/>\n<g transform=\"translate(6,6)\">\n<g class=\"r\" style=\"animation-name:k0\"><text x=\"0\" y=\"10\" textLength=\"12\">hi</text></g>\n<g class=\"r e\" style=\"animation-name:k1\"><text x=\"0\" y=\"10\" textLength=\"12\">ho</text></g>\n<rect class=\"c\" width=\"6\" height=\"13\" fill=\"#e5e5e5\" opacity=\"0.6\"/>\n</g>\n</svg>\n"

### a row a later size adds is not drawn

The recording grows from 2 rows to 4 and writes on the fourth.

```x
(def picture (spec-svg "{\"version\": 2, \"width\": 20, \"height\": 2}\n[0.5, \"o\", \"top\"]\n[1.0, \"r\", \"20x4\"]\n[1.5, \"o\", \"\\u001b[4;1Hlow\"]\n"))
(list (not (null? (Str8 index-of ">top</text>" picture))) (null? (Str8 index-of ">low</text>" picture))
      (not (null? (Str8 index-of "viewBox=\"0 0 132 38\"" picture))))
```
---
    (#t #t #t)

## palettes

### a named colour is the palette's, and the first palette is the one in use

Red is the named colour 1.  The palette in use at first is `harmonised`,
whose red is `#d83838`; `xterm` draws it `#cd0000`.  No palette is named
`vt100`, and asking for it changes nothing.

```x
(import cast/look cast-paint cast-palette! cast-palettes)
(def first-red (cast-paint 1))
(def took (cast-palette! "xterm"))
(def xterm-red (cast-paint 1))
(def refused (cast-palette! "vt100"))
(def still (cast-paint 1))
(cast-palette! "harmonised")
(list (cast-palettes) first-red took xterm-red refused still (cast-paint 1))
```
---
    (("harmonised" "xterm") "#d83838" #t "#cd0000" #f "#cd0000" "#d83838")

### the player's stylesheet has the first palette's colours

`web/cast-player.css` sets `--x-cast-fg`, `--x-cast-bg` and the sixteen
`--x-cast-cN`: each is the `harmonised` palette's, so a page and a
picture of one recording agree.  Eighteen are looked for, and none is
missing.

```x
(import x/sys/file)
(import x/sys/bundle)
(import cast/look cast-palette)
(import cast/num cast-num)
(def css (File read-all (Str8 append (Bundle root "cast") "/web/cast-player.css")))
(def p (cast-palette "harmonised"))
(def rules
  (pair (Str8 append "--x-cast-fg: " (List ref 1 p) ";")
    (pair (Str8 append "--x-cast-bg: " (List ref 2 p) ";")
      (List map (fn (_ n) (Str8 append "--x-cast-c" (cast-num n) ": " (List ref n (List ref 3 p)) ";"))
        (List range 0 16)))))
(list (List length rules) (List length (List filter (fn (_ r) (null? (Str8 index-of r css))) rules)))
```
---
    (18 0)
