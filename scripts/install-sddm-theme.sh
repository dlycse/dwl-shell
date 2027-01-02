#!/usr/bin/env bash
# Instala el tema SDDM Obsidian local, creado desde cero para este repositorio.
# No descarga temas ni ejecuta el instalador de terceros.
set -Eeuo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
if [[ -z "${HOME:-}" ]]; then
    printf 'Error: HOME no está definido\n' >&2
    exit 1
fi
THEME_NAME=obsidian-mango
THEME_SRC="$REPO_DIR/config/sddm/$THEME_NAME"
THEME_DST=${SDDM_THEME_DST:-/usr/share/sddm/themes/$THEME_NAME}
SDDM_CONF=${SDDM_CONF:-/etc/sddm.conf}
DRY_RUN=${DRY_RUN:-0}
FORCE_CONFIG=${FORCE_CONFIG:-0}
BACKUP_ROOT=${MANGO_SDDM_BACKUP_ROOT:-$HOME/.config/mango-shell-sddm-backup}
BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$$"
declare -A BACKUP_PATHS=()
BACKUP_COUNT=0

usage() {
    cat <<EOF
Uso: $0 [--dry-run] [--force] [--no-activate]

Instala $THEME_NAME en $THEME_DST y selecciona ese tema en $SDDM_CONF.
No habilita sddm.service ni reinicia el gestor de pantalla.

  --dry-run       no modifica archivos
  --force         reemplaza archivos del tema existentes, con respaldo
  --no-activate   instala archivos sin cambiar Current
  -h, --help      muestra esta ayuda
EOF
}

info() { printf '==> %s\n' "$*"; }
warn() { printf 'Aviso: %s\n' "$*" >&2; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

run() {
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

as_root() {
    if (( EUID == 0 )); then
        run "$@"
    else
        run sudo "$@"
    fi
}

backup_path() {
    local src=$1 label=$2 destination
    [[ -e "$src" || -L "$src" ]] || return 0
    if [[ -n "${BACKUP_PATHS[$src]+present}" ]]; then
        return 0
    fi
    destination="$BACKUP_DIR/$label"
    if [[ -e "$destination" || -L "$destination" ]]; then
        destination="$destination-$((${#BACKUP_PATHS[@]} + 1))"
    fi
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] respaldo %s -> %s\n' "$src" "$destination"
    else
        mkdir -p "$(dirname "$destination")"
        cp -a -- "$src" "$destination" || die "no se pudo respaldar $src"
        if (( BACKUP_COUNT == 0 )); then
            mkdir -p "$BACKUP_DIR"
            : > "$BACKUP_DIR/MANIFEST.txt"
        fi
        printf '%s\t%s\n' "$src" "$destination" >> "$BACKUP_DIR/MANIFEST.txt"
        info "Respaldo: $destination"
    fi
    BACKUP_PATHS[$src]=$destination
    ((BACKUP_COUNT += 1))
}

install_one() {
    local src=$1 dst=$2 label=$3
    [[ -f "$src" ]] || die "falta el archivo del tema: $src"
    if [[ -e "$dst" || -L "$dst" ]]; then
        if [[ -f "$dst" ]] && cmp -s -- "$src" "$dst"; then
            info "Sin cambios: $dst"
            return 0
        fi
        if [[ -d "$dst" && ! -L "$dst" ]]; then
            die "el destino es un directorio: $dst"
        fi
        if [[ "$FORCE_CONFIG" != 1 ]]; then
            info "Conservo archivo existente (usa --force para reemplazarlo): $dst"
            return 0
        fi
        backup_path "$dst" "$label"
    fi
    as_root mkdir -p "$(dirname "$dst")"
    as_root install -m644 "$src" "$dst"
}

activate_theme() {
    local tmp
    if [[ "$DRY_RUN" == 1 ]]; then
        if [[ -f "$SDDM_CONF" ]] && grep -Eq "^[[:space:]]*Current[[:space:]]*=[[:space:]]*$THEME_NAME[[:space:]]*$" "$SDDM_CONF"; then
            info "El tema ya está seleccionado en $SDDM_CONF"
        else
            printf '  [simulación] seleccionaría %s en %s\n' "$THEME_NAME" "$SDDM_CONF"
        fi
        return 0
    fi

    tmp=$(mktemp "${TMPDIR:-/tmp}/obsidian-sddm.XXXXXX")
    if [[ -f "$SDDM_CONF" ]]; then
        # /etc/sddm.conf tiene prioridad sobre /etc/sddm.conf.d en SDDM.
        # Reemplaza Current sólo dentro de [Theme], conservando el resto.
        awk -v theme="$THEME_NAME" '
            function emit_current() {
                if (in_theme && !written) {
                    print "Current=" theme
                    written = 1
                }
            }
            /^[[:space:]]*\[/ {
                if (in_theme) emit_current()
                in_theme = ($0 ~ /^[[:space:]]*\[Theme\][[:space:]]*$/)
                if (in_theme) seen = 1
                print
                next
            }
            in_theme && /^[[:space:]]*Current[[:space:]]*=/ {
                if (!written) {
                    print "Current=" theme
                    written = 1
                }
                next
            }
            { print }
            END {
                if (!seen) {
                    print ""
                    print "[Theme]"
                    print "Current=" theme
                } else if (in_theme) {
                    emit_current()
                }
            }
        ' "$SDDM_CONF" > "$tmp" || { rm -f "$tmp"; die "no se pudo leer $SDDM_CONF"; }
    else
        printf '[Theme]\nCurrent=%s\n' "$THEME_NAME" > "$tmp"
    fi

    if [[ -f "$SDDM_CONF" ]] && cmp -s -- "$tmp" "$SDDM_CONF"; then
        rm -f "$tmp"
        info "El tema ya está seleccionado en $SDDM_CONF"
        return 0
    fi
    if [[ -f "$SDDM_CONF" || -L "$SDDM_CONF" ]]; then
        backup_path "$SDDM_CONF" "system/${SDDM_CONF#/}"
    fi
    as_root mkdir -p "$(dirname "$SDDM_CONF")"
    as_root install -m644 "$tmp" "$SDDM_CONF"
    rm -f "$tmp"
    info "Tema activo: $THEME_NAME"
}

ACTIVATE=1
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --force|--force-config) FORCE_CONFIG=1 ;;
        --no-activate) ACTIVATE=0 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "opción desconocida: $1" ;;
    esac
    shift
