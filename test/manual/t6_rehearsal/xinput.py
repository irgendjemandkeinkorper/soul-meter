"""Real keyboard and mouse input for an X display, through the XTEST extension (ctypes only).

The game sees these as hardware events from the X server. Nothing here talks to the game.
"""
import ctypes
import time

_x11 = ctypes.CDLL("libX11.so.6")
_xtst = ctypes.CDLL("libXtst.so.6")
_x11.XOpenDisplay.restype = ctypes.c_void_p
_x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
_x11.XDefaultRootWindow.restype = ctypes.c_ulong
_x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
_x11.XStringToKeysym.restype = ctypes.c_ulong
_x11.XStringToKeysym.argtypes = [ctypes.c_char_p]
_x11.XKeysymToKeycode.restype = ctypes.c_ubyte
_x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
_x11.XFlush.argtypes = [ctypes.c_void_p]
_x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
_x11.XFree.argtypes = [ctypes.c_void_p]
_x11.XQueryTree.argtypes = [
    ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),
    ctypes.POINTER(ctypes.c_uint),
]
_x11.XGetGeometry.argtypes = [
    ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_uint),
    ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_uint),
]
_x11.XSetInputFocus.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_ulong]
_xtst.XTestFakeMotionEvent.argtypes = [
    ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_ulong]
_xtst.XTestFakeButtonEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
_xtst.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]

_HANDLER = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p)
_ignore_errors = _HANDLER(lambda _display, _event: 0)


class XInput:
    def __init__(self, display):
        self._d = _x11.XOpenDisplay(display.encode())
        if not self._d:
            raise RuntimeError("cannot open display %s" % display)
        _x11.XSetErrorHandler(_ignore_errors)
        self.origin = (0, 0)
        self.counts = {"click": 0, "key": 0, "wheel": 0}

    def focus_game(self):
        """There is no window manager under Xvfb, so give the largest window the keyboard."""
        root = _x11.XDefaultRootWindow(self._d)
        r, p, n = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.c_uint()
        kids = ctypes.POINTER(ctypes.c_ulong)()
        _x11.XQueryTree(self._d, root, r, p, ctypes.byref(kids), n)
        best = None
        for i in range(n.value):
            x, y = ctypes.c_int(), ctypes.c_int()
            w, h, b, dp = (ctypes.c_uint() for _ in range(4))
            if _x11.XGetGeometry(self._d, kids[i], r, x, y, w, h, b, dp):
                area = w.value * h.value
                if best is None or area > best[0]:
                    best = (area, kids[i], x.value, y.value, w.value, h.value)
        if kids:
            _x11.XFree(kids)
        if best is None or best[0] < 10000:
            return None
        self.origin = (best[2], best[3])
        _x11.XSetInputFocus(self._d, best[1], 1, 0)
        _x11.XSync(self._d, 0)
        return best[2:]

    def move(self, x, y):
        _xtst.XTestFakeMotionEvent(
            self._d, -1, int(x) + self.origin[0], int(y) + self.origin[1], 0)
        _x11.XFlush(self._d)

    def click(self, x, y, settle=0.12, hold=0.06):
        self.move(x - 2, y - 1)
        time.sleep(0.03)
        self.move(x, y)
        time.sleep(settle)
        self.press_button(1, hold)
        self.counts["click"] += 1

    def press_button(self, button=1, hold=0.06):
        _xtst.XTestFakeButtonEvent(self._d, button, 1, 0)
        _x11.XFlush(self._d)
        time.sleep(hold)
        _xtst.XTestFakeButtonEvent(self._d, button, 0, 0)
        _x11.XFlush(self._d)

    def wheel(self, x, y, down=True, notches=1):
        self.move(x, y)
        time.sleep(0.05)
        for _ in range(notches):
            self.press_button(5 if down else 4, 0.02)
            time.sleep(0.04)
        self.counts["wheel"] += notches

    def key_code(self, name):
        return _x11.XKeysymToKeycode(self._d, _x11.XStringToKeysym(name.encode()))

    def key_down(self, name):
        _xtst.XTestFakeKeyEvent(self._d, self.key_code(name), 1, 0)
        _x11.XFlush(self._d)

    def key_up(self, name):
        _xtst.XTestFakeKeyEvent(self._d, self.key_code(name), 0, 0)
        _x11.XFlush(self._d)

    def key(self, name, hold=0.07, shift=False):
        if shift:
            self.key_down("Shift_L")
        self.key_down(name)
        time.sleep(hold)
        self.key_up(name)
        if shift:
            self.key_up("Shift_L")
        self.counts["key"] += 1

    def type(self, text):
        for char in text:
            self.key("space" if char == " " else char, 0.04, char.isupper())
            time.sleep(0.05)
