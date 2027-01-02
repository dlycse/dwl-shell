#!/usr/bin/env bash
# OSD wob compartido por volumen y brillo.
#
# wob lee hasta que cierra stdin; por eso se mantiene una tubería FIFO con
# tail. start crea el proceso una sola vez y send escribe solamente un número.
# No hay bucles de sondeo ni un daemon adicional: tail + wob son los procesos.
set -uo pipefail

config=${WOB_CONFIG:-$HOME/.config/wob/wob.ini}
runtime=${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}
state="$runtime/mango-osd-$UID"
fifo="$state/wob.fifo"
pidfile="$state/wob.pid"
log="$state/wob.log"

mkdir -p "$state" || exit 1
chmod 700 "$state" 2>/dev/null || true

running() {
    local pid
    [[ -r "$pidfile" ]] || return 1
    read -r pid < "$pidfile" || return 1
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    kill -0 "$pid" 2>/dev/null
}

start() {
    local pid
    if running; then
        return 0
    fi
    for command in setsid tail wob mkfifo; do
        if ! command -v "$command" >/dev/null 2>&1; then
            printf 'osd: falta %s\n' "$command" >&2
            return 1
        fi
    done
    rm -f "$fifo" "$pidfile"
    if ! mkfifo -m 600 "$fifo"; then
        printf 'osd: no se pudo crear %s\n' "$fifo" >&2
        return 1
    fi
    : > "$log"

    # setsid permite detener tail y wob como un solo grupo al hacer stop.
    setsid bash -c '
        trap "exit 0" TERM INT
        tail -f "$1" | wob -c "$2"
    ' _ "$fifo" "$config" >>"$log" 2>&1 &
    pid=$!
    printf '%s\n' "$pid" > "$pidfile"
}

send() {
    local value=${1:-}
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    if ! running; then
        start || return 1
    fi
    # tail ya tiene el extremo de lectura abierto; este escritura entrega una
    # línea y cierra sin terminar el proceso persistente de wob.
    printf '%s\n' "$value" > "$fifo"
}

stop() {
    local pid
    if running; then
        read -r pid < "$pidfile"
        kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile" "$fifo"
}

volume() {
    local action=${1:-up}
    local output value
    case "$action" in
        up)
            wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+ || return 1
            ;;
        down)
            wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- || return 1
            ;;
        mute)
            wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle || return 1
            ;;
        *)
            printf 'Uso: %s volume [up|down|mute]\n' "$0" >&2
            return 2
            ;;
    esac

    output=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null) || return 1
    if [[ "$output" == *MUTED* ]]; then
        value=0
    else
        value=$(awk 'NR == 1 {
            for (i = 1; i <= NF; i++) {
                if ($i == "Volume:") {
                    printf "%.0f", $(i + 1) * 100
                    exit
                }
            }
        }' <<<"$output")
    fi
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    (( value > 100 )) && value=100
    send "$value"
}

brightness() {
    local action=${1:-up}
    local value target
    # Mantener un mínimo visible evita que una pantalla quede negra. El scroll
    # de Mangobar también delega aquí para no escribir directamente en sysfs.
    local min=5 step=5 max=100
    value=$(brightnessctl --percentage get 2>/dev/null) || return 1
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    (( value > max )) && value=$max
    case "$action" in
        up)
            target=$((value + step))
            ;;
        down)
            target=$((value - step))
            ;;
        *)
            printf 'Uso: %s brightness [up|down]\n' "$0" >&2
            return 2
            ;;
    esac
    (( target < min )) && target=$min
    (( target > max )) && target=$max
    brightnessctl -q set "${target}%" || return 1
    value=$(brightnessctl --percentage get 2>/dev/null) || return 1
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    send "$value"
}

case "${1:-}" in
    start) start ;;
    stop) stop ;;
    send) send "${2:-}" ;;
    volume) volume "${2:-up}" ;;
    brightness) brightness "${2:-up}" ;;
    *)
        printf 'Uso: %s [start|stop|send N|volume up|volume down|volume mute|brightness up|brightness down]\n' "$0" >&2
        exit 2
        ;;
esac
