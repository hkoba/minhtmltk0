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
#   minhtmltk::lazyim classes ?list?
#   minhtmltk::lazyim exclude ?window ...?
#   minhtmltk::lazyim include ?window ...?
#   minhtmltk::lazyim filter ?cmdPrefix?
#   minhtmltk::lazyim wants window
#   minhtmltk::lazyim sync window
#
# After [install], [tk useinputmethods] is off for the display, and on
# only while a window that [minhtmltk::lazyim wants] has the focus: its
# class is in [classes], it is not in [exclude], it is not a password
# entry (-show), and it is not disabled or readonly. [filter] replaces
# that rule. This is a setting of the whole application, not of one
# widget, so nothing here runs unless the application asks for it.

namespace eval ::minhtmltk::lazyim {
    # Classes of the widgets that take typed text.
    variable classes {Entry TEntry Text Spinbox TSpinbox TCombobox}

    # Windows that never get an input method, as a dict used as a set.
    variable excluded {}
    # Command prefix that [sync] calls with the focus window; it
    # returns a boolean. Empty means [wants].
    variable filter {}

    variable installed 0
    # What [sync] last asked for. [tk useinputmethods] itself stays 0
    # on a display without an input method, so tests read this.
    variable state 0
    # [tk useinputmethods] before [install], for [uninstall].
    variable saved 1

    variable binding {::minhtmltk::lazyim::sync %W}

    namespace export install uninstall needed installed state classes sync \
        exclude include filter wants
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

# Add windows that never get an input method, whatever their class;
# for example a spinbox that only holds a number. Returns the excluded
# windows. A window leaves the list when it is destroyed.
proc ::minhtmltk::lazyim::exclude args {
    variable excluded
    foreach w $args {
        if {![winfo exists $w]} {
            return -code error "bad window path name \"$w\""
        }
    }
    foreach w $args {
        if {[dict exists $excluded $w]} continue
        dict set excluded $w 1
        bind $w <Destroy> +[list ::minhtmltk::lazyim::forget %W]
    }
    resync
    dict keys $excluded
}

# Undo [exclude]. Returns the windows that are still excluded.
proc ::minhtmltk::lazyim::include args {
    variable excluded
    foreach w $args {
        dict unset excluded $w
    }
    resync
    dict keys $excluded
}

# Bound to <Destroy> of an excluded window. For a toplevel it is also
# called with each of its descendants, which are going away as well.
proc ::minhtmltk::lazyim::forget w {
    variable excluded
    dict unset excluded $w
}

# With no argument, return the filter; otherwise set it. The filter is
# a command prefix; [sync] calls it with the window that has the focus,
# and it returns true if that window is to get input methods. It
# replaces [wants], and can call [wants] to add to the built-in rule.
# An empty filter brings the built-in rule back.
proc ::minhtmltk::lazyim::filter args {
    variable filter
    if {[llength $args] > 1} {
        return -code error "wrong # args: should be \"filter ?cmdPrefix?\""
    }
    if {[llength $args]} {
        set filter [lindex $args 0]
        resync
    }
    set filter
}

# The built-in rule: true if window $w is one that text in the user's
# language is typed into.
proc ::minhtmltk::lazyim::wants w {
    variable classes
    variable excluded

    if {![winfo exists $w] || [winfo class $w] ni $classes
        || [dict exists $excluded $w]} {
        return 0
    }
    # A password entry: the pre-edit text of an input method is shown
    # in clear, and the input method may keep what was typed.
    if {![catch {$w cget -show} show] && $show ne ""} {
        return 0
    }
    # A widget that cannot be typed into. A disabled text widget and a
    # readonly combobox still take the focus on a click. The state of a
    # ttk widget is not always in its -state option, so ask instate
    # first.
    if {![catch {expr {[$w instate disabled] || [$w instate readonly]}} off]} {
        return [expr {!$off}]
    }
    if {![catch {$w cget -state} st] && $st in {disabled readonly}} {
        return 0
    }
    return 1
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
# if the focus is now in a window that is to get them, off otherwise.
#
# The rule is only asked here, when the focus moves. An application
# that changes the state of the widget that has the focus (for example
# from readonly to normal) calls [minhtmltk::lazyim sync $w] itself.
proc ::minhtmltk::lazyim::sync w {
    variable installed
    variable state
    variable filter

    if {!$installed || ![winfo exists $w]} return
    set focus [focus -displayof $w]
    if {$focus eq ""} {
        set on 0
    } elseif {$filter eq ""} {
        set on [wants $focus]
    } else {
        set on [expr {[uplevel #0 [list {*}$filter $focus]] ? 1 : 0}]
    }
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

# The rule changed ([exclude], [include], [filter]): apply it to the
# window that has the focus now.
proc ::minhtmltk::lazyim::resync {} {
    variable installed
    if {$installed} {
        sync .
    }
}
