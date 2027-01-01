# x-cast

Terminal recording and playback written in
[x-lang](https://github.com/jonruttan/x-lang): a program run on a terminal
of its own, what it writes kept with its times in an
[asciicast](https://docs.asciinema.org/manual/asciicast/v2/) file, that
file replayed on a terminal, and rendered to frames a web page plays, to
an animated picture or to a GIF.

<p align="center"><img src="docs/demo.svg" alt="A terminal: x-cast records cal, replays the recording, and renders it to a picture" width="720"></p>

    x -l cast -- rec [-c LINE] [--script SCRIPT] [--size COLSxROWS] [--overwrite] FILE
    x -l cast -- play [-s SPEED] [-i SECONDS] FILE
    x -l cast -- cat FILE
    x -l cast -- pipe [--size COLSxROWS] [--snapshot LINE] [--cursor COL,ROW] FILE
    x -l cast -- render [-i SECONDS] [-o OUT] [--page | --svg | --gif] [--palette NAME] FILE
    x -l cast -- edit [--from SECONDS] [--to SECONDS] [-s SPEED] [-i SECONDS] [-o OUT] FILE

    x -l cast -- rec demo.cast
    x -l cast -- rec -c 'ls -l' listing.cast
    x -l cast -- play -s 2 -i 1.5 demo.cast
    x -l cast -- edit --from 3 -i 1 -o short.cast demo.cast
    x -l cast -- render --page -o demo.html demo.cast
    x -l cast -- render --svg -o demo.svg demo.cast
    x -l cast -- render --gif -o demo.gif demo.cast

## Install

It needs x-lang v0.74.0 or later, and two libraries, each installed the
same way:

    x --install-bundle https://github.com/jonruttan/x-lib-vt/releases/download/v0.2.0/bundle.pin.xon
    x --install-bundle https://github.com/jonruttan/x-lib-gfx/releases/download/v0.3.0/bundle.pin.xon
    x --install-bundle https://github.com/jonruttan/x-cast/releases/latest/download/bundle.pin.xon

The libraries are wanted at exactly the versions `bundle.xon` declares,
and one version of a library is installed at a time.

From a checkout, `make install` copies the bundle to
`<share>/bundles/cast`.

## Recording

`rec` runs the shell `SHELL` names, or `-c`'s command with `sh -c`, on a
pseudo-terminal the size of the terminal it is started on. Every key goes
to the program and everything the program writes is shown, as if `rec`
were not there. The recording ends when the program does, and `rec` exits
with the program's status. A file that is there is left alone unless
`--overwrite` is given.

On a terminal `rec` says that the recording has begun, and, for a shell,
that leaving the shell ends it; then that it has ended. The recorded
shell's prompt is the same prompt again, so nothing else shows that a
recording is running. Neither line is recorded.

With no terminal, the program runs with no input on 80 columns by 24 rows.

`--render` writes the frames a page plays as the recording ends, beside
the recording: `demo.frames.json` for `demo.cast`. It is `render -o` run on
the file, and `-i` cuts its gaps the same way. No frames are written when
nothing was recorded.

    x -l cast -- rec --render demo.cast

A recording holds everything the program wrote, a notice it prints only
on its first run among it. Run the program once before it is recorded.

### From a script

`--script` gives the keys to a file, so that a recording can be made
again: `rec` types what the file lists and leaves the terminal's own keys
alone. What the program writes is still shown as it is recorded.

    x -l cast -- rec --script demo.script --size 60x24 -c bash demo.cast

A script is text, a line a step:

    type TEXT       TEXT, a character at a time
    key NAME ...    enter tab escape space backspace up down left right,
                    and ctrl-a to ctrl-z
    wait SECONDS    nothing, for that long
    until TEXT      nothing, until the program has written TEXT since
                    the last key
    pace SECONDS    the wait after each key from here on (0.05 at first)
    limit SECONDS   the longest an until waits from here on (30 at first)

A line that is blank or begins with `#` is no step.

    until $
    type ls -l
    key enter
    until $
    wait 2

`until` is what keeps a script from typing ahead of a program that takes
a while: it waits for the prompt, however long the command before it
took. An `until` that is not answered within its limit ends the
recording, and `rec` says which line it was and exits with status 1; so
does a script that cannot be read or has a line that is no step, before
anything is recorded.

When the script ends, the recording does: the program's terminal is
taken away, `rec` exits with status 0, and the file has no exit event. Its
last event writes nothing and marks the time the script ended, so a `wait`
that ends a script holds the last screen for that long. A program that
ends first, a shell the script types `exit` to, ends the recording as it
does without a script.

`--size` is the size of the terminal recorded on; without it, the size
of the terminal `rec` is started on.

## The file

The file is asciicast version 2: a header line, then a line an event.

    {"version": 2, "width": 80, "height": 24, "timestamp": 1504467315, "env": {"SHELL": "/bin/zsh", "TERM": "xterm-256color"}}
    [0.248848, "o", "\u001b[1;31mHello \u001b[32mWorld!\u001b[0m\r\n"]
    [4.050000, "r", "100x30"]
    [6.541828, "x", "0"]

The header carries the size, the unix time the recording began, and
`SHELL` and `TERM`. `-c`'s line is not in it: a recording is published,
and the line names the paths of the machine it was made on. An event is
a time in seconds from the start, a code and a text:

    o    what the program wrote, one event a read
    r    the terminal's new size, as COLSxROWS
    x    the program's exit status, the last event

`x` is version 3's code; a version 2 reader passes over a code it does
not know.

An event's text is UTF-8. A byte the program wrote that is no part of a
character is recorded as U+FFFD, a character cut by the end of a read is
recorded whole in the next event, and a NUL is an event of its own.

What is typed is not recorded.

## Recording what is piped in

`pipe` records a terminal some other program holds: what that program
sends its terminal is piped to `pipe`, and each read is an event with the
time it came. The recording ends when the pipe does. There is no exit
event, since no program was run, and no new size is seen.

    x -l cast -- pipe [--size COLSxROWS] [--snapshot LINE] [--cursor COL,ROW] FILE

`--size` is the terminal's size, 80x24 when it is not given: a pipe does
not say. A pipe carries what is written from now on, to a screen that is
not blank, so a recording can begin with a snapshot: `--snapshot` runs
LINE with `sh -c`, and its output, the screen's rows as text, is the
first event, drawn from the top of a cleared screen. `--cursor` is where
the cursor is put after it, column then row from 0; without it the
cursor is left after the last row that is not blank.

### A tmux pane

tmux's `pipe-pane` is such a pipe, of one pane, and tmux fills in the
pane's size, cursor and id. From a shell in the pane to record:

    tmux pipe-pane -o 'x -l cast -- pipe --overwrite \
        --size #{pane_width}x#{pane_height} --cursor #{cursor_x},#{cursor_y} \
        --snapshot "tmux capture-pane -e -p -t #{pane_id}" demo.cast'

    tmux pipe-pane        # stops it

The same works in [x-tmux](https://github.com/jonruttan/x-tmux), as
`x -l tmux -- pipe-pane` and `x -l tmux -- capture-pane`.

The recording is of the pane alone: other panes, the borders and the
status line are not in it.

## Replaying

`play` writes each output event when its time comes. `-s` multiplies the
pace: 2 is twice as fast, 0.5 half. `-i` cuts every wait longer than that
many seconds. While it plays, space stops and starts it, and q or C-c
ends it.

`cat` writes the output events with no waits.

Both read asciicast version 2 and version 3. A new size in a recording is
passed over: the terminal is the reader's, so a recording is best replayed
on one at least as large as the header says.

## Editing

`edit` writes a recording again with other times: what `-s` and `-i` do
to a replay, kept in a file, and the start and the end cut.

    x -l cast -- edit -i 1 -o short.cast demo.cast
    x -l cast -- edit --from 3 --to 20 -s 1.5 -o part.cast demo.cast

    --from SECONDS   begin at that second of the recording
    --to SECONDS     end at that second of the recording
    -i SECONDS       a wait longer than that many seconds is that many
    -s SPEED         every wait divided by SPEED
    -o OUT           the file written; without it, standard output

`--from` and `--to` are in the recording's own time, whatever `-i` and
`-s` are; a wait is capped before it is divided.

A cut start is not thrown away, for the screen at the cut is the work of
what was written before it. Its output and its new sizes are kept, all
at time 0, so the copy begins with the screen as it was; its markers and
recorded input are left out. Events past a cut end are left out, the
exit status among them.

Only the times are written anew. The header and each event's text are
the file's own bytes, and a version 3 recording stays version 3. A
recording is not written over itself: `-o` names another file.

## Rendering for a page

`render` feeds the recording's output to a screen of
[x-lib-vt](https://github.com/jonruttan/x-lib-vt), as a terminal would read
it, and writes the rows that changed after each event as a frame. The
frame file is what a page needs to show the recording: the page has no
terminal of its own and reads no escape sequence.

    x -l cast -- render -o demo.frames.json demo.cast
    x -l cast -- render -i 2 --page -o demo.html demo.cast

`-o` names the file; without it the frames go to standard output. `-i`
cuts every gap longer than that many seconds. Events less than a sixtieth
of a second apart are one frame. A new size in the recording is a frame
of every row at that size.

`--page` writes a whole page instead, with the frames, the player and its
stylesheet inside it: one file to open or to publish.

### In a page of your own

`web/cast-player.js` and `web/cast-player.css` are the player; `make
install` copies them with the bundle. A page loads both and gives the
player a `div`:

    <link rel="stylesheet" href="cast-player.css">
    <div class="x-cast" data-src="demo.frames.json"></div>
    <script src="cast-player.js"></script>

    data-src        the frame file
    data-autoplay   start playing when the page loads
    data-loop       start again at the end
    data-speed      the pace: 2 is twice as fast
    data-poster     the second shown before it is played

The frames can sit in the page instead of in a file, in a `script`
element of type `application/json` inside the `div`. A page can hold any
number of recordings.

A click on the screen, the button, or space when the player has the
focus stops and starts it; the left and right arrows step five seconds;
the last button changes the speed. A reader who asks for reduced motion
is not autoplayed to.

The colours are CSS custom properties on `.x-cast`: `--x-cast-fg` and
`--x-cast-bg` for the terminal's own, and `--x-cast-c0` to `--x-cast-c15`
for the sixteen named colours, which are the `harmonised` palette's unless
a page sets them. The font is the element's `font`.

### On a site or a blog

A site made of files, GitHub Pages say, keeps a frame file for each
recording and no player: the two files of the player are served at
`https://jonruttan.github.io/x-cast/`, as they are on this repository's
main branch.

    casts/demo.frames.json

A post written in Markdown takes three lines as they are, for Markdown
passes HTML through:

    <link rel="stylesheet" href="https://jonruttan.github.io/x-cast/cast-player.css">
    <div class="x-cast" data-src="/casts/demo.frames.json" data-poster="3"></div>
    <script src="https://jonruttan.github.io/x-cast/cast-player.js"></script>

A site that has to stand by itself copies `web/cast-player.css` and
`web/cast-player.js` beside its pages and links to its copies. They are
then that site's to keep in step.

A post with several recordings loads the stylesheet and the script once,
the script after the last `div`. `data-src` is read as a link in the page
is: a name without a leading `/` is beside the page, and on a project's
site, whose address ends in the repository's name, a leading `/` is the
host's root and not the project's.

The frame file is fetched, so the page is one a server sent: a page
opened from a disk fetches nothing, and there the frames sit in the page,
or `--page` writes the whole of it. A frame file on another host is read
only when that host allows it, with an `Access-Control-Allow-Origin`
header; GitHub Pages sends one. A file that cannot be fetched leaves its
name and the reason where the player would be.

A screen wider than the column it sits in is drawn in smaller type, to
the column's width. Every rule of the stylesheet is under `.x-cast`, so a
theme's rules for `pre`, `div`, `span` and `button` give way to the
player's own.

Where a host runs no script, a README or a comment, the animated picture
below is the form to use.

### An animated picture

`--svg` writes an SVG file that plays by itself, for a place that runs no
script: a README on a code host shows it as an image.

    x -l cast -- render -i 2 --svg -o demo.svg demo.cast

    ![demo](demo.svg)

It is animated by CSS alone. Each form a row takes is drawn once, and
shown from the moment the row took it to the moment it changed; the
cursor is one rectangle that moves. The picture plays, holds its last
frame for two seconds, and starts again. A reader who asks for reduced
motion sees the last frame, still.

The picture keeps the size the recording began at: rows a later size
adds are not drawn. It does not blink. Its colours are a palette's, written
into it. It is built whole before it is written, so it takes more memory
than a frame file does, and a long recording makes a large picture: it
suits a short one.

The picture at the top of this page is `docs/demo.svg`, rendered from
`docs/demo.cast`; `docs/demo.script` is the script that recording was
made from, and says how both are made.

### An animated GIF

`--gif` writes a GIF, for a place that shows neither a script nor an
SVG's animation: a chat message, a slide, a mail.

    x -l cast -- render -i 2 --gif -o demo.gif demo.cast

The text is drawn here, in Roboto Mono, the face
[x-lib-gfx](https://github.com/jonruttan/x-lib-gfx) ships, at 15 pixels
an em with its edges anti-aliased: a cell is 9 pixels by 18, and the
picture is the screen with a cell's width around it. Each frame holds
only the cells that changed, on top of the frame before. It loops for
ever, holding its last frame for two seconds.

The colours are a palette's. A GIF has 256: each pair of a text colour and
a background takes up to four, and a colour met after the 256th is drawn
as the nearest of them. A GIF's delays are hundredths of a second, and
browsers show one under two hundredths as ten, so changes closer than
that are one frame.

One face is drawn: bold and italic text look as plain text does, and a
character Roboto Mono has not is its missing-glyph box. It does not
blink, and it keeps the size the recording began at. Writing it is slow
where much of the screen changes at once: x-lang's GIF encoder is plain
x-lang.

### The colours

A recording names most of its colours by number, the terminal's own two
and sixteen more, and a picture has to give each a value. `--palette`
names the values `--page`, `--svg` and `--gif` draw with:

    x -l cast -- render --svg --palette xterm -o demo.svg demo.cast

    harmonised   xterm's colours, made to be read on black; the one
                 used when none is named
    xterm        xterm's colours as xterm draws them

In `harmonised` a colour whose contrast with the black background is
under 4.5 to 1, what WCAG 2 asks of text, is mixed toward white by the
fewest thirty-seconds that bring it there. Four change: red `#cd0000`
to `#d83838`, blue `#0000ee` to `#6868f5`, magenta `#cd00cd` to
`#cf08cf` and bright blue `#5c5cff` to `#6161ff`. The same four are a
little lighter as backgrounds.

A frame file holds the numbers and no values, so `--palette` without one
of the three is refused: the page that plays a frame file sets the
colours, with the custom properties above.

### The frame file

One JSON object, a frame a line:

    {"version": 1, "cols": 80, "rows": 24, "frames": [
    [500, 4, 0, [[0, [0, "$ ls"]]]],
    [1250, 3, 1, [[1, [1, "dir"]]]]
    ], "styles": [[0, null, null], [1, 2, null]], "duration": 1250}

A frame is its time in milliseconds, the cursor's column and row (-1 and
-1 when it is hidden), and the rows that changed; after a new size, the
columns and rows follow. A row is its number and its runs, a style's
number then a text, over and over; cells past the last run are blank.
Rows and columns count from 0.

A style is its flags, its foreground and its background. The flags are 1
bold, 2 dim, 4 italics, 8 underscore, 16 blink, 32 reverse, 64 hidden and
128 strikethrough. A colour is `null` for the terminal's own, 0 to 15 for
one of the sixteen named, and `"#rrggbb"` for any other: one of the 256
is written as xterm's colour for it.

The player does not blink, and a character two cells wide is as wide as
the page's font draws it.

## Not yet

Recorded input, markers, and asciicast version 1.

## Tests

    make test     the suite
    make check    the suite against tests/contract/known-failures.txt

A recording is made of a real program on a pseudo-terminal, into a
temporary file the spec reads back. The suite needs x-lib-vt and
x-lib-gfx where the bundle kit looks: beside this checkout, or under
`X_BUNDLE_DIR`.

## Licence

MIT No Attribution (MIT-0).