done

[[ -d "$THEME_SRC" ]] || die "no existe el tema local: $THEME_SRC"
for file in Main.qml metadata.desktop theme.conf background.svg; do
    [[ -f "$THEME_SRC/$file" ]] || die "falta $THEME_SRC/$file"
done
grep -Eq '^MainScript=Main\.qml$' "$THEME_SRC/metadata.desktop" \
    || die "metadata.desktop no apunta a Main.qml"
grep -Eq '^Theme-API=2\.0$' "$THEME_SRC/metadata.desktop" \
    || die "el tema requiere Theme-API=2.0"
grep -Eq '^QtVersion=6$' "$THEME_SRC/metadata.desktop" \
    || die "metadata.desktop debe declarar QtVersion=6"

# No mezclar archivos de temas distintos. Exigir --force sólo si existe un
# archivo que difiera; un directorio vacío o con archivos faltantes puede
# completarse sin reemplazar nada. Si el destino no es un directorio, detenerse.
if [[ -e "$THEME_DST" || -L "$THEME_DST" ]] && [[ ! -d "$THEME_DST" || -L "$THEME_DST" ]]; then
    die "el destino del tema no es un directorio: $THEME_DST"
fi
if [[ -d "$THEME_DST" && "$FORCE_CONFIG" != 1 ]]; then
    theme_existing=0
    for file in Main.qml metadata.desktop theme.conf background.svg; do
        if [[ -e "$THEME_DST/$file" || -L "$THEME_DST/$file" ]]; then
            theme_existing=1
            if [[ ! -f "$THEME_DST/$file" ]] || ! cmp -s -- "$THEME_SRC/$file" "$THEME_DST/$file"; then
                die "el tema ya existe y difiere en $THEME_DST/$file; usa --force para respaldarlo y reemplazarlo"
            fi
        fi
    done
    if (( theme_existing )); then
        info "Conservo los archivos idénticos de $THEME_DST e instalo los que falten"
    fi
fi

if (( EUID != 0 )) && [[ "$DRY_RUN" != 1 ]]; then
    command -v sudo >/dev/null 2>&1 || die "se necesita sudo para instalar en /usr y /etc"
fi

info "Instalando tema local $THEME_NAME"
for file in Main.qml metadata.desktop theme.conf background.svg; do
    install_one "$THEME_SRC/$file" "$THEME_DST/$file" "system/${THEME_DST#/}/$file"
done
if (( ACTIVATE )); then
    activate_theme
else
    info "No se modificó la selección de tema"
fi

if [[ "$DRY_RUN" != 1 && "$BACKUP_COUNT" -gt 0 ]]; then
    info "Respaldo SDDM: $BACKUP_DIR (MANIFEST.txt incluido)"
fi
info "Prueba visual en Arch: sddm-greeter-qt6 --test-mode --theme $THEME_DST"
if [[ "${SDDM_SERVICE_MANAGED_BY_INSTALLER:-0}" == 1 ]]; then
    info "La activación de sddm.service será gestionada por install.sh"
else
    info "No se habilitó ni reinició SDDM"
fi
