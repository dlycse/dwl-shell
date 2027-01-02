#!/usr/bin/env bash
# Fondo estático para todas las salidas. No usa swww ni un daemon de fondos.
set -u

preferred=${MANGO_WALLPAPER:-}
if [[ -z "$preferred" && -r "$HOME/Pictures/wallpaper.png" ]]; then
    preferred=$HOME/Pictures/wallpaper.png
elif [[ -z "$preferred" && -r "$HOME/Pictures/wallpaper.jpg" ]]; then
    preferred=$HOME/Pictures/wallpaper.jpg
fi
if [[ -z "$preferred" && -r "$HOME/.config/mango/wallpaper.png" ]]; then
    preferred=$HOME/.config/mango/wallpaper.png
fi

# Sustituir sólo una instancia anterior del mismo usuario al cambiar el fondo.
pkill -x -u "$UID" swaybg 2>/dev/null || true

if [[ -n "$preferred" && -r "$preferred" ]]; then
    exec swaybg -o '*' -i "$preferred" -m fill
else
    # Color sólido si el usuario aún no ha elegido una imagen.
    exec swaybg -o '*' -c 101018
fi
