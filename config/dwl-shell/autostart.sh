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
    waybar </dev/null >/dev/null 2>&1 &
fi
