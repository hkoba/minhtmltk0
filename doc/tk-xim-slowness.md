# Slow display of pages with many form controls (Tk + XIM)

A page with a few hundred `<input>` elements can take 10 seconds or more
to appear on an X11 desktop that runs an input method (ibus, fcitx).
The time is not spent in minhtmltk or Tkhtml. It is spent in Tk, which
creates an X input context for every window. This note records the
cause, the measurements, the state of the fix in Tk, and what minhtmltk
does about it.

## Summary

- Tk up to 9.0.4 and 8.6.18 calls `XCreateIC` for **every** Tk window,
  on the first event of any kind that the window receives. Each call
  is a synchronous round trip to the XIM server. With ibus on the
  desktop measured here, one call takes 30 to 60 ms.
- The cost is per window, not per text field. A `frame` or a
  `ttk::checkbutton` costs as much as a `ttk::entry`.
- The fix is in Tk itself: ticket
  [5d52ad92fa](https://core.tcl-lang.org/tk/tktview/5d52ad92fa),
  released in **Tk 9.0.5 and 9.1.0**. It is on `core-8-6-branch` too,
  but 8.6.18, the latest 8.6 release when this was written
  (2026-12-18), does not have it.
- The rumoured workaround, `tk useinputmethods no` while the inputs
  are created, does not remove the cost. It moves it to the first
  event each window receives after the setting is turned on again.
- For Tk versions without the fix, `minhtmltk::lazyim install` keeps
  input methods off except while a text widget has the keyboard focus.
  See [Workaround in minhtmltk](#workaround-in-minhtmltk).

## Cause

`Tk_HandleEvent` in `generic/tkEvent.c` (Tk 9.0.2) contains:

```c
if ((winPtr->dispPtr->flags & TK_DISPLAY_USE_IM)) {
    if (!(winPtr->flags & (TK_CHECKED_IC|TK_ALREADY_DEAD))) {
        winPtr->flags |= TK_CHECKED_IC;
        if (winPtr->dispPtr->inputMethod != NULL) {
            CreateXIC(winPtr);
        }
    }
    ...
}
```

Three consequences follow from this code.

1. The input context is created when the window gets its first event
   (`ConfigureNotify`, `MapNotify`, `Expose`, ...), not when the
   widget is created. So the time shows up in the first `update`, not
   in the parse.
2. Every window is affected, whatever its class.
3. While `tk useinputmethods` is off, the window is not marked as
   checked. When the setting is turned on again, the window pays on
   its next event. This is why turning the setting off only during
   creation does not help.

Tk only ever uses the input context of the window that has the
keyboard focus (`TransferXEventsToTcl`, `TkpGetString`,
`Tk_SetCaretPos`). The contexts of all the other windows are never
used.

## Measurements

Machine: Fedora 44, MATE on X11, `tk-9.0.2-2.fc44`, ibus 1.5.34 with
ibus-mozc, `XMODIFIERS=@im=ibus`.

Plain Tk, 500 windows, time of the first `update`
([bench-windows.tcl](tk-xim-slowness/bench-windows.tcl)):

| Tk | `tk useinputmethods` | `ttk::entry` | `ttk::checkbutton` | `frame` | `XCreateIC` calls |
|---|---|---|---|---|---|
| 9.0.2 | 1 | 12.5 s | 19.7 s | 24.0 s | 504 |
| 9.0.2 | 0 | 0.12 s | 0.63 s | 0.08 s | 0 |
| 9.0.2 + fix 5d52ad92fa | 1 | 0.18 s | 0.41 s | 0.11 s | 2 |

minhtmltk, one form with 300 `<input type=text>`:

| Setup | First display | Scrolling through the whole page |
|---|---|---|
| Tk 9.0.2, input methods on | 12.3 s | 0.26 s |
| Tk 9.0.2, input methods off | 0.10 s | 0.30 s |
| Tk 9.0.2, off during the load, then on (the rumour) | 0.11 s | 15.8 s |
| Tk 9.0.2 + fix 5d52ad92fa, input methods on | 0.18 s | 0.15 s |

The cost of one `XCreateIC` depends on the session. On the desktop
above it was 30 to 60 ms. In a fresh Xvfb session with its own
`ibus-daemon` it was 1 to 4 ms. With no XIM server
(`XMODIFIERS=@im=none`, or Xvfb alone as in CI) it was 0.1 ms. So
the problem does not show up in CI.

## The fix in Tk

Ticket [5d52ad92fa](https://core.tcl-lang.org/tk/tktview/5d52ad92fa),
"TK ibus interaction slows down widget creation", was opened in 2021
and fixed in September 2026. Tk now creates the input context only
for toplevels and for the window that receives a `FocusIn`.

| Branch | Fixed in |
|---|---|
| 9.1 | 9.1.0 |
| 9.0 | 9.0.5 |
| 8.6 | `core-8-6-branch` only; not in 8.6.18 |

The 9.0 change applies to 9.0.2 without changes:
[tk-9.0.2-lazy-xic-5d52ad92fa.patch](tk-xim-slowness/tk-9.0.2-lazy-xic-5d52ad92fa.patch).
It was checked here on a Tk 9.0.2 built from source:

- The numbers in the tables above.
- Japanese input still works. In an Xvfb session with its own
  `ibus-daemon` and the anthy engine, `xdotool` typed `nihongo` into
  one `ttk::entry` and `aiu` into a second one after two Tabs. The
  entries received `にほんご` and `あいう`.

The patch was not checked against 8.6.

Fedora 44 ships Tk 9.0.2 (`tk`) and 8.6.17 (`tk8`), both without the
fix. [fedora-issue-draft.md](tk-xim-slowness/fedora-issue-draft.md)
is a draft of a request to update or backport.

## Workaround in minhtmltk

For Tk versions without the fix, `inputmethod.tcl` provides
`minhtmltk::lazyim`. It is not specific to the html widget: it sets
the input method policy of the whole application, so the application
has to ask for it.

```tcl
package require minhtmltk
minhtmltk::lazyim install
```

- Input methods are turned off for the display, and turned on only
  while a text widget (`Entry`, `TEntry`, `Text`, `Spinbox`,
  `TSpinbox`, `TCombobox`) has the keyboard focus.
  `minhtmltk::lazyim classes ?list?` reads or sets the classes.
- Of these, a widget does not get input methods if
  - its `-show` option is not empty (a password entry: the pre-edit
    text of an input method is shown in clear, and the input method
    may keep what was typed), or
  - it is disabled or readonly. Tk's `text` takes the focus on a click
    even with `-state disabled`, and so does a readonly
    `ttk::combobox`; without this rule a click on a read-only log
    turns input methods on, and every window that gets its first
    event after that pays for an input context.
- `minhtmltk::lazyim exclude w ?w ...?` takes single windows out, for
  example a `ttk::spinbox` that only holds a number; `include` puts
  them back. An application cannot do this with `tk useinputmethods 0`
  in its own `<FocusIn>` binding: the helper would no longer know the
  setting, and the next text widget would not get input methods back.
- `minhtmltk::lazyim filter cmdPrefix` replaces the rule above. The
  command is called with the window that has the focus and returns a
  boolean. `minhtmltk::lazyim wants w` is the built-in rule, for a
  filter that only adds to it. `filter {}` removes the filter.
- The rule is asked on `FocusIn` and `FocusOut` only. A widget whose
  state changes while it has the focus keeps the setting it got; call
  `minhtmltk::lazyim sync w` after the change if that matters.
- Tk creates the input context and calls `XSetICFocus` before the
  bindings of a `FocusIn` run. So after turning input methods on, the
  helper sends the `FocusIn` again with `event generate`.
- `install` does nothing where it is not needed: outside X11, when
  input methods are already off, and on a Tk that has the fix
  (9.0.5 or later). `install -force` skips the version check.
- `wish minhtmltk0.tcl ...` installs it. A program that uses
  minhtmltk as a library has to call it.

Limit: while a text widget has the focus, input methods are on, and
any window that gets its first event in that time pays for an input
context. Typing into a field and then scrolling through 300 controls
that were never shown cost 8.6 s in total here, about 30 ms per
control. The first display and scrolling without focus in a text
widget are not affected. Only the fix in Tk removes this.

In a plain Tk/ttk application (no html widget, about 85 windows,
Tk 9.0.2, ibus with mozc, about 75 ms per `XCreateIC`), counted with
`xic-count-shim`:

| Step | Time | `XCreateIC` calls |
|---|---|---|
| start-up | same as with input methods off | 0 |
| focus into a text widget | 0.35 to 0.42 s | 5 to 6 |
| first resize of the window while the text widget has the focus | 0.41 to 0.44 s | about 4 |
| second resize | 0.05 s | 0 |
| opening a second toplevel (37 windows) while the text widget has the focus | 0.54 s | about 6 |

With input methods simply on, start-up took about 6.5 s (90 calls).
Before disabled widgets were skipped, a click on a disabled text
widget followed by a resize cost 0.20 s (about 2 calls).

Counts taken under Xvfb with Xlib's built-in input method
(`XMODIFIERS=@im=none`, no window manager) are an upper bound, not an
estimate: there the first resize made 26 calls and the second
toplevel 43. The difference is not explained.

Checked the same way as the Tk fix: with the helper installed on the
unpatched Tk 9.0.2, the two entries received `にほんご` and `あいう`.

## Reproducing

```sh
cd doc/tk-xim-slowness
tclsh bench-windows.tcl 500 1 frame     # input methods on
tclsh bench-windows.tcl 500 0 frame     # off

gcc -shared -fPIC -o xic-count-shim.so xic-count-shim.c -ldl -lX11
LD_PRELOAD=$PWD/xic-count-shim.so tclsh bench-windows.tcl 500 1 frame
```

The second part prints how many times `XCreateIC` was called and how
long the calls took.
