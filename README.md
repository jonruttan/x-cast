# x-cast

Terminal recording and playback written in
[x-lang](https://github.com/jonruttan/x-lang): a program run on a terminal
of its own, what it writes kept with its times in an
[asciicast](https://docs.asciinema.org/manual/asciicast/v2/) file, and that
file replayed.

    x -l cast -- rec [-c COMMAND] [--overwrite] FILE
    x -l cast -- play [-s SPEED] [-i SECONDS] FILE
    x -l cast -- cat FILE

    x -l cast -- rec demo.cast
    x -l cast -- rec -c 'ls -l' listing.cast
    x -l cast -- play -s 2 -i 1.5 demo.cast

## Install

It needs x-lang at the release `bundle.xon` declares.

    make install    copies the bundle to <share>/bundles/cast

## Recording

`rec` runs the shell `SHELL` names, or `-c`'s command with `sh -c`, on a
pseudo-terminal the size of the terminal it is started on. Every key goes
to the program and everything the program writes is shown, as if `rec`
were not there. The recording ends when the program does, and `rec` exits
with the program's status. A file that is there is left alone unless
`--overwrite` is given.

With no terminal, the program runs with no input on 80 columns by 24 rows.

## The file

The file is asciicast version 2: a header line, then a line an event.

    {"version": 2, "width": 80, "height": 24, "timestamp": 1504467315, "env": {"SHELL": "/bin/zsh", "TERM": "xterm-256color"}}
    [0.248848, "o", "\u001b[1;31mHello \u001b[32mWorld!\u001b[0m\r\n"]
    [4.050000, "r", "100x30"]
    [6.541828, "x", "0"]

The header carries the size, the unix time the recording began, the
command when `-c` gave one, and `SHELL` and `TERM`. An event is a time in
seconds from the start, a code and a text:

    o    what the program wrote, one event a read
    r    the terminal's new size, as COLSxROWS
    x    the program's exit status, the last event

`x` is version 3's code; a version 2 reader passes over a code it does
not know.

An event's text is UTF-8. A byte the program wrote that is no part of a
character is recorded as U+FFFD, a character cut by the end of a read is
recorded whole in the next event, and a NUL is an event of its own.

What is typed is not recorded.

## Replaying

`play` writes each output event when its time comes. `-s` multiplies the
pace: 2 is twice as fast, 0.5 half. `-i` cuts every wait longer than that
many seconds. While it plays, space stops and starts it, and q or C-c
ends it.

`cat` writes the output events with no waits.

Both read asciicast version 2 and version 3. A new size in a recording is
passed over: the terminal is the reader's, so a recording is best replayed
on one at least as large as the header says.

## Not yet

Frames rendered ahead with x-lib-vt, the page that plays them, an
animated SVG, recording a pane of x-tmux through `pipe-pane`, recorded
input, markers, and asciicast version 1.

## Tests

    make test     the suite
    make check    the suite against tests/contract/known-failures.txt

A recording is made of a real program on a pseudo-terminal, into a
temporary file the spec reads back.

## Licence

MIT No Attribution (MIT-0).
