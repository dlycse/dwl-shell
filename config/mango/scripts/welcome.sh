#!/usr/bin/env bash
# Bienvenida opcional de lycs-shell. auto: respeta la preferencia guardada;
# manual: siempre muestra la guía, incluso si la aparición automática está off.
set -u

STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}
STATE_FILE=${LYCS_SHELL_WELCOME_STATE:-$STATE_HOME/lycs-shell/welcome-disabled}
MODE=${1:-auto}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "Bienvenida lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

# exec_once sólo se ejecuta al arrancar Mango. No mostrarla no elimina la
# entrada de Fuzzel ni impede abrirla manualmente desde el menú de sesión.
if [[ "$MODE" == auto && -e "$STATE_FILE" ]]; then
    exit 0
fi
if ! command -v fuzzel >/dev/null 2>&1; then
    notify "Fuzzel no está instalado; no se puede mostrar la bienvenida"
    exit 0
fi

message=$(cat <<'EOF'
Bienvenida a lycs-shell
MangoWM + Mangobar · terminal Kitty con Fish · lanzador Fuzzel.

Icono de red: elige una red y escribe su contraseña.
Botón de energía (arriba a la derecha): sesión, energía, configuración y atajos.
Super+D: Fuzzel · Super+t o Super+Enter: Kitty · Super+r: recargar Mango.

Puedes desactivar esta bienvenida al entrar. Para abrirla de nuevo, busca
"lycs-shell · Bienvenida" en Fuzzel o usa el menú de sesión.
EOF
)

options=("Cerrar")
if [[ -e "$STATE_FILE" ]]; then
    options+=("Activar al entrar")
else
    options+=("Desactivar al entrar")
fi

choice=$(printf '%s\n' "${options[@]}" | fuzzel \
    --dmenu \
    --prompt='lycs-shell › ' \
    --mesg="$message" \
    --cache=/dev/null \
    --lines=4 \
    --width=70) || exit 0

case "$choice" in
    "Desactivar al entrar")
        if ! mkdir -p "$(dirname "$STATE_FILE")" 2>/dev/null; then
            notify "No se pudo guardar la preferencia de bienvenida"
            exit 1
        fi
        if ! printf 'desactivada\n' > "$STATE_FILE"; then
            notify "No se pudo guardar la preferencia de bienvenida"
            exit 1
        fi
        notify "Bienvenida desactivada al entrar; puedes activarla desde Fuzzel"
        ;;
    "Activar al entrar")
        if ! rm -f -- "$STATE_FILE"; then
            notify "No se pudo activar la bienvenida al entrar"
            exit 1
        fi
        notify "Bienvenida activada al entrar"
        ;;
    *)
        # Cerrar o cancelar no cambia la preferencia guardada.
        ;;
esac
