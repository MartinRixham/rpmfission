"""Runs a command on a terminal, and checks what its podman (see test.sh) logs.

terminal-test.py <log> <command>...
"""
import fcntl
import os
import pty
import struct
import sys
import termios
import time

log, command = sys.argv[1], sys.argv[2:]
failed = False


def check(what, ok):
    global failed
    print("ok  " if ok else "FAIL", what, flush=True)
    failed |= not ok


def logged(text, seconds=10):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        with open(log) as f:
            if text in f.read():
                return True
        time.sleep(0.02)
    return False


def start():
    open(log, "w").close()
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp(command[0], command)
    # Resized at once, as a window is when it opens
    resize(fd, 90, 30)
    resize(fd, 91, 31)
    check("starts at the window's size", logged("started 91x31", 60))
    return pid, fd


def resize(fd, columns, lines):
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", lines, columns, 0, 0))


pid, fd = start()
check("zellij's arguments", logged("'attach', 'a  b']"))
check("TERM", logged("'TERM=foot'"))
check("the bundled config", logged('pane_frame_style "full"'))
check("the bundled prompt", logged("BASH_COLOR_PROMPT_VERSION="))
resize(fd, 120, 40)
check("a resize", logged("resized 120x40"))
resize(fd, 77, 22)
check("another resize", logged("resized 77x22"))
os.write(fd, b"\x03")
check("Ctrl-C reaches zellij", logged(r"read b'\x03'"))
os.write(fd, b"q")
check("the exit status", os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) == 7)

pid, fd = start()
os.close(fd)
check("closing the window", logged("closed"))
if failed:
    with open(log) as f:
        print(f.read())
sys.exit(failed)
