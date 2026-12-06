"""给 CourseTable 窗口做一次「真点击」验证：找窗口 -> 截图 -> 可选地发一条鼠标消息 -> 再截图。

只往窗口队列里投消息（PostMessage），不动真实鼠标指针，不会打断人用电脑。
用法：
    python tools/click_test.py info                # 只打印窗口位置和大小，并截一张图
    python tools/click_test.py click X Y OUT.png  # 在客户区坐标 (X, Y) 点一下，然后截图
"""

import ctypes
import ctypes.wintypes as wt
import subprocess
import sys
import time

from PIL import ImageGrab

user32 = ctypes.windll.user32

# 不声明 DPI 感知的话，GetClientRect / ClientToScreen 给的是被缩放过的逻辑坐标，
# 而 ImageGrab 抓的是物理像素，两边对不上（这台机器是 150%）。
try:
    ctypes.windll.shcore.SetProcessDpiAwareness(2)
except Exception:
    user32.SetProcessDPIAware()

WM_MOUSEMOVE = 0x0200
WM_LBUTTONDOWN = 0x0201
WM_LBUTTONUP = 0x0202
MK_LBUTTON = 0x0001


def find_hwnd(exe="CourseTable.exe"):
    """按进程名找到主窗口句柄。"""
    out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq " + exe, "/FO", "CSV"],
                         capture_output=True)
    out.stdout = out.stdout.decode("gbk", "ignore")
    pids = []
    for line in out.stdout.splitlines():
        parts = [p.strip('"') for p in line.split('","')]
        if len(parts) >= 2 and parts[1].isdigit():
            pids.append(int(parts[1]))
    if not pids:
        raise SystemExit("没有找到 %s 进程" % exe)

    found = []

    @ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
    def cb(hwnd, _):
        pid = wt.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value in pids and user32.IsWindowVisible(hwnd):
            found.append(hwnd)
        return True

    user32.EnumWindows(cb, 0)
    if not found:
        raise SystemExit("进程在，但找不到可见窗口")
    return found[0]


def rect(hwnd):
    r = wt.RECT()
    user32.GetClientRect(hwnd, ctypes.byref(r))
    origin = wt.POINT(0, 0)
    user32.ClientToScreen(hwnd, ctypes.byref(origin))
    return origin.x, origin.y, r.right, r.bottom


def shot(path, ox, oy, w, h):
    ImageGrab.grab(bbox=(ox, oy, ox + w, oy + h)).save(path)
    print("截图 ->", path)


def click(hwnd, x, y):
    lp = (y << 16) | (x & 0xFFFF)
    user32.PostMessageW(hwnd, WM_MOUSEMOVE, 0, lp)
    user32.PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp)
    user32.PostMessageW(hwnd, WM_LBUTTONUP, 0, lp)
    print("已投递点击 (%d, %d)" % (x, y))


def scale_of(hwnd):
    dpi = user32.GetDpiForWindow(hwnd) if hasattr(user32, "GetDpiForWindow") else 96
    return (dpi or 96) / 96.0


def cell_center(hwnd, day, section):
    """按 QML 那边实际的排布算某个格子中心（物理像素）。

    顶部横幅高 = 宽 × 803/1920，表头 46、左侧节次栏 52、5 行平分剩下的高度，
    但每行不低于 92。全是逻辑像素，最后乘 DPI 缩放。
    """
    ox, oy, w, h = rect(hwnd)
    s = scale_of(hwnd)
    lw, lh = w / s, h / s
    top = lw * 803.0 / 1920.0
    header = 46.0
    grid_h = lh - top
    row_h = max(92.0, grid_h / 5.0)
    col_w = (lw - 52.0) / 7.0
    x = (52.0 + (day - 1) * col_w + col_w / 2) * s
    y = (top + header + (section - 1) * row_h + row_h / 2) * s
    return int(x), int(y)


MOUSEEVENTF_LEFTDOWN = 0x0002
MOUSEEVENTF_LEFTUP = 0x0004


def real_click(hwnd, x, y, hold_ms=0):
    """真的动鼠标点一下（PostMessage 那条路 Qt 不吃，只能上真家伙）。

    点完把光标位置放回去，尽量少打扰人。
    """
    user32.SetForegroundWindow(hwnd)
    time.sleep(0.2)
    old = wt.POINT()
    user32.GetCursorPos(ctypes.byref(old))
    ox, oy, _, _ = rect(hwnd)
    user32.SetCursorPos(ox + x, oy + y)
    time.sleep(0.05)
    user32.mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0)
    if hold_ms:
        time.sleep(hold_ms / 1000.0)
    user32.mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0)
    time.sleep(0.4)
    user32.SetCursorPos(old.x, old.y)
    print("真实点击 (%d, %d) 按住 %d ms" % (x, y, hold_ms))


def main():
    hwnd = find_hwnd()
    ox, oy, w, h = rect(hwnd)
    print("hwnd=0x%X 客户区原点=(%d,%d) 尺寸=%dx%d" % (hwnd, ox, oy, w, h))

    if len(sys.argv) >= 2 and sys.argv[1] in ("real", "reallong"):
        day, section, out = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
        hold = 900 if sys.argv[1] == "reallong" else 0
        x, y = cell_center(hwnd, day, section)
        print("格子 周%d 第%d大节 -> (%d, %d)" % (day, section, x, y))
        real_click(hwnd, x, y, hold)
        shot(out, ox, oy, w, h)
    elif len(sys.argv) >= 2 and sys.argv[1] == "probe":
        # 点某一个格子（按 星期/大节 给），然后截图存下来
        day, section, out = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
        x, y = cell_center(hwnd, day, section)
        print("格子 周%d 第%d大节 -> 物理坐标 (%d, %d)" % (day, section, x, y))
        click(hwnd, x, y)
        shot(out, ox, oy, w, h)
    elif len(sys.argv) >= 2 and sys.argv[1] == "click":
        x, y, out = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
        click(hwnd, x, y)
        shot(out, ox, oy, w, h)
    else:
        shot(sys.argv[2] if len(sys.argv) > 2 else "build/win.png", ox, oy, w, h)


if __name__ == "__main__":
    main()
