#!/usr/bin/env bash
# Menú Bluetooth de lycs-shell: icono -> Fuzzel -> BlueZ/bluetoothctl.
# El estado de la barra y el escaneo sólo ocurren al actualizar el icono o abrir
# el menú; no hay sondeos independientes en segundo plano.
set -u

SCRIPT_PATH=$0
case $SCRIPT_PATH in
    */*) ;;
    *) SCRIPT_PATH=$(command -v "$SCRIPT_PATH") || exit 1 ;;
esac

bluetoothctl_c() {
    LC_ALL=C bluetoothctl "$@"
}

bluetooth_power() {
    local show_output
    show_output=$(bluetoothctl_c show 2>/dev/null) || return 1
    printf '%s\n' "$show_output" \
        | awk '$1 == "Powered:" { print $2; exit }'
}

# Extrae una propiedad de la salida de `bluetoothctl info MAC`.
info_property() {
    awk -v key="$1:" '$1 == key { print $2; exit }'
}

device_property() {
    local info
    info=$(bluetoothctl_c info "$1" 2>/dev/null) || return 1
    printf '%s\n' "$info" | info_property "$2"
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

open_bluetoothctl() {
    if ! command -v kitty >/dev/null 2>&1; then
        notify "Kitty no está instalado; no se puede abrir bluetoothctl"
        return 0
    fi
    # Kitty recibe el programa y sus argumentos después de sus opciones.
    kitty --title "Bluetooth · lycs-shell" bluetoothctl >/dev/null 2>&1 &
}

connect_device() {
    local mac=$1 info connected paired name
    info=$(bluetoothctl_c info "$mac" 2>/dev/null || true)
    connected=$(printf '%s\n' "$info" | info_property Connected)
    paired=$(printf '%s\n' "$info" | info_property Paired)
    name=$(printf '%s\n' "$info" \
        | awk '$1 == "Name:" { sub(/^Name: */, ""); print; exit }')
    [[ -n $name ]] || name=$mac

    if [[ $connected == yes ]]; then
        bluetoothctl_c disconnect "$mac" >/dev/null 2>&1 || true
        if [[ $(device_property "$mac" Connected) == no ]]; then
            notify "Desconectado de $name"
        else
            notify "No se pudo desconectar $name"
        fi
        return 0
    fi

    if [[ $paired != yes ]]; then
        # NoInputNoOutput permite emparejar dispositivos Just Works sin abrir
        # una terminal. Los dispositivos que piden PIN o confirmación requieren
        # el agente interactivo de bluetoothctl; no se elude la autenticación.
        if ! bluetoothctl_c --agent=NoInputNoOutput pair "$mac" \
            </dev/null >/dev/null 2>&1; then
            notify "Emparejamiento requiere confirmación; usa Gestionar dispositivos"
            return 0
        fi
        if [[ $(device_property "$mac" Paired) != yes ]]; then
            notify "No se pudo emparejar $name; usa Gestionar dispositivos"
            return 0
        fi
    fi

    bluetoothctl_c connect "$mac" >/dev/null 2>&1 || true
    if [[ $(device_property "$mac" Connected) == yes ]]; then
        notify "Conectado a $name"
    else
        notify "No se pudo conectar a $name"
    fi
}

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

if [[ $powered == no ]]; then
    choice=$(
        printf '%s\n' "Activar Bluetooth" "Gestionar dispositivos" | \
            fuzzel --dmenu --prompt='Bluetooth › ' --minimal-lines \
            --mesg="Bluetooth desactivado: actívalo para ver los dispositivos" \
            --cache=/dev/null
    ) || exit 0

    case $choice in
        "Activar Bluetooth")
            bluetoothctl_c power on >/dev/null 2>&1 || true
            if [[ $(bluetooth_power) == yes ]]; then
                notify "Bluetooth activado"
                # Vuelve a abrir el selector para mostrar los dispositivos.
                exec bash "$SCRIPT_PATH"
            else
                notify "No se pudo activar Bluetooth; revisa bluetooth.service"
            fi
            ;;
        "Gestionar dispositivos")
            open_bluetoothctl
            ;;
    esac
    exit 0
fi

toggle_label="Desactivar Bluetooth"

scan_devices() {
    bluetoothctl_c scan on >/dev/null 2>&1 || return 1
    # BlueZ publica los dispositivos de forma asíncrona durante el escaneo.
    sleep 3
    bluetoothctl_c scan off >/dev/null 2>&1 || true
}

if ! scan_devices; then
    # Se pueden mostrar los dispositivos ya conocidos aunque el escaneo falle.
    notify "No se pudo escanear; se muestran los dispositivos conocidos"
fi

choice=$(
    {
        # `devices` imprime `Device MAC nombre`; también se acepta `MAC nombre`
        # para compatibilidad con versiones que omiten la palabra Device.
        while IFS= read -r line; do
            line=${line#"${line%%[![:space:]]*}"}
            [[ -n $line ]] || continue
            if [[ $line == Device\ * ]]; then
                rest=${line#Device }
            else
                rest=$line
            fi
            read -r mac name <<< "$rest"
            [[ $mac =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]] || continue
            # Fuzzel usa una línea por dispositivo; no permitir tabs en el nombre.
            name=${name//$'\t'/ }
            name=${name//$'\r'/ }
            [[ -n $name ]] || name=$mac

            info=$(bluetoothctl_c info "$mac" 2>/dev/null || true)
            connected=$(printf '%s\n' "$info" | info_property Connected)
            paired=$(printf '%s\n' "$info" | info_property Paired)
            if [[ $connected == yes ]]; then
                printf '* %s [Conectado]\t%s\n' "$name" "$mac"
            elif [[ $paired == yes ]]; then
                printf '  %s [Emparejado]\t%s\n' "$name" "$mac"
            else
                printf '  %s [Disponible]\t%s\n' "$name" "$mac"
            fi
        done < <(bluetoothctl_c devices 2>/dev/null)

        printf '  Buscar dispositivos\n'
        printf '%s\n' "$toggle_label"
        printf '  Gestionar dispositivos\n'
    } | fuzzel --dmenu --prompt='Bluetooth › ' --minimal-lines \
        --with-nth=1 --cache=/dev/null \
        --mesg="Clic en un dispositivo para conectar o desconectar" \
) || exit 0

[ "${choice:-}" ] || exit 0

case $choice in
    '  Buscar dispositivos'|'Buscar dispositivos')
        exec bash "$SCRIPT_PATH"
        ;;
    "$toggle_label")
        bluetoothctl_c power off >/dev/null 2>&1 || true
        if [[ $(bluetooth_power) == no ]]; then
            notify "Bluetooth desactivado; los dispositivos conectados se desconectarán"
        else
            notify "No se pudo desactivar Bluetooth; revisa bluetooth.service"
        fi
        ;;
    '  Gestionar dispositivos'|'Gestionar dispositivos')
        open_bluetoothctl
        ;;
    *)
        # El último campo invisible es la MAC; así los nombres duplicados no
        # se confunden y los nombres con espacios no se interpretan como comandos.
        mac=$(printf '%s\n' "$choice" | sed 's/.*\t//')
        if [[ $mac =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]; then
            connect_device "$mac"
        fi
        ;;
esac
