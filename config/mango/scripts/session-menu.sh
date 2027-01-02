#!/usr/bin/env bash
# Menú único del botón superior derecho de Mangobar. Todo se resuelve con
# Fuzzel; no se necesita wlogout ni Waybar.
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
MANGO_DIR=${LYCS_SHELL_MANGO_CONFIG:-$CONFIG_HOME/mango}
KITTY_CONFIG=${LYCS_SHELL_KITTY_CONFIG:-$CONFIG_HOME/kitty/kitty.conf}
FUZZEL_CONFIG=${LYCS_SHELL_FUZZEL_CONFIG:-$CONFIG_HOME/fuzzel/fuzzel.ini}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

if ! command -v fuzzel >/dev/null 2>&1; then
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
    if [[ -n ${XDG_SESSION_ID:-} ]] && command -v loginctl >/dev/null 2>&1; then
        if loginctl terminate-session "$XDG_SESSION_ID" >/dev/null 2>&1; then
            return 0
        fi
    fi
    # Si no hay XDG_SESSION_ID, salir del compositor también devuelve el
    # control al gestor de sesiones sin matar otras sesiones del usuario.
    if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} ]] && command -v mmsg >/dev/null 2>&1; then
        if mmsg_dispatch_ok dispatch quit; then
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
    message=$'Atajos principales de lycs-shell\n\nSuper+Espacio: Fuzzel\nSuper+Enter: Kitty\nSuper+r: recargar Mango\nSuper+q: cerrar ventana\nSuper+m: salir de Mango\nSuper+Shift+l: bloquear\n\nEdita bind.conf para personalizarlos.'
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

main_menu
