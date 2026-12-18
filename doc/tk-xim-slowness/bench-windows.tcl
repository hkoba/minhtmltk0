# -*- mode: tcl; coding: utf-8 -*-
# Cost of the X input context (XIC) that Tk creates for its windows.
#
#   tclsh bench-windows.tcl ?count? ?useinputmethods? ?entry|check|frame?
#
# Run it on a display whose XIM server is a real input method (ibus,
# fcitx; XMODIFIERS=@im=ibus). Under Xvfb, or with XMODIFIERS=@im=none,
# there is nothing to wait for and the numbers are meaningless.
# See doc/tk-xim-slowness.md.
package require Tk
lassign $argv n im kind
if {$n eq ""} {set n 500}
if {$im eq ""} {set im 1}
if {$kind eq ""} {set kind entry}
tk useinputmethods $im
wm geometry . 600x400+50+50
set t0 [clock microseconds]
canvas .c; pack .c -fill both -expand 1
for {set i 0} {$i < $n} {incr i} {
    set w .c.w$i
    switch $kind {
        entry {ttk::entry $w -width 8}
        check {ttk::checkbutton $w}
        frame {frame $w -width 20 -height 10}
        default {error "unknown kind: $kind"}
    }
    place $w -x [expr {($i%20)*28}] -y [expr {($i/20)*4}]
}
set t1 [clock microseconds]
update
set t2 [clock microseconds]
puts [format "Tk %s  n=%d useinputmethods=%s kind=%s  create=%.0fms first-update=%.0fms" \
          [info patchlevel] $n [tk useinputmethods] $kind \
          [expr {($t1-$t0)/1000.}] [expr {($t2-$t1)/1000.}]]
exit
