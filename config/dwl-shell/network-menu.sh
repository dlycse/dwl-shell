#!/bin/sh
# Menú WiFi de dwl-shell: clic en el icono de red -> fuzzel -> nmcli.
# Se ejecuta solo al hacer clic; no hay sondeos ni bucles en segundo plano.
set -eu

command -v nmcli >/dev/null 2>&1 || exit 0
command -v fuzzel >/dev/null 2>&1 || exit 0

SCRIPT_PATH=$0
case $SCRIPT_PATH in
    */*) ;;
    *) SCRIPT_PATH=$(command -v "$SCRIPT_PATH") || exit 1 ;;
esac

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a dwl-shell "WiFi" "$1" || true
    fi
}

# nmcli escapa ':' y '\' en modo terse. Hay que decodificarlos antes de
# mostrar o comparar el SSID; dividir simplemente por ':' perdería redes con
# esos caracteres. LC_ALL=C también evita valores de estado localizados.
nmcli_c() {
    LC_ALL=C nmcli "$@"
}

# --rescan no evita lanzar un escaneo en cada clic; se pide explícitamente abajo.
wifi_list() {
    nmcli_c -t --escape yes -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null || true
}

# split_terse divide por dos puntos no escapados y desescapa '\:' y '\\'.
# Se repite en los dos awk porque cada uno necesita una vista del mismo listado.
TERSE_AWK='
function split_terse(s, a,    i, c, n, field, escaped) {
    for (i in a) delete a[i]
    n = 0; field = ""; escaped = 0
    for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (escaped) {
            if (c == ":" || c == "\\") field = field c
            else field = field "\\" c
            escaped = 0
        } else if (c == "\\") {
            escaped = 1
        } else if (c == ":") {
            a[++n] = field; field = ""
        } else {
            field = field c
        }
    }
    if (escaped) field = field "\\"
    a[++n] = field
    return n
}'

security_of() {
    WANTED_SSID=$1
    export WANTED_SSID
    wifi_list | awk "$TERSE_AWK"'
        BEGIN { wanted = ENVIRON["WANTED_SSID"]; found = 0 }
        {
            nf = split_terse($0, f)
            if (nf == 4 && f[2] == wanted) {
                print (f[4] == "" ? "--" : f[4])
                found = 1
                exit
            }
        }
        END { if (!found) print "UNKNOWN" }'
}

choice=$(
    {
        wifi_list | awk "$TERSE_AWK"'
            {
                nf = split_terse($0, f)
                if (nf == 4 && f[2] != "")
                    printf "%s %s  [%s%%]\n", (f[1] == "*" ? "*" : " "), f[2], f[3]
            }'
        printf '  Buscar redes\n'
        printf '  Desconectar\n'
    } | fuzzel --dmenu --prompt='WiFi › ' --minimal-lines
) || exit 0

[ -n "$choice" ] || exit 0

case "$choice" in
    '  Buscar redes'|'Buscar redes')
        if nmcli_c device wifi rescan 2>/dev/null; then
            # El escaneo es asíncrono; se da tiempo a que nmcli publique los BSSID.
            sleep 2
            exec "$SCRIPT_PATH"
        else
            notify "No se pudo iniciar el escaneo de redes"
        fi
        ;;
    '  Desconectar'|'Desconectar')
        dev=$(nmcli_c -t --escape yes -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$2 == "wifi" && $3 == "connected" { print $1; exit }')
        if [ -n "$dev" ] && nmcli_c -- device disconnect "$dev" 2>/dev/null; then
            notify "Desconectado de $dev"
        else
            notify "No había una conexión WiFi activa"
        fi
        ;;
    *)
        # Las entradas del menú tienen dos caracteres de prefijo ("* " o "  ").
        # Quitar solo esos dos caracteres conserva los asteriscos del propio SSID.
        case $choice in
            '* '*|'  '*) entry=${choice#??} ;;
            *) entry=$choice ;;
        esac
        # El sufijo es el último campo del menú; la señal puede ser numérica,
        # vacía o «--» cuando nmcli no tiene una medición.
        ssid=$(printf '%s\n' "$entry" | sed 's/  \[[^]]*%\]$//')
        [ -n "$ssid" ] || exit 0
        sec=$(security_of "$ssid")
        # El terminador global evita que un SSID que empieza con «-» sea
        # interpretado como una opción de nmcli.
        # UNKNOWN no se trata como red abierta: se solicita contraseña.
        case $sec in
            ''|'--')
                if nmcli_c -- device wifi connect "$ssid" 2>/dev/null; then
                    notify "Conectado a $ssid"
                else
                    notify "No se pudo conectar a $ssid"
                fi
                ;;
            *)
                pass=$(fuzzel --dmenu --password='*' --prompt-only='Contraseña › ' --cache=/dev/null 2>/dev/null) || exit 0
                [ -n "$pass" ] || exit 0
                if nmcli_c -- device wifi connect "$ssid" password "$pass" 2>/dev/null; then
                    notify "Conectado a $ssid"
                else
                    notify "No se pudo conectar a $ssid"
                fi
                unset pass
                ;;
        esac
        ;;
esac
