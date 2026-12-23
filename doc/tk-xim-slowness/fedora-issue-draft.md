# Draft: Fedora bug report for `tk`

Where: Red Hat Bugzilla, product Fedora, component `tk`, version 44.
The same text can be used for `tk8` with the versions changed; see the
last section.

---

**Summary:** tk: creating many widgets is very slow when ibus is running (fixed upstream in 9.0.5, ticket 5d52ad92fa)

**Description of problem:**

Tk 9.0.2 creates an X input context (`XCreateIC`) for every Tk window,
on the first event the window receives. Each call is a synchronous
round trip to the XIM server. With ibus this takes tens of
milliseconds, so a window with a few hundred widgets takes 10 to 25
seconds to appear. During that time the application does not respond.

Upstream fixed this in ticket 5d52ad92fa, "TK ibus interaction slows
down widget creation":
https://core.tcl-lang.org/tk/tktview/5d52ad92fa

The fix is in Tk 9.0.5 and 9.1.0. Tk now creates the input context
only for toplevels and for the window that receives the focus.

**Version-Release number of selected component:**

tk-9.0.2-2.fc44.x86_64
ibus-1.5.34-4.fc44.x86_64, ibus-mozc-2.29.5111.102-18.fc44.x86_64
MATE on X11, `XMODIFIERS=@im=ibus`

**How reproducible:** Always, on an X11 session with ibus running.

**Steps to reproduce:**

1. Save this as `bench.tcl`:

   ```tcl
   package require Tk
   tk useinputmethods [lindex $argv 0]
   canvas .c; pack .c -fill both -expand 1
   for {set i 0} {$i < 500} {incr i} {
       frame .c.w$i -width 20 -height 10
       place .c.w$i -x [expr {($i%20)*28}] -y [expr {($i/20)*4}]
   }
   set t0 [clock milliseconds]
   update
   puts "first update: [expr {[clock milliseconds] - $t0}] ms"
   exit
   ```

2. `tclsh bench.tcl 1`
3. `tclsh bench.tcl 0`

**Actual results:**

```
$ tclsh bench.tcl 1
first update: 23952 ms
$ tclsh bench.tcl 0
first update: 76 ms
```

An `LD_PRELOAD` shim that counts the calls shows 504 calls of
`XCreateIC`, 30 to 60 ms each.

**Expected results:**

About 0.1 s in both cases, as with Tk 9.0.5.

**Additional info:**

The upstream change to `generic/tkEvent.c` on `core-9-0-branch`
(GitHub mirror commit 1c4f85c41b, 2026-09-25) applies to 9.0.2
without changes. I built Tk 9.0.2 with only that change:

```
$ tclsh bench.tcl 1
first update: 109 ms        (XCreateIC called 2 times)
```

Japanese input still works with the patched build. I checked this in
an Xvfb session with its own ibus-daemon and the anthy engine: text
typed with xdotool into two `ttk::entry` widgets arrived as hiragana
in both, also after moving the focus with Tab.

Please update `tk` to 9.0.5 or later, or backport that change. The
patch against 9.0.2 is attached.

Python is affected through tkinter: `python3-tkinter` on Fedora 44
uses this Tk (`tkinter.Tcl().eval("info patchlevel")` gives 9.0.2).

---

## Notes for filing

- Attach `tk-9.0.2-lazy-xic-5d52ad92fa.patch` from this directory.
- The numbers are from one machine. `XCreateIC` took 1 to 4 ms in a
  fresh Xvfb session with its own ibus-daemon, so the slowdown is
  smaller there (about 1 s for 500 widgets).
- `tk8` (tk8-8.6.17-2.fc44) has the same code. Upstream has the fix on
  `core-8-6-branch`, but no 8.6 release contains it yet (8.6.18 does
  not). I did not test a backport to 8.6.17, so a report for `tk8`
  should say that.
- Check first that nobody has filed this already: search Bugzilla for
  "tk ibus slow" and "5d52ad92fa".
