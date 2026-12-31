#!/bin/sh
# Sesión Wayland de dwl-shell (instalada en /usr/local/bin/dwl-session).
set -eu

export XDG_SESSION_TYPE=wayland XDG_SESSION_DESKTOP=dwl XDG_CURRENT_DESKTOP=dwl
export MOZ_ENABLE_WAYLAND=1 QT_QPA_PLATFORM=wayland GDK_BACKEND=wayland,x11

if grep -qw hypervisor /proc/cpuinfo 2>/dev/null; then
    export WLR_NO_HARDWARE_CURSORS=1 WLR_RENDERER=pixman
fi

RUNTIME_DIR=${XDG_RUNTIME_DIR:-}
RUNTIME_OWNER=
if [ -n "$RUNTIME_DIR" ] && [ -d "$RUNTIME_DIR" ]; then
    RUNTIME_OWNER=$(stat -c %u "$RUNTIME_DIR" 2>/dev/null || true)
fi
if [ -z "$RUNTIME_DIR" ] || [ ! -d "$RUNTIME_DIR" ] || [ "$RUNTIME_OWNER" != "$(id -u)" ]; then
    export XDG_RUNTIME_DIR="$HOME/.xdg-runtime"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"
fi

# mako, PipeWire y los portales necesitan un bus de sesión. Si el gestor de
# inicio no proporciona uno, se crea un bus efímero sin cambiar el .desktop.
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] \
    && [ "${DWL_SESSION_DBUS_REEXEC:-0}" != 1 ] \
    && command -v dbus-run-session >/dev/null 2>&1; then
    # La guarda evita un bucle si un wrapper no establece la variable de bus.
    export DWL_SESSION_DBUS_REEXEC=1
    SESSION_SCRIPT=$0
    case $SESSION_SCRIPT in
        */*) ;;
        *) SESSION_SCRIPT=$(command -v "$SESSION_SCRIPT") || exit 1 ;;
    esac
    exec dbus-run-session -- "$SESSION_SCRIPT" "$@"
fi

P=
start_daemon() {
    DAEMON_NAME=$1
    shift
    if pgrep -u "$(id -u)" -x "$DAEMON_NAME" >/dev/null 2>&1; then
        return 0
    fi
    command -v "$DAEMON_NAME" >/dev/null 2>&1 || return 0
    "$@" >/dev/null 2>&1 &
    P="$P $!"
}
clean() {
    for pid in $P; do kill "$pid" 2>/dev/null || true; done
    for pid in $P; do wait "$pid" 2>/dev/null || true; done
}
trap clean EXIT

start_daemon pipewire pipewire
start_daemon wireplumber wireplumber
start_daemon pipewire-pulse pipewire-pulse

DWL_BIN=${DWL_BIN:-/usr/local/bin/dwl}
AUTOSTART=$HOME/.config/dwl-shell/autostart.sh
[ -x "$DWL_BIN" ] || { printf 'dwl-shell: no se encontró %s\n' "$DWL_BIN" >&2; exit 1; }
[ -x "$AUTOSTART" ] || { printf 'dwl-shell: no se encontró %s\n' "$AUTOSTART" >&2; exit 1; }
"$DWL_BIN" -s "$AUTOSTART"
