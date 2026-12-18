/*
 * LD_PRELOAD shim: count XCreateIC / XSetICFocus calls and the time
 * spent in XCreateIC. See doc/tk-xim-slowness.md.
 *
 *   gcc -shared -fPIC -o xic-count-shim.so xic-count-shim.c -ldl -lX11
 *   LD_PRELOAD=$PWD/xic-count-shim.so tclsh bench-windows.tcl 500 1 frame
 */
#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <dlfcn.h>
#include <stdarg.h>
#include <stdio.h>
#include <time.h>

static int nCreate, nFocus, nDestroy;
static double tCreate;

static double
now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

XIC
XCreateIC(XIM im, ...)
{
    static XIC (*real)(XIM, ...);
    char *n[8] = {0};
    void *v[8] = {0};
    int i = 0;
    va_list ap;
    double t;
    XIC ic;

    if (!real) real = dlsym(RTLD_NEXT, "XCreateIC");
    /* The argument list is name/value pairs ended by a NULL name. */
    va_start(ap, im);
    while (i < 8) {
	n[i] = va_arg(ap, char *);
	if (!n[i]) break;
	v[i] = va_arg(ap, void *);
	i++;
    }
    va_end(ap);
    t = now();
    ic = real(im, n[0], v[0], n[1], v[1], n[2], v[2], n[3], v[3],
	    n[4], v[4], n[5], v[5], n[6], v[6], n[7], v[7], NULL);
    tCreate += now() - t;
    nCreate++;
    return ic;
}

void
XSetICFocus(XIC ic)
{
    static void (*real)(XIC);
    if (!real) real = dlsym(RTLD_NEXT, "XSetICFocus");
    nFocus++;
    real(ic);
}

void
XDestroyIC(XIC ic)
{
    static void (*real)(XIC);
    if (!real) real = dlsym(RTLD_NEXT, "XDestroyIC");
    nDestroy++;
    real(ic);
}

__attribute__((destructor)) static void
report(void)
{
    fprintf(stderr,
	    "[xic] XCreateIC=%d (%.0fms total, %.1fms each) "
	    "XSetICFocus=%d XDestroyIC=%d\n",
	    nCreate, tCreate, nCreate ? tCreate / nCreate : 0.0,
	    nFocus, nDestroy);
}
