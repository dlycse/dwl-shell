#!/bin/sh
# Instalador autocontenido de dwl-shell para Arch Linux (systemd).
set -eu

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DRY_RUN=0
NO_DEPS=0
SKIP_DWL_BUILD=0
NO_SESSION=0

DWL_DIR=${DWL_DIR:-$HOME/dwl}
DWL_COMMIT=01db8aea354fe38dea5d4db82285d7dd51b99385
IPC_SHA=9d553e3956cd35960ec31d1375fc256ab7bee605d1912d491716c9830a783ca6
IPC_XML_SHA=b5a8c6cd3a532dbf60fbdee8598cccd3ee3e7caa544fff3fb9cca9b9276d5295

PACKAGES="base-devel git pkgconf wlroots0.20 libinput wayland wayland-protocols libxkbcommon seatd xorg-xwayland mesa libdrm pango cairo pixman fcft tllist patch perl tar waybar fuzzel mako swaybg swaylock pipewire wireplumber pipewire-pulse upower gsimplecal networkmanager libnotify ttf-jetbrains-mono-nerd procps-ng foot dbus"
BINARIES="make gcc cc pkg-config patch perl awk grep sha256sum git tar install systemctl waybar fuzzel mako swaybg swaylock wpctl gsimplecal nmcli notify-send pgrep pkill pipewire wireplumber pipewire-pulse stat foot dbus-run-session"

usage() {
    cat <<EOF
Uso: ./install.sh [opciones]

Instala las dependencias, compila dwl con el parche IPC, respalda y copia las
configuraciones en ~/.config, instala la sesión Wayland y habilita D-Bus y
NetworkManager.

Opciones:
  --dry-run           Muestra qué haría sin modificar nada (no compila dwl)
  --no-deps           No instala paquetes (comprueba que los binarios existan)
  --skip-dwl-build    No recompila; exige dwl y el marcador IPC verificado
  --no-session        No instala ni registra la sesión Wayland
  -h, --help          Muestra esta ayuda
EOF
}

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }
info() { printf '==> %s\n' "$1"; }
absolute_file() {
    case $1 in
        /*) printf '%s\n' "$1" ;;
        *) (CDPATH= cd -- "$(dirname -- "$1")" && printf '%s/%s\n' "$PWD" "${1##*/}") ;;
    esac
}

run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '  [simulación]'
        printf ' %s' "$@"
        printf '\n'
    else
        "$@"
    fi
}

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        run "$@"
    else
        run sudo "$@"
    fi
}

verify_installed_ipc() {
    MARKER=/usr/local/share/dwl/ipc
    [ -x /usr/local/bin/dwl ] || die "no se encontró /usr/local/bin/dwl"
    [ -s "$MARKER" ] || die "no se detectó un marcador IPC verificado en $MARKER"
    grep -Fqx "commit=$DWL_COMMIT" "$MARKER" \
        || die "el dwl instalado no corresponde al commit IPC fijado"
    grep -Fqx "patch-sha256=$IPC_SHA" "$MARKER" \
        || die "el marcador IPC no corresponde al parche fijado"
    grep -Fqx "xml-sha256=$IPC_XML_SHA" "$MARKER" \
        || die "el marcador IPC no corresponde al XML fijado"
    BINARY_SHA=$(sha256sum /usr/local/bin/dwl | awk '{print $1}') \
        || die "no se pudo calcular el hash de /usr/local/bin/dwl"
    grep -Fqx "dwl-sha256=$BINARY_SHA" "$MARKER" \
        || die "el binario instalado no corresponde al build IPC verificado"
}

backup_file() {
    BACKUP_SRC=$1
    BACKUP_DST=$2
    [ -e "$BACKUP_SRC" ] || [ -L "$BACKUP_SRC" ] || return 0
    run mkdir -p "$(dirname "$BACKUP_DST")"
    run cp -a "$BACKUP_SRC" "$BACKUP_DST"
    manifest="$manifest$BACKUP_SRC
"
    backed_up=1
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run)           DRY_RUN=1 ;;
        --no-deps)           NO_DEPS=1 ;;
        --skip-dwl-build)    SKIP_DWL_BUILD=1 ;;
        --no-session)        NO_SESSION=1 ;;
        -h|--help)           usage; exit 0 ;;
        *)                   usage >&2; die "opción desconocida: $1" ;;
    esac
    shift
done

# --- Comprobaciones previas ---
if [ "$DRY_RUN" -eq 0 ]; then
    [ "$(id -u)" -ne 0 ] \
        || die "ejecuta ./install.sh como usuario normal; el script usa sudo internamente"
