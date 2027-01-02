#!/bin/sh
# Arrancado por dwl (-s). Un solo proceso por componente, sin bucles ni temporizadores.
set -eu

WALLPAPER=${DWL_SHELL_WALLPAPER:-$HOME/Pictures/wallpaper.jpg}

if [ -f "$WALLPAPER" ]; then
    if ! pgrep -u "$(id -u)" -x swaybg >/dev/null 2>&1; then
        swaybg -i "$WALLPAPER" -m fill </dev/null >/dev/null 2>&1 &
    fi
else
    printf 'dwl-shell: falta %s; pon una imagen ahí o exporta DWL_SHELL_WALLPAPER\n' "$WALLPAPER" >&2
fi

if ! pgrep -u "$(id -u)" -x mako >/dev/null 2>&1; then
    mako </dev/null >/dev/null 2>&1 &
fi

if pgrep -u "$(id -u)" -x dwlb >/dev/null 2>&1; then
    printf 'dwl-shell: dwlb sigue activo; detén dwlb para usar Waybar\n' >&2
elif ! pgrep -u "$(id -u)" -x waybar >/dev/null 2>&1; then
    # No ocultar los errores: dwl conecta stdout de este script a su pipe de
    # estado. Guardar stderr permite diagnosticar IPC, CSS y wayland-shell.
    LOG_DIR=${DWL_SHELL_LOG_DIR:-${XDG_RUNTIME_DIR:-$HOME/.cache}/dwl-shell}
    WAYBAR_CONFIG=${DWL_SHELL_WAYBAR_CONFIG:-$HOME/.config/waybar/config.jsonc}
    WAYBAR_STYLE=${DWL_SHELL_WAYBAR_STYLE:-$HOME/.config/waybar/style.css}
    if ! mkdir -p "$LOG_DIR" 2>/dev/null; then
        LOG_DIR=${TMPDIR:-/tmp}/dwl-shell-$(id -u)
        mkdir -p "$LOG_DIR" 2>/dev/null || LOG_DIR=
    fi
    if [ -n "$LOG_DIR" ]; then
        waybar --config "$WAYBAR_CONFIG" --style "$WAYBAR_STYLE" --log-level info \
            </dev/null >>"$LOG_DIR/waybar.log" 2>&1 &
    else
        # Último recurso: no heredar stdin/stdout/stderr del gestor de sesión.
        printf 'dwl-shell: no se pudo crear un directorio de log para Waybar\n' >&2
        waybar --config "$WAYBAR_CONFIG" --style "$WAYBAR_STYLE" --log-level info \
            </dev/null >/dev/null 2>&1 &
    fi
fi
