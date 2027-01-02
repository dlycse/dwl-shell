#!/usr/bin/env bash
# Menú del botón superior derecho de Mangobar. Los menús usan Fuzzel y el
# calendario del reloj usa Kitty; no se necesita wlogout ni Waybar.
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
MANGO_DIR=${LYCS_SHELL_MANGO_CONFIG:-$CONFIG_HOME/mango}
KITTY_CONFIG=${LYCS_SHELL_KITTY_CONFIG:-$CONFIG_HOME/kitty/kitty.conf}
FUZZEL_CONFIG=${LYCS_SHELL_FUZZEL_CONFIG:-$CONFIG_HOME/fuzzel/fuzzel.ini}
mode=${1:-}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

if [[ $mode != calendar && $mode != calendar-terminal ]] \
    && ! command -v fuzzel >/dev/null 2>&1; then
    notify "Fuzzel no está instalado; no se puede abrir el menú"
    exit 0
fi

pick() {
    local prompt=$1 message=$2
    shift 2
    printf '%s\n' "$@" | fuzzel \
        --dmenu \
        --prompt="$prompt" \
        --mesg="$message" \
        --cache=/dev/null \
        --lines=12
}

# El reloj de Mangobar abre este modo sin necesidad de añadir otro script al
# instalador. El calendario usa Python estándar si está disponible y cal como
# alternativa, sin añadir dependencias al instalador.
calendar_render() {
    local year=$1 month=$2
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$year" "$month" <<'PY'
import calendar
import sys

year, month = int(sys.argv[1]), int(sys.argv[2])
months = (
    "enero", "febrero", "marzo", "abril", "mayo", "junio",
    "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
)
weekdays = ("lu", "ma", "mi", "ju", "vi", "sá", "do")
print(f"{months[month - 1]} {year}".center(20))
print(" ".join(weekdays))
for week in calendar.Calendar(calendar.MONDAY).monthdayscalendar(year, month):
    print(" ".join(f"{day:2d}" if day else "  " for day in week))
PY
    elif command -v cal >/dev/null 2>&1; then
        cal "$month" "$year"
    else
        printf 'No hay python3 ni cal para dibujar el calendario.\n'
        return 1
    fi
}

calendar_terminal() {
    local year month key
    year=$(date +%Y)
    month=$(date +%m)
    month=$((10#$month))

    while true; do
        printf '\033[H\033[2J'
        printf 'Calendario lycs-shell\n\n'
        if ! calendar_render "$year" "$month"; then
            printf 'Pulsa una tecla para cerrar.\n'
            IFS= read -rsn1 key || true
            return 1
        fi
        printf '\n←/→ o h/l: mes · ↑/↓ o k/j: año · t: hoy · q: salir\n'

        IFS= read -rsn1 key || return 0
        if [[ $key == $'\e' ]]; then
            # Las flechas llegan como ESC + los dos caracteres siguientes.
            IFS= read -rsn2 key || return 0
            case "$key" in
                '[D') key=h ;;
                '[C') key=l ;;
                '[A') key=k ;;
                '[B') key=j ;;
                *) continue ;;
            esac
        fi
        case "$key" in
            q|Q) return 0 ;;
            h|H) month=$((month - 1)) ;;
            l|L) month=$((month + 1)) ;;
            k|K) year=$((year - 1)) ;;
            j|J) year=$((year + 1)) ;;
            t|T)
                year=$(date +%Y)
                month=$(date +%m)
                month=$((10#$month))
                ;;
            *) continue ;;
        esac

        while (( month < 1 )); do
            month=$((month + 12))
            year=$((year - 1))
        done
        while (( month > 12 )); do
            month=$((month - 12))
            year=$((year + 1))
        done
        (( year < 1 )) && year=1
        (( year > 9999 )) && year=9999
    done
}

calendar_menu() {
    if ! command -v kitty >/dev/null 2>&1; then
        notify "Kitty no está instalado; no se puede abrir el calendario"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1 && ! command -v cal >/dev/null 2>&1; then
        notify "No hay python3 ni cal para mostrar el calendario"
        return 0
    fi
    kitty --title "lycs-shell · Calendario" \
        bash "$SCRIPT_DIR/session-menu.sh" calendar-terminal >/dev/null 2>&1 &
}

