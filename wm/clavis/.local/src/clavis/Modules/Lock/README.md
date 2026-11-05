# Lock screen styles

Settings Center → Theme → Lock screen selects `default` or `caelestia`.
The selection is saved as `theme.lockScreenStyle` in the personalization config.
Missing or invalid values use `default`; each lock session keeps its initial selection.

`CaelestiaLock.qml` preserves the original card layout. `DefaultLock.qml` reveals a
blurred wallpaper over a frozen pre-lock desktop frame, with authentication UI
in `DefaultLockContent.qml`. Both styles share the session lock and PAM context.
The new style uses Qt Quick MultiEffect for blur and the circular reveal mask.
Normal locks capture through a short-lived Quickshell `ScreencopyView` config before
acquiring the session lock. No external screenshot program is required. The helper
uses a private temporary directory in XDG_RUNTIME_DIR (TMPDIR fallback) for a BMP.
It returns the local path and holds the file until the main shell releases its stdin
lease at unlock/cancellation. Main-shell Image preloading completes before requesting
the session lock; display Images reuse the same URL and decoded image cache.
There is no PNG/base64/data-URL round trip. Default keeps
the snapshot underneath its wallpaper layer for the top-left disc reveal and exit
fade. The wallpaper itself is still sourced from the current wallpaper image.

Manual visual checks in a graphical session:

- Select each style and lock using the normal shell action.
- Verify the default style with image/solid-color wallpaper and multiple outputs.
- Verify 12-hour AM/PM and 24-hour clocks, and the date at midnight.
- Type, delete, submit an incorrect password, then authenticate successfully.
- Press Escape to clear input and restore the clock; click to reveal authentication.
- Verify entrance reveals the blurred wallpaper over the desktop snapshot without a black flash.

If capture fails or times out, locking still proceeds. Default shows the wallpaper
without a disc reveal or a fade to a missing snapshot. The main shell does not
create a ScreencopyView: native capture stays on a separate Wayland connection
until the helper exits. The helper is bounded by a 1.5-second timeout.

No real session lock is started by development checks.

Sleep callers can use `open(true)` to skip capture and lock with the style fallback immediately.
A sleep request also cancels an already pending capture before acquiring the lock.
While locking/locked, WidgetState suppresses native tooltips and dismisses transient menus.
This avoids remapping stale popup parents during output power transitions.

File-triggered Shell reloads are suspended from pre-lock capture until authenticated
unlock, then the previous `Quickshell.watchFiles` preference is restored. This
prevents automatic reloads from destroying the active Wayland lock owner. Edits
saved while locked stay on disk; save again or explicitly reload after unlocking
to load them. Never unlock from `Component.onDestruction` to permit a reload.

The niri profile's `lock.py --resume` verifies/reacquires a password lock before
redrawing. It shares the serialized entry with normal/sleep locking, preserves
existing authentication, and retains the independent swaylock fallback. A failed
acquisition returns a failure status rather than reporting a successful redraw.
