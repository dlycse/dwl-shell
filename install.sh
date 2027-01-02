#!/usr/bin/env bash
# lycs-shell para Arch Linux con MangoWM/Mangobar.
# No usa dwl, Electron, AGS, Eww, swww ni fondos animados.
set -Eeuo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$SCRIPT_DIR
if [[ -z "${HOME:-}" ]]; then
    printf 'Error: HOME no está definido\n' >&2
    exit 1
fi
DRY_RUN=0
NO_DEPS=0
CONFIG_ONLY=0
SDDM_THEME=1
FORCE_CONFIG=0
MANGO_PACKAGE=arch
MANGOBAR_PACKAGE=auto
AUR_HELPER=
BACKUP_ROOT=${MANGO_BACKUP_ROOT:-$HOME/.config/mango-shell-backup}
BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$$"
BUILD_DIR=
declare -A BACKUP_PATHS=()
BACKUP_COUNT=0
SOURCE_MANGOBAR=0
MANGOBAR_REF=0.2.3
MANGOBAR_COMMIT=b9dbdf0912987cf12cff8bf7a73bead394a4c945
JSONC_VALIDATOR="$SCRIPT_DIR/scripts/validate-jsonc.py"

usage() {
    cat <<'EOF'
Uso: ./install.sh [opciones]

Instala MangoWM, Mangobar y lycs-shell en Arch Linux. Detecta la distribución
XKB del sistema y genera ~/.config/mango/keyboard.conf; KEYMAP de la consola
no se usa como sustituto de XKBLAYOUT. Por defecto se conservan las
configuraciones existentes de ~/.config. --force-config las reemplaza después
de crear un respaldo con MANIFEST.txt.

  --dry-run                 muestra acciones sin modificar nada
  --config-only             sólo instala archivos en ~/.config; sin paquetes ni sistema
  --no-deps                 no instala paquetes; comprueba los binarios existentes
  --no-sddm-theme           omite SDDM y el tema Obsidian
  --force-config            reemplaza configuraciones existentes, con respaldo
  --mango-package=arch|aur  paquete estable de Arch (defecto) o mangowm-git AUR
  --mangobar-package=auto|aur|source|existing
                            auto: conserva uno instalado, usa AUR si hay helper,
                            si no compila la etiqueta 0.2.3 localmente
  --aur-helper=COMANDO      yay, paru, pikaur u otro helper compatible
  --backup-root=DIRECTORIO  cambia ~/.config/mango-shell-backup
  -h, --help                muestra esta ayuda

Al finalizar una instalación completa, se habilita e inicia sddm.service si se
instala el tema SDDM. --no-sddm-theme y --config-only omiten esa activación.
Después de una instalación real hay que probar Wayland, Mangobar/IPC, monitores,
audio, red y QML en el equipo de destino.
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

cleanup() {
    if [[ -n "$BUILD_DIR" && -d "$BUILD_DIR" ]]; then
        rm -rf -- "$BUILD_DIR"
    fi
}
trap cleanup EXIT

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

find_aur_helper() {
    local candidate
    if [[ -n "$AUR_HELPER" ]]; then
        command -v "$AUR_HELPER" >/dev/null 2>&1 \
            || die "no se encontró el helper AUR indicado: $AUR_HELPER"
        return 0
    fi
    for candidate in yay paru pikaur; do
        if command -v "$candidate" >/dev/null 2>&1; then
            AUR_HELPER=$candidate
            return 0
        fi
    done
    return 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --config-only) CONFIG_ONLY=1; NO_DEPS=1 ;;
        --no-deps) NO_DEPS=1 ;;
        --no-sddm-theme) SDDM_THEME=0 ;;
        --force-config) FORCE_CONFIG=1 ;;
        --mango-package=*) MANGO_PACKAGE=${1#*=} ;;
        --mangobar-package=*) MANGOBAR_PACKAGE=${1#*=} ;;
        --aur-helper=*) AUR_HELPER=${1#*=} ;;
        --backup-root=*)
            BACKUP_ROOT=${1#*=}
            BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$$"
            ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "opción desconocida: $1" ;;
    esac
    shift
done

[[ "$MANGO_PACKAGE" == arch || "$MANGO_PACKAGE" == aur ]] \
    || die "--mango-package debe ser arch o aur"
[[ "$MANGOBAR_PACKAGE" == auto || "$MANGOBAR_PACKAGE" == aur || "$MANGOBAR_PACKAGE" == source || "$MANGOBAR_PACKAGE" == existing ]] \
    || die "--mangobar-package debe ser auto, aur, source o existing"
# No se necesita Arch ni sudo para revisar el repositorio con --dry-run o
# --config-only. En modo sistema sí se comprueban estos requisitos.
if [[ "$DRY_RUN" != 1 && "$CONFIG_ONLY" != 1 ]]; then
    [[ -r /etc/os-release ]] || die "no se encontró /etc/os-release"
    # shellcheck disable=SC1091
    . /etc/os-release
    [[ "${ID:-}" == arch ]] \
        || die "este instalador es para Arch Linux (ID=arch); detectado: ${ID:-desconocido}"
    command -v pacman >/dev/null 2>&1 || die "no se encontró pacman"
    if (( EUID != 0 )); then
        command -v sudo >/dev/null 2>&1 || die "se necesita sudo"
    fi
fi

# Comprueba que el repositorio completo está antes de tocar el sistema.
for file in \
    config/mango/config.conf config/mango/bind.conf config/mango/monitors.conf \
    config/mango/mango.desktop config/mango/scripts/wallpaper.sh \
    config/mango/scripts/osd.sh config/mango/scripts/screenshot.sh \
    config/mango/scripts/network-menu.sh config/mango/scripts/session-menu.sh \
    config/mango/scripts/bluetooth-menu.sh \
    config/mango/scripts/welcome.sh config/mango/scripts/monitors.sh \
    config/mangobar/config.jsonc config/mangobar/style.css \
    config/fuzzel/fuzzel.ini config/fuzzel/lycs-shell-welcome.desktop \
    config/mako/config config/kitty/kitty.conf \
    config/fish/config.fish config/fish/functions/fish_prompt.fish \
    config/fish/functions/fish_right_prompt.fish config/fish/functions/fish_greeting.fish \
    config/wob/wob.ini config/swayidle/config config/mango/wallpaper.png \
    scripts/install-sddm-theme.sh scripts/validate-jsonc.py \
    scripts/detect-keyboard-layout.sh; do
    [[ -f "$REPO_DIR/$file" ]] || die "falta el archivo del repositorio: $REPO_DIR/$file"
done
if [[ "$SDDM_THEME" == 1 ]]; then
    for file in Main.qml metadata.desktop theme.conf background.svg; do
        [[ -f "$REPO_DIR/config/sddm/obsidian-mango/$file" ]] \
            || die "falta el tema SDDM: config/sddm/obsidian-mango/$file"
    done
fi

validate_jsonc_file() {
    local file=$1
    if command -v python3 >/dev/null 2>&1; then
        python3 "$JSONC_VALIDATOR" --quiet "$file" \
            || die "JSONC inválido: $file"
    elif [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] validación JSONC con python3: %s\n' "$file"
    else
        die "falta python3 para validar $file"
    fi
}

# Esta validación es sólo de los archivos de referencia. La validación nativa
# de Mango se hace después de copiar la configuración, pero antes de registrar
# la sesión, instalar SDDM o habilitar servicios.
validate_source_files() {
    local script
    for script in "$REPO_DIR"/config/mango/scripts/*.sh; do
        bash -n "$script" || die "sintaxis Bash incorrecta: $script"
    done
    bash -n "$REPO_DIR/scripts/install-sddm-theme.sh" \
        || die "sintaxis Bash incorrecta: scripts/install-sddm-theme.sh"
    bash -n "$REPO_DIR/scripts/detect-keyboard-layout.sh" \
        || die "sintaxis Bash incorrecta: scripts/detect-keyboard-layout.sh"
    validate_jsonc_file "$REPO_DIR/config/mangobar/config.jsonc"
    grep -Eq '^source=~/.config/mango/keyboard.conf$' \
        "$REPO_DIR/config/mango/config.conf" \
        || die "config/mango/config.conf no enlaza keyboard.conf"
    grep -Eq '^Name=lycs-shell · Bienvenida$' \
        "$REPO_DIR/config/fuzzel/lycs-shell-welcome.desktop" \
        || die "la entrada de bienvenida no tiene el nombre lycs-shell"
    grep -Eq '^Exec=.*welcome\.sh manual' \
        "$REPO_DIR/config/fuzzel/lycs-shell-welcome.desktop" \
        || die "la entrada de Fuzzel no ejecuta welcome.sh manual"
    if [[ "$SDDM_THEME" == 1 ]]; then
        grep -Eq '^MainScript=Main\.qml$' \
            "$REPO_DIR/config/sddm/obsidian-mango/metadata.desktop" \
            || die "metadata.desktop no apunta a Main.qml"
        grep -Eq '^Theme-API=2\.0$' \
            "$REPO_DIR/config/sddm/obsidian-mango/metadata.desktop" \
            || die "el tema SDDM requiere Theme-API=2.0"
        grep -Eq '^QtVersion=6$' \
            "$REPO_DIR/config/sddm/obsidian-mango/metadata.desktop" \
            || die "metadata.desktop debe declarar QtVersion=6"
    fi
    info "Archivos de referencia revisados (sintaxis y JSONC)"
}
validate_source_files

BASE_PACKAGES=(
    base-devel git pkgconf meson ninja python
    wayland wayland-protocols libinput libdrm pixman libxkbcommon pcre2
    pango cairo cjson libxcb xcb-util-wm libglvnd mesa xorg-xwayland seatd wlroots0.20 scenefx
    kitty fish fuzzel mako swaybg waylock swayidle wob brightnessctl
    pipewire wireplumber pipewire-pulse libpulse
    networkmanager bluez bluez-utils libnotify dbus upower procps-ng
    wl-clipboard grim slurp wlr-randr jq playerctl
    ttf-jetbrains-mono-nerd ttf-jetbrains-mono
    # Dependencias de compilación de Mangobar 0.2.3 (meson.build).
    # libxkbcommon ya está arriba y proporciona xkbregistry; systemd-libs
    # proporciona libudev.so y libsystemd. xcb-util-wm proporciona xcb-icccm
    # libglvnd proporciona glesv2 y mesa proporciona el controlador OpenGL.
    # No usar nombres de biblioteca como paquetes Arch inexistentes
    # (libxkbregistry/libudev).
    fcft tllist gdk-pixbuf2 alsa-lib systemd-libs
)
AUR_PACKAGES=()
[[ "$MANGO_PACKAGE" == arch ]] && BASE_PACKAGES+=(mangowm) || AUR_PACKAGES+=(mangowm-git)
[[ "$SDDM_THEME" == 1 ]] && BASE_PACKAGES+=(sddm qt6-base qt6-declarative qt6-svg)

if (( NO_DEPS || CONFIG_ONLY )); then
    MANGOBAR_PACKAGE=existing
elif [[ "$MANGOBAR_PACKAGE" == auto ]]; then
    if command -v mangobar >/dev/null 2>&1; then
        MANGOBAR_PACKAGE=existing
        info "mangobar ya está disponible; se conservará"
    elif find_aur_helper >/dev/null 2>&1; then
        MANGOBAR_PACKAGE=aur
    else
        MANGOBAR_PACKAGE=source
        info "No hay helper AUR; se compilará Mangobar 0.2.3 localmente"
    fi
fi
[[ "$MANGOBAR_PACKAGE" == aur ]] && AUR_PACKAGES+=(mangobar-git)
[[ "$MANGOBAR_PACKAGE" == source ]] && SOURCE_MANGOBAR=1

# Con --no-deps/--config-only no se instala ningún paquete AUR. En --dry-run
# tampoco hace falta tener un helper instalado: la simulación debe funcionar en
# un equipo sin yay/paru/pikaur.
if ((${#AUR_PACKAGES[@]})) && (( DRY_RUN == 0 && NO_DEPS == 0 && CONFIG_ONLY == 0 )); then
    find_aur_helper >/dev/null 2>&1 \
        || die "se solicitan paquetes AUR pero no hay yay, paru o pikaur; usa --mangobar-package=source o --mango-package=arch"
    (( EUID != 0 )) \
        || die "no ejecutes helpers AUR como root; inicia el instalador con tu usuario normal"
fi

install_base_packages() {
    (( NO_DEPS || CONFIG_ONLY )) && return 0
    ((${#BASE_PACKAGES[@]})) || return 0
    info "Instalando dependencias de Arch (${#BASE_PACKAGES[@]} paquetes)"
    if (( EUID == 0 )); then
        run pacman -S --needed "${BASE_PACKAGES[@]}"
    else
        run sudo pacman -S --needed "${BASE_PACKAGES[@]}"
    fi
}

install_aur_packages() {
    (( NO_DEPS || CONFIG_ONLY )) && return 0
    ((${#AUR_PACKAGES[@]})) || return 0
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] helper AUR -S --needed'
        printf ' %q' "${AUR_PACKAGES[@]}"
        printf '\n'
        return 0
    fi
    find_aur_helper >/dev/null 2>&1 || die "no hay un helper AUR disponible"
    info "Instalando paquetes AUR: ${AUR_PACKAGES[*]}"
    run "$AUR_HELPER" -S --needed "${AUR_PACKAGES[@]}"
}

build_mangobar() {
    (( SOURCE_MANGOBAR )) || return 0
    (( NO_DEPS || CONFIG_ONLY )) && return 0
    local src actual
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] git clone --depth 1 --branch %s https://github.com/mangowm/mangobar.git\n' "$MANGOBAR_REF"
        printf '  [simulación] meson setup build --prefix=/usr/local --buildtype=release\n'
        printf '  [simulación] ninja -C build && ninja -C build install (con privilegios)\n'
        backup_path /usr/local/bin/mangobar system/usr/local/bin/mangobar
        return 0
    fi
    for command in git meson ninja pkg-config; do
        command -v "$command" >/dev/null 2>&1 || die "falta $command para compilar Mangobar"
    done
    BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/mango-shell-build.XXXXXX")
    src="$BUILD_DIR/mangobar"
    info "Compilando Mangobar $MANGOBAR_REF en una copia temporal"
    git clone --quiet --depth 1 --branch "$MANGOBAR_REF" \
        https://github.com/mangowm/mangobar.git "$src"
    actual=$(git -C "$src" rev-parse HEAD)
    [[ "$actual" == "$MANGOBAR_COMMIT" ]] \
        || die "el commit de Mangobar cambió: esperado $MANGOBAR_COMMIT, obtenido $actual"
    (
        cd "$src"
        meson setup build --prefix=/usr/local --buildtype=release
        ninja -C build
    )
    [[ -x "$src/build/mangobar" ]] || die "la compilación no produjo build/mangobar"
    backup_path /usr/local/bin/mangobar system/usr/local/bin/mangobar
    as_root ninja -C "$src/build" install
    [[ -x /usr/local/bin/mangobar ]] || die "no se instaló /usr/local/bin/mangobar"
    info "Mangobar compilado e instalado en /usr/local/bin/mangobar"
}

verify_commands() {
    (( DRY_RUN == 0 && CONFIG_ONLY == 0 )) || return 0
    local command
    # mmsg se instala junto con Mango y permite diagnosticar el IPC desde una
    # terminal; wlr-randr permite conocer los nombres de las salidas.
    for command in mango mmsg kitty fish fuzzel mako swaybg waylock swayidle wob wpctl brightnessctl grim slurp wlr-randr playerctl pkill awk nmcli jq bluetoothctl; do
        command -v "$command" >/dev/null 2>&1 \
            || die "falta el binario $command; revisa la instalación de paquetes"
    done
    if ! command -v mangobar >/dev/null 2>&1 && [[ ! -x /usr/local/bin/mangobar ]]; then
        die "falta mangobar; revisa el paquete o /usr/local/bin"
    fi
    if [[ "$SDDM_THEME" == 1 ]]; then
        # SDDM 0.21+ usa este binario cuando el metadato declara QtVersion=6.
        # No conviene activar un tema que no puede cargar el greeter instalado.
        if ! command -v sddm-greeter-qt6 >/dev/null 2>&1 && [[ ! -x /usr/bin/sddm-greeter-qt6 ]]; then
            die "falta sddm-greeter-qt6; instala SDDM 0.21+ con Qt 6 o usa --no-sddm-theme"
        fi
    fi
}

install_user_file() {
    local src=$1 rel=$2 mode=$3
    local dst=${4:-"$HOME/.config/$2"}
    local backup_label=${5:-"home/.config/$rel"}
    [[ -f "$src" ]] || die "falta el archivo de configuración: $src"
    if [[ -e "$dst" || -L "$dst" ]]; then
        if [[ -f "$dst" ]] && cmp -s -- "$src" "$dst"; then
            # Un script copiado anteriormente podría perder su bit de
            # ejecución. Reparamos sólo scripts; las configuraciones idénticas
            # conservan sus permisos y nunca seguimos un symlink con chmod.
            if [[ ! -L "$dst" && "$mode" == 755 ]]; then
                run chmod "$mode" "$dst" \
                    || die "no se pudo establecer el modo $mode en $dst"
            fi
            info "Sin cambios de contenido: $dst"
            return 0
        fi
        if [[ -d "$dst" && ! -L "$dst" ]]; then
            die "el destino es un directorio: $dst"
        fi
        if [[ "$FORCE_CONFIG" != 1 ]]; then
            info "Conservo configuración existente (usa --force-config para reemplazarla): $dst"
            return 0
        fi
        backup_path "$dst" "$backup_label"
    fi
    run mkdir -p "$(dirname "$dst")"
    run install -m"$mode" "$src" "$dst"
}

install_user_configs() {
    local entries=(
        mango/config.conf:644
        mango/bind.conf:644
        mango/monitors.conf:644
        mango/scripts/wallpaper.sh:755
        mango/scripts/osd.sh:755
        mango/scripts/screenshot.sh:755
        mango/scripts/network-menu.sh:755
        mango/scripts/session-menu.sh:755
        mango/scripts/bluetooth-menu.sh:755
        mango/scripts/welcome.sh:755
        mango/scripts/monitors.sh:755
        mangobar/config.jsonc:644
        mangobar/style.css:644
        fuzzel/fuzzel.ini:644
        mako/config:644
        kitty/kitty.conf:644
        fish/config.fish:644
        fish/functions/fish_prompt.fish:644
        fish/functions/fish_right_prompt.fish:644
        fish/functions/fish_greeting.fish:644
        wob/wob.ini:644
        swayidle/config:644
        mango/wallpaper.png:644
    )
    local entry rel mode
    for entry in "${entries[@]}"; do
        rel=${entry%:*}
        mode=${entry##*:}
        install_user_file "$REPO_DIR/config/$rel" "$rel" "$mode"
    done

    # Fuzzel descubre la entrada como una aplicación de usuario, sin depender
    # de que ~/.local/bin forme parte del PATH de la sesión gráfica.
    install_user_file \
        "$REPO_DIR/config/fuzzel/lycs-shell-welcome.desktop" \
        fuzzel/lycs-shell-welcome.desktop 644 \
        "$HOME/.local/share/applications/lycs-shell-welcome.desktop" \
        home/.local/share/applications/lycs-shell-welcome.desktop
}

install_keyboard_config() {
    local dst="$HOME/.config/mango/keyboard.conf"
    local tmp

    if [[ "$DRY_RUN" == 1 ]]; then
        bash "$SCRIPT_DIR/scripts/detect-keyboard-layout.sh" --dry-run
        printf '  [simulación] instalaría la distribución detectada en %s\n' "$dst"
        return 0
    fi

    # Es un archivo generado: se actualiza en cada instalación y cualquier
    # versión anterior se respalda antes de reemplazarla.
    if [[ -z "$BUILD_DIR" ]]; then
        BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/mango-shell-keyboard.XXXXXX") \
            || die "no se pudo crear el directorio temporal para keyboard.conf"
    fi
    tmp="$BUILD_DIR/keyboard.conf"
    bash "$SCRIPT_DIR/scripts/detect-keyboard-layout.sh" --output "$tmp" \
        || die "no se pudo detectar la distribución XKB"

    if [[ -e "$dst" || -L "$dst" ]]; then
        if [[ -f "$dst" ]] && cmp -s -- "$tmp" "$dst"; then
            info "Sin cambios de contenido: $dst"
            return 0
        fi
        if [[ -d "$dst" && ! -L "$dst" ]]; then
            die "el destino es un directorio: $dst"
        fi
        backup_path "$dst" "home/.config/mango/keyboard.conf"
    fi
    run mkdir -p "$(dirname "$dst")"
    run install -m644 "$tmp" "$dst"
    info "Configuración XKB instalada: $dst"
}

ensure_mango_keyboard_source() {
    local config="$HOME/.config/mango/config.conf"

    if [[ ! -f "$config" ]]; then
        if [[ "$DRY_RUN" == 1 ]]; then
            printf '  [simulación] comprobaría source=~/.config/mango/keyboard.conf en %s\n' "$config"
            return 0
        fi
        die "falta la configuración instalada: $config"
    fi
    if grep -Eq '^[[:space:]]*source[[:space:]]*=[[:space:]]*~/.config/mango/keyboard\.conf[[:space:]]*$' "$config"; then
        return 0
    fi

    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] añadiría source=~/.config/mango/keyboard.conf a %s\n' "$config"
        return 0
    fi
    if [[ -L "$config" ]]; then
        die "no se puede añadir la fuente de teclado a un symlink: $config"
    fi

    # Las configuraciones conservadas también deben usar el archivo generado;
    # el respaldo permite revertir esta única adición.
    backup_path "$config" "home/.config/mango/config.conf"
    printf '\n# Distribución XKB detectada al instalar lycs-shell.\nsource=~/.config/mango/keyboard.conf\n' \
        >> "$config" || die "no se pudo actualizar $config"
    info "Añadida la fuente keyboard.conf a: $config"
}

install_session() {
    (( CONFIG_ONLY == 0 )) || return 0
    local src="$REPO_DIR/config/mango/mango.desktop"
    local dst=/usr/share/wayland-sessions/mango.desktop
    if [[ -f "$dst" ]] && grep -Eq '^Exec=(.*/)?mango([[:space:]]|$)' "$dst"; then
        info "Conservo la entrada de sesión Mango existente: $dst"
        return 0
    fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        [[ ! -d "$dst" || -L "$dst" ]] || die "el destino de sesión es un directorio: $dst"
        backup_path "$dst" "system/${dst#/}"
    fi
    as_root mkdir -p "$(dirname "$dst")"
    as_root install -m644 "$src" "$dst"
    if [[ "$DRY_RUN" == 1 ]]; then
        info "Simulación: registraría la sesión Mango en $dst"
    else
        info "Sesión Mango registrada en $dst"
    fi
}

