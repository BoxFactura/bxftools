# PyInstaller runtime hook: make file-magic use the libmagic and the magic
# database bundled with the frozen app, so attachment type detection doesn't
# depend on the host having libmagic1 or libmagic-mgc installed.
#
# file-magic loads the library with ctypes.util.find_library('magic'), which
# only searches the host's library cache and returns None when libmagic isn't
# installed there. PyInstaller doesn't redirect that lookup on Linux.
import ctypes.util
import os
import sys

os.environ.setdefault('MAGIC', os.path.join(sys._MEIPASS, 'magic.mgc'))

_find_library = ctypes.util.find_library


def _find_bundled_library(name):
    if name == 'magic':
        return os.path.join(sys._MEIPASS, 'libmagic.so.1')
    return _find_library(name)


ctypes.util.find_library = _find_bundled_library