fi
[ -f /etc/os-release ] || die "no se encontró /etc/os-release"
# shellcheck disable=SC1091
. /etc/os-release
[ "${ID:-}" = "arch" ] || die "esta versión soporta solo Arch Linux (ID=arch); detectado: ${ID:-desconocido}"
command -v pacman >/dev/null 2>&1 || die "no se encontró pacman"
if [ "$(id -u)" -ne 0 ] && [ "$DRY_RUN" -eq 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "se necesita sudo para instalar en /usr/local"
fi

if [ "$NO_DEPS" -eq 0 ]; then
    missing=""
    for pkg in $PACKAGES; do
        pacman -Q "$pkg" >/dev/null 2>&1 || missing="$missing $pkg"
    done
    if [ -n "$missing" ]; then
        info "Instalando dependencias:$missing"
        # Los nombres proceden de la lista fija de arriba.
        # shellcheck disable=SC2086
        as_root pacman -S --needed $missing
    else
        info "Todas las dependencias ya están instaladas"
    fi
fi

for bin in $BINARIES; do
    command -v "$bin" >/dev/null 2>&1 \
        || die "falta el binario '$bin' (ejecuta ./install.sh sin --no-deps)"
done

# --- Copia de seguridad ANTES de tocar nada ---
BACKUP_DIR=$HOME/.config/dwl-shell-backup-$(date +%Y%m%d-%H%M%S)-$$
backed_up=0
manifest=

for rel in \
    waybar/config.jsonc waybar/style.css waybar/config waybar/config.json \
    fuzzel/fuzzel.ini mako/config swaylock/config \
    dwl-shell/autostart.sh dwl-shell/network-menu.sh dwl-shell/config.h
do
    backup_file "$HOME/.config/$rel" "$BACKUP_DIR/$rel"
done
if [ "$NO_SESSION" -eq 0 ]; then
    for rel in dwl-shell/dwl-session.sh dwl-shell/dwl.desktop; do
        backup_file "$HOME/.config/$rel" "$BACKUP_DIR/$rel"
    done
fi

# El build y las copias instaladas deben usar la misma configuración. Si ya
# existe una configuración editable, se conserva y se copia esa, no la de
# referencia del repositorio.
if [ -n "${DWL_CONFIG:-}" ]; then
    CONFIG_SOURCE=$DWL_CONFIG
elif [ -f "$DWL_DIR/config.h" ]; then
    CONFIG_SOURCE=$DWL_DIR/config.h
else
    CONFIG_SOURCE=$REPO_DIR/config/dwl-shell/config.h
fi
[ -f "$CONFIG_SOURCE" ] || die "no existe la configuración de instalación: $CONFIG_SOURCE"
CONFIG_SOURCE=$(absolute_file "$CONFIG_SOURCE") \
    || die "no se pudo resolver la ruta de la configuración de instalación"

if [ "$SKIP_DWL_BUILD" -eq 0 ]; then
    backup_file "$DWL_DIR/config.h" "$BACKUP_DIR/dwl/config.h"
    backup_file /usr/local/bin/dwl "$BACKUP_DIR/system/dwl"
    backup_file /usr/local/share/man/man1/dwl.1 "$BACKUP_DIR/system/dwl.1"
    backup_file /usr/local/share/dwl/ipc "$BACKUP_DIR/system/ipc"
fi
if [ "$NO_SESSION" -eq 0 ]; then
    backup_file /usr/local/bin/dwl-session "$BACKUP_DIR/system/dwl-session"
    backup_file /usr/share/wayland-sessions/dwl.desktop "$BACKUP_DIR/system/dwl.desktop-usr-share"
    backup_file /usr/local/share/wayland-sessions/dwl.desktop "$BACKUP_DIR/system/dwl.desktop-usr-local-share"
fi

if [ "$backed_up" -eq 0 ]; then
    info "No había configuraciones previas que respaldar"
else
    if [ "$DRY_RUN" -eq 1 ]; then
        info "Simulación: respaldo en: $BACKUP_DIR"
    else
        info "Copia de seguridad en: $BACKUP_DIR"
        printf '%s' "$manifest" > "$BACKUP_DIR/MANIFEST.txt"
    fi
fi

# --- Compilar dwl con IPC ---
if [ "$DRY_RUN" -eq 1 ]; then
    info "Simulación: se compilaría dwl con el parche IPC en una copia temporal"
    if [ "$SKIP_DWL_BUILD" -eq 0 ]; then
        run "$REPO_DIR/scripts/build-dwl-ipc.sh"
    fi
elif [ "$SKIP_DWL_BUILD" -eq 0 ]; then
    info "Compilando dwl con el parche IPC..."
    # install.sh siempre instala en el sistema real; DESTDIR es solo una
    # utilidad del script de compilación para embalaje/pruebas aisladas.
    DWL_DIR="$DWL_DIR" DWL_CONFIG="$CONFIG_SOURCE" PREFIX=/usr/local DESTDIR= "$REPO_DIR/scripts/build-dwl-ipc.sh"
fi
if [ "$DRY_RUN" -eq 0 ]; then
    verify_installed_ipc
fi

# Conservar una copia editable del config que se usó en la compilación. Si el
# usuario ya tiene $DWL_DIR/config.h, no se toca; el build lo usa directamente.
if [ ! -e "$DWL_DIR/config.h" ] && [ ! -L "$DWL_DIR/config.h" ]; then
    run mkdir -p "$DWL_DIR"
    run install -m644 "$CONFIG_SOURCE" "$DWL_DIR/config.h"
fi

# Evitar que un config antiguo de Waybar (sin extensión) oculte config.jsonc.
for legacy in "$HOME/.config/waybar/config" "$HOME/.config/waybar/config.json"; do
    if [ -e "$legacy" ] || [ -L "$legacy" ]; then
        run rm -f -- "$legacy"
    fi
done

# --- Copia de las nuevas configuraciones ---
install_file() {
    INSTALL_SRC=$REPO_DIR/config/$1
    INSTALL_DST=$HOME/.config/$2
    [ -f "$INSTALL_SRC" ] || die "falta el archivo del repositorio: $INSTALL_SRC"
    run mkdir -p "$(dirname "$INSTALL_DST")"
    run install -m644 "$INSTALL_SRC" "$INSTALL_DST"
}
install_script() {
    INSTALL_SRC=$REPO_DIR/config/$1
    INSTALL_DST=$HOME/.config/$2
    [ -f "$INSTALL_SRC" ] || die "falta el archivo del repositorio: $INSTALL_SRC"
    run mkdir -p "$(dirname "$INSTALL_DST")"
    run install -m755 "$INSTALL_SRC" "$INSTALL_DST"
}

install_config() {
    INSTALL_DST=$HOME/.config/dwl-shell/config.h
    # DWL_CONFIG puede apuntar ya a esta copia; no hacer install sobre sí mismo.
    [ "$CONFIG_SOURCE" = "$INSTALL_DST" ] && return 0
    run mkdir -p "$(dirname "$INSTALL_DST")"
    run install -m644 "$CONFIG_SOURCE" "$INSTALL_DST"
}

install_file waybar/config.jsonc       waybar/config.jsonc
install_file waybar/style.css          waybar/style.css
install_file fuzzel/fuzzel.ini         fuzzel/fuzzel.ini
install_file mako/config               mako/config
install_file swaylock/config           swaylock/config
install_script dwl-shell/autostart.sh    dwl-shell/autostart.sh
install_script dwl-shell/network-menu.sh dwl-shell/network-menu.sh
install_config
if [ "$NO_SESSION" -eq 0 ]; then
    install_file dwl-shell/dwl-session.sh  dwl-shell/dwl-session.sh
    install_file dwl-shell/dwl.desktop     dwl-shell/dwl.desktop
fi

# --- Sesión Wayland ---
if [ "$NO_SESSION" -eq 0 ]; then
    as_root install -m755 "$REPO_DIR/config/dwl-shell/dwl-session.sh" /usr/local/bin/dwl-session
    # Un solo desktop canónico: make install y dwl-instalador usan /usr/local/share.
    # La copia en /usr/share se retira después de respaldarla para evitar dos
    # entradas "dwl" con distinto contenido en los gestores de sesión.
    as_root mkdir -p /usr/local/share/wayland-sessions
    as_root install -m644 "$REPO_DIR/config/dwl-shell/dwl.desktop" /usr/local/share/wayland-sessions/dwl.desktop
    if [ -e /usr/share/wayland-sessions/dwl.desktop ] || [ -L /usr/share/wayland-sessions/dwl.desktop ]; then
        as_root rm -f /usr/share/wayland-sessions/dwl.desktop
    fi
    if [ "$DRY_RUN" -eq 0 ]; then
        info "Sesión 'dwl' registrada en /usr/local/share/wayland-sessions/dwl.desktop"
    fi
fi

# NetworkManager y el bus de sistema son requisitos de WiFi y notificaciones.
# En un sistema ya arrancado con systemd también los arranca; en chroot solo
# deja los enlaces de habilitación para el próximo arranque.
if [ -d /run/systemd/system ]; then
    info "Habilitando y arrancando dbus y NetworkManager..."
    as_root systemctl enable --now dbus.service NetworkManager.service \
        || die "no se pudieron habilitar y arrancar dbus y NetworkManager"
else
    info "Habilitando dbus y NetworkManager para el próximo arranque..."
    as_root systemctl enable dbus.service NetworkManager.service \
        || die "no se pudieron habilitar dbus y NetworkManager"
fi

info "Listo. Próximos pasos:"
printf '  1. Elige tu fondo en ~/Pictures/wallpaper.jpg (o DWL_SHELL_WALLPAPER).\n'
printf '  2. Comprueba los servicios con: systemctl is-active dbus NetworkManager\n'
printf '  3. Si quieres otro layout de teclado, exporta XKB_DEFAULT_LAYOUT (p. ej. latam).\n'
printf '  4. Reinicia la sesión y elige "dwl" en tu gestor de inicio de sesión.\n'
printf '     Clic en el reloj: calendario · rueda sobre volumen: ±5%% · clic en el icono WiFi: elegir red.\n'