install_sddm_theme() {
    (( SDDM_THEME == 1 && CONFIG_ONLY == 0 )) || return 0
    info "Instalando el tema SDDM Obsidian local"
    DRY_RUN="$DRY_RUN" FORCE_CONFIG="$FORCE_CONFIG" \
        SDDM_SERVICE_MANAGED_BY_INSTALLER=1 \
        bash "$REPO_DIR/scripts/install-sddm-theme.sh"
}

enable_unit() {
    local unit=$1 state
    # systemctl enable rechaza alias y unidades linked. Ya están disponibles
    # mediante systemd, así que no necesitan otra operación de habilitación.
    state=$(systemctl is-enabled "$unit" 2>/dev/null || true)
    case "$state" in
        alias|linked|linked-runtime)
            info "Unidad $unit está $state; se omite systemctl enable"
            return 0
            ;;
    esac
    as_root systemctl enable "$unit"
}

enable_system_services() {
    (( CONFIG_ONLY == 0 )) || return 0
    if [[ "$DRY_RUN" == 1 ]]; then
        as_root systemctl enable dbus.service seatd.service NetworkManager.service
        as_root systemctl enable --now bluetooth.service
        return 0
    fi
    [[ -d /run/systemd/system ]] || {
        info "systemd no está activo; no se habilitan servicios ahora"
        return 0
    }
    local unit
    for unit in dbus.service seatd.service bluetooth.service; do
        if systemctl cat "$unit" >/dev/null 2>&1; then
            enable_unit "$unit"
            # El botón necesita el daemon de BlueZ disponible de inmediato;
            # enable_unit conserva el tratamiento de alias y unidades enlazadas.
            if [[ $unit == bluetooth.service ]]; then
                as_root systemctl start bluetooth.service
            fi
        else
            info "Unidad no disponible; se omite: $unit"
        fi
    done
    if systemctl is-active --quiet iwd.service \
        || systemctl is-active --quiet systemd-networkd.service; then
        info "Red ya gestionada por iwd/systemd-networkd; no se cambia"
    else
        as_root systemctl enable --now NetworkManager.service
    fi
}

