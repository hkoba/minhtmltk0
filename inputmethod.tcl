# -*- mode: tcl; coding: utf-8 -*-

# ::minhtmltk::lazyim -- use X input methods only where text is typed.
#
# Tk before 9.0.5 creates an X input context (XCreateIC) for every
# window on the first event the window receives. With an input method
# such as ibus that is a round trip of tens of milliseconds for each
# window, so a page with a few hundred form controls takes many seconds
# to appear. Tk only uses the context of the window that has the
# keyboard focus. See doc/tk-xim-slowness.md.
#
#   minhtmltk::lazyim install ?-force?
#   minhtmltk::lazyim uninstall
#
# After [install], [tk useinputmethods] is off for the display, and on
# only while a window whose class is in [minhtmltk::lazyim classes] has
# the focus. This is a setting of the whole application, not of one
# widget, so nothing here runs unless the application asks for it.

namespace eval ::minhtmltk::lazyim {
    # Classes of the widgets that take typed text.
    variable classes {Entry TEntry Text Spinbox TSpinbox TCombobox}

    variable installed 0
    # What [sync] last asked for. [tk useinputmethods] itself stays 0
    # on a display without an input method, so tests read this.
    variable state 0
    # [tk useinputmethods] before [install], for [uninstall].
    variable saved 1

    variable binding {::minhtmltk::lazyim::sync %W}

    namespace export install uninstall needed installed state classes sync
    namespace ensemble create
}

# True if Tk creates input contexts only for the windows that get the
# focus (ticket 5d52ad92fa).
proc ::minhtmltk::lazyim::tk-has-fix {{version ""}} {
    if {$version eq ""} {
        set version $::tk_patchLevel
    }
    if {[package vcompare $version 9.0] >= 0} {
        expr {[package vcompare $version 9.0.5] >= 0}
    } else {
        # On core-8-6-branch, but 8.6.18 does not have it; 8.6.19 is
        # the release it is expected in.
        expr {[package vcompare $version 8.6.19] >= 0}
    }
}

# True if [install] would change anything: X11, an input method in
# use, and a Tk without the fix.
proc ::minhtmltk::lazyim::needed {} {
    expr {[tk windowingsystem] eq "x11"
          && [tk useinputmethods]
          && ![tk-has-fix]}
}

proc ::minhtmltk::lazyim::installed {} {
    variable installed
    set installed
}

proc ::minhtmltk::lazyim::state {} {
    variable state
    set state
}

# With no argument, return the classes; otherwise set them.
proc ::minhtmltk::lazyim::classes args {
    variable classes
    if {[llength $args] > 1} {
        return -code error "wrong # args: should be \"classes ?list?\""
    }
    if {[llength $args]} {
        set classes [lindex $args 0]
    }
    set classes
}

# Returns 1 if the policy is in effect afterwards, 0 if it was not
# needed. -force installs it without asking [needed].
proc ::minhtmltk::lazyim::install args {
    variable installed
    variable state
    variable saved
    variable binding

    set force 0
    foreach arg $args {
        if {$arg ne "-force"} {
            return -code error "unknown option \"$arg\": must be -force"
        }
        set force 1
    }
    if {$installed} {
        return 1
    }
    if {!$force && ![needed]} {
        return 0
    }
    set saved [tk useinputmethods]
    set installed 1
    set state 0
    tk useinputmethods 0
    foreach ev {<FocusIn> <FocusOut>} {
        bind all $ev +$binding
    }
    # A text widget may have the focus already.
    sync .
    return 1
}

proc ::minhtmltk::lazyim::uninstall {} {
    variable installed
    variable state
    variable saved
    variable binding

    if {!$installed} return
    foreach ev {<FocusIn> <FocusOut>} {
        set rest {}
        foreach line [split [bind all $ev] \n] {
            if {$line ne $binding} {
                lappend rest $line
            }
        }
        bind all $ev [join $rest \n]
    }
    set installed 0
    set state 0
    tk useinputmethods $saved
}

# Bound to FocusIn and FocusOut of every window: turn input methods on
# if the focus is now in a text widget, off otherwise.
proc ::minhtmltk::lazyim::sync w {
    variable installed
    variable state
    variable classes

    if {!$installed || ![winfo exists $w]} return
    set focus [focus -displayof $w]
    set on [expr {$focus ne "" && [winfo class $focus] in $classes}]
    if {$on == $state} return
    set state $on
    tk useinputmethods -displayof $w $on
    if {$on} {
        # Tk creates the input context and calls XSetICFocus before the
        # bindings of a FocusIn run, so that FocusIn came too early.
        # Send it again now that input methods are on. The nested call
        # of this procedure returns at the check above.
        event generate $focus <FocusIn>
    }
}
