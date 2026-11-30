# PyInstaller runtime hook: point libmagic at the magic database bundled with
# the frozen app, so attachment type detection doesn't depend on the host
# having the libmagic-mgc package installed.
import os
import sys

os.environ.setdefault('MAGIC', os.path.join(sys._MEIPASS, 'magic.mgc'))