activate_sddm_service() {
    (( SDDM_THEME == 1 && CONFIG_ONLY == 0 )) || return 0
    if [[ "$DRY_RUN" == 1 ]]; then
        as_root systemctl enable --now sddm.service
        return 0
    fi
    [[ -d /run/systemd/system ]] || {
        info "systemd no está activo; no se puede activar sddm.service"
        return 0
    }
    if ! systemctl cat sddm.service >/dev/null 2>&1; then
        die "no se encontró sddm.service; instala SDDM o usa --no-sddm-theme"
    fi
    info "Activando sddm.service al finalizar la instalación"
    as_root systemctl enable --now sddm.service
    info "sddm.service habilitado e iniciado"
}

validate_configs() {
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '  [simulación] validación nativa de Mango, JSONC y Fish\n'
        return 0
    fi

    local config="$HOME/.config/mango/config.conf"
    local keyboard="$HOME/.config/mango/keyboard.conf"
    local jsonc="$HOME/.config/mangobar/config.jsonc"
    local script file
    [[ -f "$config" ]] || die "falta la configuración instalada: $config"
    [[ -f "$keyboard" ]] || die "falta la configuración XKB generada: $keyboard"
    [[ -f "$jsonc" ]] || die "falta la configuración instalada: $jsonc"
    grep -Eq '^xkb_rules_layout=[a-zA-Z0-9_,+.-]+$' "$keyboard" \
        || die "distribución XKB inválida en $keyboard"

    # Este parseo reconoce comentarios y comas finales sin borrar texto dentro
    # de cadenas (por ejemplo, URLs o // dentro de un SSID).
    validate_jsonc_file "$jsonc"
    info "Mangobar config.jsonc pasó la validación JSONC"

    if command -v mango >/dev/null 2>&1; then
        # -p sólo analiza la configuración y sus source; no inicia Wayland ni
        # ejecuta exec_once. Debe fallar la instalación antes de tocar sesión,
        # SDDM o servicios si Mango encuentra errores o atajos conflictivos.
        if ! mango -c "$config" -p; then
            die "Mango rechazó $config; revisa el error y los respaldos"
        fi
        info "Mango aceptó config.conf y sus archivos source"
    elif (( CONFIG_ONLY == 0 )); then
        die "falta mango para validar la configuración"
    else
        warn "mango no está instalado; se omite su validación nativa en --config-only"
    fi

    # También revisa las copias instaladas, incluidas las que el usuario
    # conservó en lugar de reemplazar con --force-config.
    for script in "$HOME"/.config/mango/scripts/*.sh; do
        [[ -f "$script" ]] || continue
        bash -n "$script" || die "sintaxis Bash incorrecta: $script"
    done

    if command -v fish >/dev/null 2>&1; then
        if ! fish -n "$HOME/.config/fish/config.fish"; then
            die "Fish rechazó ~/.config/fish/config.fish"
        fi
        for file in "$HOME"/.config/fish/functions/*.fish; do
            [[ -f "$file" ]] || continue
            if ! fish -n "$file"; then
                die "Fish rechazó $file"
            fi
        done
        info "Fish aceptó la sintaxis de los archivos instalados"
    elif (( CONFIG_ONLY == 0 )); then
        die "falta fish para validar la configuración"
    else
        warn "fish no está instalado; se omite su validación en --config-only"
    fi
}

install_base_packages
install_aur_packages
build_mangobar
verify_commands
install_user_configs
install_keyboard_config
ensure_mango_keyboard_source
# No registrar sesión, instalar SDDM ni habilitar servicios antes de esta
# comprobación: un error deja los respaldos disponible sin cambiar el arranque.
validate_configs
install_session
install_sddm_theme
enable_system_services
activate_sddm_service

if [[ "$DRY_RUN" == 1 ]]; then
    info "Simulación completada; no se modificó ningún archivo"
elif [[ "$CONFIG_ONLY" == 1 ]]; then
    info "Configuración de usuario instalada; no se tocaron paquetes ni servicios"
else
    info "Instalación completada; falta validar la sesión real en Arch"
fi
if (( BACKUP_COUNT > 0 )) && [[ "$DRY_RUN" != 1 ]]; then
    info "Respaldo principal: $BACKUP_DIR (MANIFEST.txt incluido)"
fi
cat <<'EOF'

Próximos pasos:
  1. Elige un fondo en ~/Pictures/wallpaper.png|jpg o exporta MANGO_WALLPAPER.
  2. Dentro de Mango, ejecuta wlr-randr para conocer tus salidas.
  3. Activa audio con:
       systemctl --user enable --now pipewire pipewire-pulse wireplumber
  4. Selecciona Mango en el gestor de sesiones. Con el tema SDDM, sddm.service
     se habilita e inicia al finalizar una instalación completa.
  5. Comprueba la configuración y el IPC dentro de Mango con:
       mango -c ~/.config/mango/config.conf -p
       mmsg get layouts
  6. Si instalaste el tema, prueba su QML con:
       sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/obsidian-mango
     Esta prueba no valida la selección del tema por el daemon SDDM.

Consulta README.md para atajos, recuperación y los límites de esta validación.
EOF
