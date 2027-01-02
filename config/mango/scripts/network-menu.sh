#!/usr/bin/env bash
# Menú WiFi de lycs-shell: icono -> Fuzzel -> NetworkManager/nmcli.
# No hay sondeos en segundo plano; el escaneo ocurre al abrir el menú.
set -u

command -v nmcli >/dev/null 2>&1 || exit 0
command -v fuzzel >/dev/null 2>&1 || exit 0

SCRIPT_PATH=$0
case $SCRIPT_PATH in
    */*) ;;
    *) SCRIPT_PATH=$(command -v "$SCRIPT_PATH") || exit 1 ;;
esac

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "WiFi lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

# nmcli escapa ':' y '\\' en modo terse. LC_ALL=C evita estados localizada-
# dos y permite interpretar el listado sin depender de la locale del usuario.
nmcli_c() {
    LC_ALL=C nmcli "$@"
}

# --rescan yes pide una exploración fresca al abrir el selector. La consulta
# de seguridad usa la caché para no repetir el escaneo después de elegir.
wifi_list() {
    local rescan=${1:-no}
    nmcli_c -t --escape yes -f IN-USE,SSID,SIGNAL,SECURITY,BSSID \
        device wifi list --rescan "$rescan" 2>/dev/null || true
}

# split_terse divide por dos puntos no escapados y desescapa '\\:' y '\\\\'.
# Así un SSID con esos caracteres no se divide ni se compara incorrectamente.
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
    WANTED_SIGNAL=${2-}
    WANTED_BSSID=${3-}
    export WANTED_SSID WANTED_SIGNAL WANTED_BSSID
    wifi_list no | awk "$TERSE_AWK"'
        BEGIN {
            wanted = ENVIRON["WANTED_SSID"]
            wanted_signal = ENVIRON["WANTED_SIGNAL"]
            wanted_bssid = ENVIRON["WANTED_BSSID"]
            found = 0; ambiguous = 0; security = ""
        }
        {
            nf = split_terse($0, f)
            same_signal = f[3] == wanted_signal
            same_bssid = wanted_bssid == "" || (nf == 5 && f[5] == wanted_bssid)
            if ((nf == 4 || nf == 5) && f[2] == wanted && same_signal && same_bssid) {
                # En modo terse, SECURITY vacío significa red abierta.
                # No usar «--» como sentinel: podría confundirse con un valor real.
                current = f[4]
                # Si el SSID aparece con otra señal/seguridad, ese BSSID no
                # es el elegido; no conviene mezclar sus credenciales.
                if (!found) security = current
                else if (security != current) ambiguous = 1
                found = 1
            }
        }
        END {
            if (ambiguous || !found) print "UNKNOWN"
            else print security
        }'
}

# NetworkManager crea/activa el perfil al conectar. Intentamos dejar su
# autoconexión habilitada cuando el perfil usa el nombre habitual del SSID;
# si ya existe otro nombre, no se renombra ni se elimina el perfil existente.
enable_autoconnect() {
    # El terminador global protege un nombre que empiece por "-"; el selector
    # literal "id" (no la opción --id) indica que el valor es el nombre del perfil.
    nmcli_c -- connection modify id "$1" connection.autoconnect yes \
        >/dev/null 2>&1 || true
}

choice=$(
    {
        wifi_list yes | awk "$TERSE_AWK"'
            {
                nf = split_terse($0, f)
                if ((nf == 4 || nf == 5) && f[2] != "") {
                    display = sprintf("%s %s  [%s%%]", (f[1] == "*" ? "*" : " "), f[2], f[3])
                    # La segunda columna lleva BSSID pero Fuzzel sólo muestra
                    # la primera (--with-nth=1) y devuelve la línea completa.
                    if (nf == 5 && f[5] != "")
                        printf "%s\t%s\n", display, f[5]
                    else
                        printf "%s\n", display
                }
            }'
        printf '  Buscar redes\n'
        printf '  Desconectar\n'
    } | fuzzel --dmenu --prompt='WiFi › ' --minimal-lines --with-nth=1 --cache=/dev/null
) || exit 0

[ "${choice:-}" ] || exit 0

case "$choice" in
    '  Buscar redes'|'Buscar redes')
        if nmcli_c device wifi rescan 2>/dev/null; then
            # El escaneo es asíncrono; se da tiempo a que nmcli publique los BSSID.
            sleep 2
            exec bash "$SCRIPT_PATH"
        else
            notify "No se pudo iniciar el escaneo de redes"
        fi
        ;;
    '  Desconectar'|'Desconectar')
        dev=$(nmcli_c -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$2 == "wifi" && $3 == "connected" { print $1; exit }')
        if [ -n "${dev:-}" ] && nmcli_c -- device disconnect "$dev" 2>/dev/null; then
            notify "Desconectado de $dev"
        else
            notify "No había una conexión WiFi activa"
        fi
        ;;
    *)
        # Fuzzel devuelve la línea completa, pero muestra sólo la primera
        # columna. El último tabulador separa el BSSID invisible del texto.
        tab=$(printf '\t')
        bssid=
        case $choice in
            *"$tab"*)
                entry=$(printf '%s\n' "$choice" | sed 's/\t[^\t]*$//')
                bssid=$(printf '%s\n' "$choice" | sed 's/.*\t//')
                ;;
            *) entry=$choice ;;
        esac
        # Quitar sólo los dos caracteres de prefijo conserva asteriscos del SSID.
        case $entry in
            '* '*|'  '*) entry=${entry#??} ;;
            *) ;;
        esac
        # El sufijo es el último campo del menú; la señal puede ser numérica,
        # vacía o «--» cuando nmcli no tiene una medición.
        ssid=$(printf '%s\n' "$entry" | sed 's/  \[[^]]*%\]$//')
        signal=$(printf '%s\n' "$entry" | sed -n 's/.*  \[\([^]]*\)%\]$/\1/p')
        [ -n "${ssid:-}" ] || exit 0
        if [ -n "$bssid" ] && ! printf '%s\n' "$bssid" | \
            grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$'; then
            notify "BSSID no válido"
            exit 0
        fi
        # Si no hay BSSID, la señal distingue AP con el mismo SSID; si sigue
        # habiendo ambigüedad, security_of devuelve UNKNOWN y pide contraseña.
        if ! sec=$(security_of "$ssid" "$signal" "$bssid"); then
            sec=UNKNOWN
        fi
        # El terminador global evita que un SSID que empieza con «-» sea
        # interpretado como una opción de nmcli. BSSID fija el AP seleccionado.
        # UNKNOWN y cualquier valor distinto del vacío piden contraseña.
        set -- device wifi connect "$ssid"
        if [ -n "$bssid" ]; then
            set -- "$@" bssid "$bssid"
        fi
        case $sec in
            '')
                if nmcli_c -- "$@" 2>/dev/null; then
                    enable_autoconnect "$ssid"
                    notify "Conectado a $ssid"
                else
                    notify "No se pudo conectar a $ssid"
                fi
                ;;
            *)
                # La contraseña se escribe en stdin con --ask; nunca aparece
                # en argv, historial de comandos o /proc/<pid>/cmdline.
                # --ask y -- van antes del objeto device: -- protege un SSID
                # que empiece por guion y nmcli no interpreta ese SSID como opción.
                pass=$(fuzzel --dmenu --password='*' \
                    --prompt-only="Contraseña de $ssid › " \
                    --cache=/dev/null 2>/dev/null) || exit 0
                [ -n "${pass:-}" ] || exit 0
                if printf '%s\n' "$pass" | \
                    nmcli_c --ask -- "$@" 2>/dev/null; then
                    enable_autoconnect "$ssid"
                    notify "Conectado a $ssid"
                else
                    notify "No se pudo conectar a $ssid; revisa la contraseña"
                fi
                unset pass
                ;;
        esac
        ;;
esac