launch_editor() {
    local file=$1 label=$2 editor candidate
    local -a editor_parts=()

    [[ -f "$file" ]] || {
        notify "No existe el archivo de configuración: $file"
        return 0
    }

    editor=${EDITOR:-}
    if [[ -n "$editor" ]]; then
        # EDITOR admite lo habitual "nvim" o "code -w" sin eval.
        read -r -a editor_parts <<< "$editor"
    else
        for candidate in vi vim nano; do
            if command -v "$candidate" >/dev/null 2>&1; then
                editor_parts=("$candidate")
                break
            fi
        done
    fi
    if ((${#editor_parts[@]} == 0)); then
        notify "Define EDITOR o instala vi, vim o nano para editar"
        return 0
    fi
    if ! command -v kitty >/dev/null 2>&1; then
        notify "Kitty no está instalado; no se puede abrir el editor"
        return 0
    fi

    # Kitty acepta el programa y sus argumentos como argumentos normales
    # después de sus opciones; no necesita un terminador -- propio.
    kitty --title "lycs-shell · $label" \
        "${editor_parts[@]}" "$file" >/dev/null 2>&1 &
}

# mmsg imprime la respuesta de Mango pero devuelve 0 incluso para un error
# JSON. Exigir success:true evita informar de un quit/reload fallido.
mmsg_dispatch_ok() {
    local response
    local success_re='"success"[[:space:]]*:[[:space:]]*true'
    response=$(mmsg "$@" 2>/dev/null) || return 1
    [[ $response =~ $success_re ]]
}

logout() {
    # Salir primero por IPC permite a Mango cerrar sus clientes layer-shell y
    # sus targets de sesión. kill-session se reserva para cuando el IPC no está
    # disponible; terminate-session puede terminar el helper de SDDM y dejar una
    # pantalla negra en lugar de mostrar el greeter.
    if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]] && command -v mmsg >/dev/null 2>&1; then
        if mmsg_dispatch_ok dispatch quit; then
            return 0
        fi
    fi
    if [[ -n ${XDG_SESSION_ID:-} ]] && command -v loginctl >/dev/null 2>&1; then
        if loginctl kill-session "$XDG_SESSION_ID" >/dev/null 2>&1; then
            return 0
        fi
    fi
    notify "No se pudo cerrar la sesión; prueba Super+m o el gestor de sesiones"
}

power_action() {
    local action=$1 label=$2
    if ! command -v systemctl >/dev/null 2>&1; then
        notify "systemctl no está disponible para $label"
        return 0
    fi
    if ! systemctl -i "$action" >/dev/null 2>&1; then
        notify "No se pudo $label; revisa la autorización del sistema"
    fi
}

reload_mango() {
    if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]] && command -v mmsg >/dev/null 2>&1; then
        if mmsg_dispatch_ok dispatch reload_config; then
            return 0
        fi
    fi
    notify "No se pudo recargar Mango desde este menú"
}

lock_screen() {
    if ! command -v waylock >/dev/null 2>&1; then
        notify "waylock no está instalado"
        return 0
    fi
    waylock -fork-on-lock \
        -init-color 0x101018 \
        -input-color 0x8B7CF6 \
        -input-alt-color 0x39C6D6 \
        -fail-color 0xF07178 >/dev/null 2>&1 &
}

shortcuts_menu() {
    local choice message
    message=$'Atajos principales de lycs-shell\n\nSuper+D: Fuzzel · Super+t / Super+Enter: Kitty\nSuper+Espacio: Fuzzel (alternativa)\nSuper+r: recargar Mango · Super+q: cerrar ventana\nSuper+m: salir de Mango · Super+Shift+l: bloquear\n\nEdita bind.conf para personalizarlos.'
    choice=$(pick "Atajos › " "$message" \
        "Editar atajos de teclado" \
        "Volver") || return 0
    case "$choice" in
        "Editar atajos de teclado")
            launch_editor "$MANGO_DIR/bind.conf" "atajos de Mango"
            ;;
        "Volver")
            main_menu
            ;;
    esac
}

settings_menu() {
    local choice
    choice=$(pick "Configuración › " \
        "Edita la configuración con el editor de tu elección. Los cambios de Mango se recargan con Super+r." \
        "Editar atajos de teclado" \
        "Editar Mango" \
        "Editar Mangobar" \
        "Editar Kitty" \
        "Editar Fuzzel" \
        "Configurar red" \
        "Aplicar pantalla extendida" \
        "Volver") || return 0
    case "$choice" in
        "Editar atajos de teclado")
            launch_editor "$MANGO_DIR/bind.conf" "atajos de Mango"
            ;;
        "Editar Mango")
            launch_editor "$MANGO_DIR/config.conf" "Mango"
            ;;
        "Editar Mangobar")
            launch_editor "$CONFIG_HOME/mangobar/config.jsonc" "Mangobar"
            ;;
        "Editar Kitty")
            launch_editor "$KITTY_CONFIG" "Kitty"
            ;;
        "Editar Fuzzel")
            launch_editor "$FUZZEL_CONFIG" "Fuzzel"
            ;;
        "Configurar red")
            bash "$SCRIPT_DIR/network-menu.sh"
            ;;
        "Aplicar pantalla extendida")
            bash "$SCRIPT_DIR/monitors.sh"
            ;;
        "Volver")
            main_menu
            ;;
    esac
}

main_menu() {
    local choice
    choice=$(pick "lycs-shell › " \
        "Sesión, energía, configuración y atajos en un solo menú." \
        "Cerrar sesión" \
        "Apagar" \
        "Reiniciar" \
        "Configurar sistema" \
        "Atajos de teclado" \
        "Bienvenida lycs-shell" \
        "Aplicar pantalla extendida" \
        "Recargar Mango" \
        "Bloquear pantalla") || return 0
    case "$choice" in
        "Cerrar sesión")
            logout
            ;;
        "Apagar")
            power_action poweroff "apagar"
            ;;
        "Reiniciar")
            power_action reboot "reiniciar"
            ;;
        "Configurar sistema")
            settings_menu
            ;;
        "Atajos de teclado")
            shortcuts_menu
            ;;
        "Bienvenida lycs-shell")
            bash "$SCRIPT_DIR/welcome.sh" manual
            ;;
        "Aplicar pantalla extendida")
            bash "$SCRIPT_DIR/monitors.sh"
            ;;
        "Recargar Mango")
            reload_mango
            ;;
        "Bloquear pantalla")
            lock_screen
            ;;
    esac
}

case "$mode" in
    calendar)
        calendar_menu
        ;;
    calendar-terminal)
        calendar_terminal
        ;;
    *)
        main_menu
        ;;
esac
