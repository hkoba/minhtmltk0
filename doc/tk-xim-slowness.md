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
