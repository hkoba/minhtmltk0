# minhtmltk — a minimal HTML viewer widget for Tcl/Tk

minhtmltk is a minimal webview library built on [Tkhtml 3](http://tkhtml.tcl.tk/),
written as sample code that shows how to drive Tkhtml3 from modern Tcl
(snit megawidget). It renders static HTML/CSS, handles links, forms,
images and text selection, and provides simple location/history
management. Navigation supports local files out of the box, and
http/https as an opt-in.

It is intentionally small: no JavaScript, no incremental loading, no
caching. If you need a real browser, see [hv3](http://tkhtml.tcl.tk/hv3.html);
if you want readable example code for embedding Tkhtml3, this project
is for you.

## Requirements

- Tcl/Tk 8.6 or later (developed with 9.0)
- Tkhtml 3
- tcllib (`snit`)
- tklib (`widget::scrolledwindow`, used for `<textarea>`)
- tcltls — optional, only needed for `https:`

## Running from the command line

`minhtmltk0.tcl` is a *modulino*: you can `source` it as a library, or
run it directly with `wish`.

```sh
# view a local file
wish minhtmltk0.tcl --file=tests/html/001.html

# render literal HTML
wish minhtmltk0.tcl --html='<h1>Hello, world!</h1>'

# browse the web (http/https needs --navigator=webnav)
wish minhtmltk0.tcl --navigator=webnav --uri=https://example.com/
```

Command-line options use POSIX long option style: `--name=value`, or a
bare `--name` for flags (meaning `--name=1`). Each `--name` maps to
the widget option `-name`.

Any remaining arguments are invoked as a widget method call and the
result is printed. The `Open` convenience method (command-line mode
only) navigates to a URI:

```sh
wish minhtmltk0.tcl --navigator=webnav Open http://localhost:8000/index.html
```

### Key bindings

| Key | Action |
|---|---|
| Up / Down / Left / Right | scroll by unit |
| space / Next (PageDown) | scroll down one page |
| Prior (PageUp) | scroll up one page |
| Alt-Left / Alt-Right | history back / forward |
| mouse wheel / Shift+wheel | scroll vertically / horizontally |
| `<<Copy>>` (usually Ctrl-C) | copy the selected text |

Text can be selected with the mouse (except on clickable elements).

## Using from a Tcl/Tk script

Source `minhtmltk0.tcl` and create the widget; or put the directory
on `auto_path` and `package require minhtmltk`. The library version is
in `::minhtmltk::version`.

```tcl
package require Tk
source /path/to/minhtmltk/minhtmltk0.tcl
# or: lappend auto_path /path/to/minhtmltk; package require minhtmltk

pack [minhtmltk .browser -file index.html] -fill both -expand yes
```

Relative `-file`/`-uri` values are resolved against `[pwd]`.

### Loading content

```tcl
.browser configure -html {<h1>Hello, world!</h1>}  ;# literal HTML
.browser nav loadURI other.html                    ;# navigate (fetch + replace + history)
.browser load $uri $html                           ;# low-level: replace content only
```

### Browsing http/https

The default navigator (`localnav`) handles local files only. Pass
`-navigator webnav` to enable http/https; stylesheets and images
referenced by the page are then fetched over http too.

```tcl
pack [minhtmltk .browser -navigator webnav \
          -uri https://example.com/] -fill both -expand yes
```

`-navigator` accepts a navigator type name (`localnav`, `webnav`) or a
navigator object you constructed yourself (e.g.
`[::minhtmltk::navigator::webnav %AUTO%]`). `https:` requires the
tcltls package, which is loaded on first use.

### Main options

| Option | Meaning |
|---|---|
| `-file`, `-uri` | URI to load (both are aliases of the navigator's `-uri`) |
| `-home` | URI to load when nothing else is loaded |
| `-html` | literal HTML to render |
| `-navigator` | navigator type name or object (creation-time only) |
| `-scrollbar` | which scrollbars to create: `both` (default), `vertical`, `horizontal`, `none` (creation-time only) |
| `-auto` | which scrollbars are hidden while the document fits: `both` (default), `vertical`, `horizontal`, `none` |
| `-script-type` | which `<script type=...>` values are executed as Tcl (see below) |
| `-allow-script` | whether documents may run Tcl; default depends on `-navigator` (see below) |
| `-debug` | when true, echo logged errors/messages to stderr (`-debug-fh`) |

### Pages with many form controls are slow to appear (X11 input methods)

On X11 with an input method running (ibus, fcitx), Tk before 9.0.5
makes a round trip to the input method for every window it creates.
A page with a few hundred `<input>` elements can then take 10 seconds
or more to appear. Tk 9.0.5 and 9.1.0 fix this. For older versions,
an application can ask for this policy:

```tcl
minhtmltk::lazyim install
```

Input methods are then off for the display, and on only while a text
widget (`Entry`, `TEntry`, `Text`, ...) has the keyboard focus.
Password entries (non-empty `-show`) and disabled or readonly widgets
do not count as text widgets. This
is a setting of the whole application, so the widget never does it on
its own; `wish minhtmltk0.tcl` does. The call does nothing where it is
not needed (other platforms, a fixed Tk, input methods already off).
`minhtmltk::lazyim uninstall` restores the previous setting.

```tcl
minhtmltk::lazyim exclude .port .count   ;# these never get an input method
minhtmltk::lazyim include .port          ;# undo
minhtmltk::lazyim filter {apply {w {     ;# or: your own rule
    expr {[minhtmltk::lazyim wants $w] && ![string match .log.* $w]}
}}}
```

`exclude` is for single widgets that take typed text but never need an
input method, such as a spinbox that only holds a number. `filter`
sets a command prefix that is called with the window that has the
focus and returns a boolean; it replaces the built-in rule, which is
available as `minhtmltk::lazyim wants $w`. The rule is asked when the
focus moves; after changing the state of the widget that has the
focus, call `minhtmltk::lazyim sync $w`. Details
and measurements: [doc/tk-xim-slowness.md](doc/tk-xim-slowness.md).

### Reading the document

`search` returns Tkhtml node handles for a CSS selector; the usual
Tkhtml node API applies. Unknown widget subcommands are forwarded to
the underlying Tkhtml widget.

```tcl
set node [.browser search h2]           ;# CSS selector -> node
[$node children] text                   ;# text content
$node property background-color         ;# computed style
.browser location get                   ;# current URI
.browser nav history list               ;# visited URIs
.browser nav history go-offset -1       ;# back
.browser state parameter get q          ;# query parameter of current URI
.browser See $node_or_selector          ;# scroll into view; 0 if not found
set img [.browser image capture]        ;# the rendered document as a photo image
```

`image capture` is Tkhtml's own `image` subcommand (`$w image` itself
is taken by minhtmltk's image loader); `image delete` the result when
done. With `-scrollbar none`, connect your own scrollbar through
`-xscrollcommand`/`-yscrollcommand` and `xview`/`yview`.

The widget does not take the keyboard focus when a document is loaded,
only when it is clicked; call `focus` yourself if it should have it
from the start.

### Events

Handlers can be attached globally or per node. The handler body is run
via `apply` with `self`, `win`, `node` (alias `this`), `event` and
`args` available.

```tcl
.browser on ready  { puts "document ready" }
.browser on click  { puts "clicked $node" }
.browser node event on $node click { puts "clicked exactly $node" }
```

Supported event names include `ready`, `click`, `mousedown`,
`mouseup`, `mouseover`, `mouseout`, `mousemove`, `change` and
`submit`.

Dispatch follows the browser model: a global handler runs once per
event with `node` bound to the innermost target, regardless of other
handlers. Handlers keyed by tag name or `tag.class` (`node event on h2
click ...`) bubble, so each matching ancestor is called once. A handler
registered on a specific node shadows the tag/class handlers for that
node (this is also how the built-in `<a>` navigation can be overridden
for one link). A handler can stop the remaining handlers of the same
event with `return -code break`.

Handlers are cleared whenever a document is loaded (`load`, `nav
loadURI`, `-html`). To keep one across documents, register it with
`-persistent`; this is allowed for global, tag and `tag.class` handlers
(not for node handles, which die with the document). Persistent
handlers run before the built-in ones, so they can prevent the default
action:

```tcl
.browser on -persistent ready { puts "another document is ready" }
.browser node event on -persistent a click {
    if {[string match app:* [$node attr href]]} {
        handle-app-link [$node attr href]
        return -code break     ;# skip the built-in navigation
    }
}
```

### Document scripts and `-allow-script`

A document can carry Tcl code: `<script type="tcl">...</script>` is
executed with `$self`/`$win` bound to the widget, and `on<event>`
attributes (`onclick`, `onchange`, ...) become event handlers. Since
such code runs with full interpreter access, it is gated by the
`-allow-script` option:

- If not given, it defaults to `yes` when the widget uses the default
  navigator (local files only, as before), and to `no` when
  `-navigator` is passed explicitly — a remote document fetched via
  `webnav` is not to be trusted.
- An explicit `-allow-script yes`/`no` always wins. For example, to
  browse a trusted scripted app over http:

```sh
wish minhtmltk0.tcl --navigator=webnav --allow-script \
    --uri=http://localhost:8000/trusted-app.html
```

Ignored scripts are recorded in the logger (visible on stderr with
`--debug=1`).

The `<script type="tcl">` handler itself lives in
`include/script-tag.tcl`. When run from the command line it is loaded
automatically; in library mode, source the include files yourself if
you want it:

```tcl
foreach inc [glob /path/to/minhtmltk/include/*.tcl] { source $inc }
```

`-script-type` selects which `type=` values count as Tcl, and
`-script-self` substitutes the object exposed to scripts.

## Navigator API — the read / load convention

The scheme machinery separates *fetching* from *replacing*:

- **`read`** = fetch only, no browser side effects. Each scheme
  handler implements `scheme <name> read $uriObj ?args?` and returns a
  response dict with keys `uri` (effective URI after redirects),
  `content-type` (`""` if unknown) and `body` (http adds `status`).
- **`load`** = content replacement on the widget
  (`.browser load $uri $html`), which also updates location/history.
- **`nav loadURI`** = the navigation entrance composing the two.

`read` is also available directly, e.g. to fetch bytes through
whatever schemes the navigator supports:

```tcl
set res [.browser nav read logo.png -mode binary]
dict get $res content-type   ;# => image/png
```

To support a new scheme, write a `snit::macro` defining
`scheme <name> read` (see `navigator/scheme/http.tcl`) and compose it
into a navigator type (see `navigator/webnav.tcl`).
`navigator/samplenav.tcl` is an annotated copy of `localnav`.

For schemes served by the application itself, the `-scheme-command`
option is simpler: any scheme the navigator has no handler for is
passed to this command prefix as `{*}$cmd $scheme $uriObj ?-mode
binary?`, and it returns the same response dict. Links, images and
stylesheets all go through it.

```tcl
proc app-read {scheme uriObj args} {
    dict create uri [$uriObj get] content-type text/html \
        body "<h1>[$uriObj path]</h1>"
}
pack [minhtmltk .browser -scheme-command app-read -uri app:/start]
```

## Using from Python (tkinter)

`python/` contains a tkinter binding: `HtmlView` wraps the widget, and
form controls, buttons and links can be handled by Python callables
(`view.on('submit', func)`), or whole pages served from Python through
an `app:` URI scheme. See [python/README.md](python/README.md).

```python
from minhtmltk import HtmlView
view = HtmlView(root, html='<form><input name=q><input type=submit></form>')
view.on('submit', lambda ev: print(ev.form.get_all()))
```

## For contributors (and coding agents)

- [CLAUDE.md](CLAUDE.md) — orientation: layout, how to run things, conventions.
- [doc/architecture.md](doc/architecture.md) — how the widget is assembled,
  document lifecycle, forms, event dispatch, navigators.
- [doc/tkhtml3-usage.md](doc/tkhtml3-usage.md) — the Tkhtml 3 commands this
  project relies on and their traps; links to the engine's own docs.

## Running the tests

```sh
cd tests
tclsh all.tcl                 # needs an X display
# or, headless:
xvfb-run -a tclsh all.tcl

# the Python binding
cd ../python/tests && xvfb-run -a python3 -m unittest
```

## License

BSD-style; see [LICENSE](LICENSE).
