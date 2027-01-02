#!/usr/bin/env bash
# Detecta la distribución XKB del sistema sin ejecutar archivos de configuración.
# La variable KEYMAP de la consola no se usa como sustituto de XKBLAYOUT.
set -Eeuo pipefail

LOCALECTL=${LYCS_LOCALECTL:-localectl}
VCONSOLE_CONF=${LYCS_VCONSOLE_CONF:-/etc/vconsole.conf}
DEFAULT_KEYBOARD_CONF=${LYCS_DEFAULT_KEYBOARD_CONF:-/etc/default/keyboard}
OUTPUT=
DRY_RUN=0

usage() {
    cat <<'EOF'
Uso: detect-keyboard-layout.sh --output ARCHIVO [--dry-run]
       detect-keyboard-layout.sh --dry-run

Detecta X11 Layout con localectl y, como respaldos, XKBLAYOUT en
/etc/vconsole.conf y /etc/default/keyboard.
Si no hay una distribución XKB válida, utiliza us. KEYMAP de la consola se
ignora deliberadamente porque no equivale a una distribución XKB.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --output)
            [[ $# -ge 2 ]] || { usage >&2; exit 2; }
            OUTPUT=$2
            shift 2
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
done

trim() {
    local value=$1
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

valid_layout() {
    [[ $1 =~ ^[a-zA-Z0-9_,+.-]+$ ]]
}

# Lee valores de archivos env sin hacer source: un archivo del sistema no debe
# poder ejecutar comandos durante la instalación.
read_env_value() {
    local file=$1 key=$2 line value
    [[ -r $file ]] || return 1
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?${key}[[:space:]]*= ]]; then
            value=${line#*=}
            value=$(trim "$value")
            value=${value%%[[:space:]]\#*}
            value=$(trim "$value")
            if (( ${#value} >= 2 )) && [[ $value == \"*\" || $value == \'*\' ]]; then
                value=${value:1:${#value}-2}
            fi
            printf '%s\n' "$value"
            return 0
        fi
    done < "$file"
    return 1
}

sanitize_fields() {
    variant=$(trim "$variant")
    options=$(trim "$options")
    [[ $variant == '(none)' ]] && variant=
    [[ $options == '(none)' ]] && options=
    if [[ -n $variant ]] && [[ ! $variant =~ ^[a-zA-Z0-9_,+.-]*$ ]]; then
        printf 'Aviso: variante XKB no válida; se descarta: %s\n' "$variant" >&2
        variant=
    fi
    if [[ -n $options ]] && [[ ! $options =~ ^[a-zA-Z0-9_:+,.-]*$ ]]; then
        printf 'Aviso: opciones XKB no válidas; se descartan: %s\n' "$options" >&2
        options=
    fi
}

layout=
variant=
options=
source_name=

try_localectl() {
    local output
    command -v "$LOCALECTL" >/dev/null 2>&1 || return 1
    output=$("$LOCALECTL" status 2>/dev/null) || return 1
    layout=$(printf '%s\n' "$output" | awk '
        index($0, "X11 Layout:") == 1 {
            sub(/^X11 Layout:[[:space:]]*/, "")
            print
            exit
        }')
    variant=$(printf '%s\n' "$output" | awk '
        index($0, "X11 Variant:") == 1 {
            sub(/^X11 Variant:[[:space:]]*/, "")
            print
            exit
        }')
    options=$(printf '%s\n' "$output" | awk '
        index($0, "X11 Options:") == 1 {
            sub(/^X11 Options:[[:space:]]*/, "")
            print
            exit
        }')
    layout=$(trim "$layout")
    valid_layout "$layout" || return 1
    source_name=localectl
    sanitize_fields
}

try_env_file() {
    local file=$1 label=$2 candidate
    candidate=$(read_env_value "$file" XKBLAYOUT) || return 1
    candidate=$(trim "$candidate")
    valid_layout "$candidate" || return 1
    layout=$candidate
    variant=$(read_env_value "$file" XKBVARIANT || true)
    options=$(read_env_value "$file" XKBOPTIONS || true)
    source_name=$label
    sanitize_fields
}

# Prioridad: sistema systemd, vconsole Arch y keyboard Debian. En todos los
# casos se lee únicamente XKBLAYOUT, nunca KEYMAP de la consola.
if try_localectl; then
    :
elif try_env_file "$VCONSOLE_CONF" "$VCONSOLE_CONF"; then
    :
elif try_env_file "$DEFAULT_KEYBOARD_CONF" "$DEFAULT_KEYBOARD_CONF"; then
    :
else
    layout=us
    variant=
    options=
    source_name='valor predeterminado'
fi

emit_config() {
    printf '# Generado por lycs-shell desde la configuración XKB del sistema.\n'
    printf 'xkb_rules_layout=%s\n' "$layout"
    if [[ -n $variant ]]; then
        printf 'xkb_rules_variant=%s\n' "$variant"
    fi
    if [[ -n $options ]]; then
        printf 'xkb_rules_options=%s\n' "$options"
    fi
}

write_config() {
    local destination=$1
    if [[ $destination == - ]]; then
        emit_config
    else
        emit_config > "$destination"
    fi
}

printf 'Distribución XKB: %s (fuente: %s)\n' "$layout" "$source_name" >&2
if (( DRY_RUN )); then
    write_config -
    exit 0
fi

[[ -n $OUTPUT ]] || { usage >&2; exit 2; }
mkdir -p "$(dirname -- "$OUTPUT")"
write_config "$OUTPUT"
