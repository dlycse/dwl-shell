#!/usr/bin/env bash
# Captura de toda la salida o de una región seleccionada con el ratón.
set -euo pipefail

mode=${1:-full}
pictures=${XDG_PICTURES_DIR:-$HOME/Pictures}
mkdir -p "$pictures/Screenshots"
file="$pictures/Screenshots/$(date +%Y%m%d-%H%M%S)-$$.png"

case "$mode" in
    full)
        grim "$file"
        ;;
    region)
        # slurp imprime la geometría para grim; -d sólo añade un overlay con
        # las dimensiones y no es necesario para la captura.
        if ! geometry=$(slurp); then
            printf 'Captura cancelada.\n' >&2
            exit 0
        fi
        if [[ -z "$geometry" ]]; then
            printf 'Captura cancelada.\n' >&2
            exit 0
        fi
        grim -g "$geometry" "$file"
        ;;
    *)
        printf 'Uso: %s [full|region]\n' "$0" >&2
        exit 2
        ;;
esac

printf '%s\n' "$file"
