"""Hades (1145360): run as a native Wayland window.

Under X11 (XWayland), Wine drops raw mouse motion until an input device is
plugged in after the game starts. Hades finds what's under the cursor from
raw motion, so menu items never highlighted on hover: only clicks worked.
Wine's Wayland driver gets mouse motion straight from Hyprland and doesn't
have this problem.

Runs in the "early" stage, before Proton reads its settings from the
environment, so it works without any Steam launch options.
"""

from protonfixes import util


def early() -> None:
    util.set_environment('PROTON_ENABLE_WAYLAND', '1')


def main() -> None:
    """Nothing to do later: ProtonFixes calls main() on every local fix."""
