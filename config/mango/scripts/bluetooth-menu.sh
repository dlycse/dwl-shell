#!/usr/bin/env bash
# Estado y menú del botón Bluetooth de Mangobar. BlueZ consulta el controlador
# sólo al actualizar el icono o abrir el menú; no hay sondeos independientes.
set -u

bluetooth_power() {
    LC_ALL=C bluetoothctl show 2>/dev/null \
        | awk '$1 == "Powered:" { print $2; exit }'
}

# Mangobar ejecuta este modo periódicamente para mostrar el estado en la barra.
if [[ ${1:-} == --status ]]; then
    if ! command -v bluetoothctl >/dev/null 2>&1; then
        printf ' ?'
        exit 0
    fi
    case $(bluetooth_power) in
        yes) printf ' ON' ;;
        no) printf ' OFF' ;;
        *) printf ' ?' ;;
    esac
    exit 0
fi

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "Bluetooth lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

if ! command -v bluetoothctl >/dev/null 2>&1; then
    notify "bluetoothctl no está instalado; instala bluez y bluez-utils"
    exit 0
fi
if ! command -v fuzzel >/dev/null 2>&1; then
    notify "Fuzzel no está instalado; no se puede abrir el menú Bluetooth"
    exit 0
fi

# bluetoothctl show puede fallar o no tener controlador; en ambos casos el
# menú no intenta cambiar el estado y el usuario recibe un aviso claro.
powered=$(bluetooth_power)
case $powered in
    yes|no) ;;
    *)
        notify "No se encontró un controlador Bluetooth; revisa bluetooth.service"
        exit 0
        ;;
esac

if [[ $powered == yes ]]; then
    toggle_label="Desactivar Bluetooth"
    next_state=off
    expected_power=no
    state_label="activado"
else
    toggle_label="Activar Bluetooth"
    next_state=on
    expected_power=yes
    state_label="desactivado"
fi

choice=$(
    printf '%s\n' "$toggle_label" "Gestionar dispositivos" | \
        fuzzel --dmenu --prompt='Bluetooth › ' \
        --mesg="Bluetooth: $state_label" --cache=/dev/null
) || exit 0

case $choice in
    "$toggle_label")
        # bluetoothctl puede devolver 0 aunque rechace el comando, así que se
        # comprueba el estado real antes de mostrar el resultado.
        bluetoothctl power "$next_state" >/dev/null 2>&1 || true
        if [[ $(bluetooth_power) == "$expected_power" ]]; then
            if [[ $next_state == on ]]; then
                notify "Bluetooth activado"
            else
                notify "Bluetooth desactivado; los dispositivos conectados se desconectarán"
            fi
        else
            notify "No se pudo cambiar el estado de Bluetooth; revisa bluetooth.service"
        fi
        ;;
    "Gestionar dispositivos")
        if ! command -v kitty >/dev/null 2>&1; then
            notify "Kitty no está instalado; no se puede abrir bluetoothctl"
            exit 0
        fi
        # Kitty recibe el programa y sus argumentos después de sus opciones.
        kitty --title "Bluetooth · lycs-shell" bluetoothctl >/dev/null 2>&1 &
        ;;
esac
