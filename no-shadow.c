/*
 * Keeps the shadow of LINE's windows from being shown.
 *
 * LINE draws it as eight thin windows around each of its own. Wine has these
 * bypass the window manager, which leaves them on top of every other program
 * and on every virtual desktop. Neither LINE nor Wine has a setting for it.
 */
#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <dlfcn.h>
#include <string.h>

/* 11 thick at 96 DPI and 13 at 120, so enough for 200% */
enum { THICKEST = 24 };

/* Programs that LINE starts, such as a browser, get this library too. */
static Bool is_lines(Display *display, Window window) {
  XClassHint class;
  Bool is;

  if (!XGetClassHint(display, window, &class))
    return False;
  is = class.res_name && !strcmp(class.res_name, "line.exe");
  XFree(class.res_name);
  XFree(class.res_class);
  return is;
}

static Bool is_shadow(Display *display, Window window) {
  XWindowAttributes is;
  Window owner;

  return XGetWindowAttributes(display, window, &is) && is.override_redirect &&
         is.depth == 32 && (is.width <= THICKEST || is.height <= THICKEST) &&
         XGetTransientForHint(display, window, &owner) &&
         is_lines(display, window);
}

int XMapWindow(Display *display, Window window) {
  static int (*map)(Display *, Window);

  if (!map)
    map = dlsym(RTLD_NEXT, "XMapWindow");
  return is_shadow(display, window) ? 1 : map(display, window);
}
