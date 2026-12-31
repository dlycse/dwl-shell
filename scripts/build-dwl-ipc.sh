#!/bin/sh
# Compila dwl con el parche IPC fijado en una copia temporal.
# El origen, el parche y el XML se verifican antes de instalar nada.
set -eu

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DWL_DIR=${DWL_DIR:-$HOME/dwl}
DWL_COMMIT=01db8aea354fe38dea5d4db82285d7dd51b99385
DWL_REPO_URL=${DWL_REPO_URL:-https://github.com/djpohly/dwl.git}
DWL_FETCH_URL=${DWL_FETCH_URL:-$DWL_REPO_URL}
IPC_PATCH=${DWL_IPC_PATCH:-$REPO_DIR/patches/dwl-ipc.patch}
SOURCE_MANIFEST=$REPO_DIR/patches/dwl-source.sha256
IPC_SHA=9d553e3956cd35960ec31d1375fc256ab7bee605d1912d491716c9830a783ca6
IPC_XML_SHA=b5a8c6cd3a532dbf60fbdee8598cccd3ee3e7caa544fff3fb9cca9b9276d5295
PREFIX=${PREFIX:-/usr/local}
DESTDIR=${DESTDIR:-}
CC_BIN=${CC:-cc}

BUILD_DIR=
ARCHIVE=
CLONE_TMP=
cleanup() {
    [ -z "$BUILD_DIR" ] || rm -rf -- "$BUILD_DIR"
    [ -z "$ARCHIVE" ] || rm -f -- "$ARCHIVE"
    [ -z "$CLONE_TMP" ] || rm -rf -- "$CLONE_TMP"
}
trap cleanup EXIT

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }
info() { printf '==> %s\n' "$1"; }
as_root() {
    if [ "$(id -u)" -eq 0 ] || [ -n "$DESTDIR" ]; then "$@"; else sudo "$@"; fi
}
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "falta '$1' para compilar dwl"; }
absolute_file() {
    case $1 in
        /*) printf '%s\n' "$1" ;;
        *) (CDPATH= cd -- "$(dirname -- "$1")" && printf '%s/%s\n' "$PWD" "${1##*/}") ;;
    esac
}

for cmd in git make "$CC_BIN" pkg-config patch perl awk sed sha256sum tar install mktemp find cp mv rm mkdir dirname; do
    need_cmd "$cmd"
done
if [ "$(id -u)" -ne 0 ] && [ -z "$DESTDIR" ]; then
    need_cmd sudo
fi
[ -f "$IPC_PATCH" ] || die "no existe el parche IPC: $IPC_PATCH"
[ -f "$SOURCE_MANIFEST" ] || die "no existe el manifiesto del commit: $SOURCE_MANIFEST"
[ -f "$REPO_DIR/scripts/dwl-ipc-fixups.pl" ] || die "falta scripts/dwl-ipc-fixups.pl"
IPC_PATCH=$(absolute_file "$IPC_PATCH") || die "no se pudo resolver la ruta del parche IPC"
printf '%s  %s\n' "$IPC_SHA" "$IPC_PATCH" | sha256sum -c - >/dev/null 2>&1 \
    || die "el sha256 del parche IPC no coincide; se aborta"

if ! pkg-config --exists wlroots-0.20 2>/dev/null; then
    die "pkg-config no encuentra wlroots-0.20; instala el paquete 'wlroots0.20' de Arch"
fi
WLR_VERSION=$(pkg-config --modversion wlroots-0.20)
case "$WLR_VERSION" in
    0.20.*) ;;
    *) die "se necesita wlroots 0.20.x; detectado $WLR_VERSION" ;;
esac
for pkg in wayland-server xkbcommon libinput wayland-protocols; do
    pkg-config --exists "$pkg" 2>/dev/null \
        || die "falta la dependencia pkg-config '$pkg'"
done
WAYLAND_SCANNER_BIN=$(pkg-config --variable=wayland_scanner wayland-scanner 2>/dev/null || true)
[ -n "$WAYLAND_SCANNER_BIN" ] && command -v "$WAYLAND_SCANNER_BIN" >/dev/null 2>&1 \
    || die "no se encontró wayland-scanner mediante pkg-config"
WAYLAND_PROTOCOLS_DIR=$(pkg-config --variable=pkgdatadir wayland-protocols 2>/dev/null || true)
[ -d "$WAYLAND_PROTOCOLS_DIR" ] \
    || die "no se encontró el directorio de wayland-protocols"

ensure_commit() {
    if git -C "$DWL_DIR" cat-file -e "$DWL_COMMIT^{commit}" 2>/dev/null; then
        return 0
    fi
    info "El commit fijado no está en la copia local; se obtiene de $DWL_FETCH_URL"
    # El servidor puede no anunciar un commit huérfano. Se intenta por SHA y,
    # como respaldo, se trae main y se comprueba de nuevo el objeto exacto.
    if ! git -C "$DWL_DIR" fetch --quiet "$DWL_FETCH_URL" "$DWL_COMMIT"; then
        git -C "$DWL_DIR" fetch --quiet "$DWL_FETCH_URL" main \
            || die "no se pudo obtener dwl $DWL_COMMIT"
    fi
    git -C "$DWL_DIR" cat-file -e "$DWL_COMMIT^{commit}" 2>/dev/null \
        || die "el servidor no proporcionó el commit fijado $DWL_COMMIT"
}

clone_source() {
    DWL_PARENT=$(dirname "$DWL_DIR")
    mkdir -p "$DWL_PARENT"
    CLONE_TMP=$(mktemp -d "$DWL_PARENT/.dwl-shell-clone.XXXXXX")
    info "Clonando dwl desde $DWL_REPO_URL"
    git clone --quiet "$DWL_REPO_URL" "$CLONE_TMP/dwl" \
        || die "no se pudo clonar dwl; revisa la red o usa DWL_DIR con una copia local"
    if [ -d "$DWL_DIR" ]; then
        # Se admite una carpeta que solo contiene config.h (por ejemplo, una
        # instalación anterior). No se sobrescribe ese archivo ni otros datos.
        if find "$DWL_DIR" -mindepth 1 -maxdepth 1 ! -name config.h -print -quit | grep -q .; then
            die "DWL_DIR existe pero no es una copia de dwl: $DWL_DIR"
        fi
        cp -a "$CLONE_TMP/dwl/." "$DWL_DIR/"
    else
        mv "$CLONE_TMP/dwl" "$DWL_DIR"
    fi
    rm -rf -- "$CLONE_TMP"
    CLONE_TMP=
    ensure_commit
}

if [ -e "$DWL_DIR" ] && [ ! -d "$DWL_DIR" ]; then
    die "DWL_DIR no es un directorio: $DWL_DIR"
fi
if [ ! -e "$DWL_DIR/dwl.c" ] && [ ! -e "$DWL_DIR/.git" ]; then
    clone_source
fi
[ -d "$DWL_DIR" ] || die "DWL_DIR no es un directorio: $DWL_DIR"

# Los hashes cubren todos los archivos del commit, no solo dwl.c. Una copia
# local sin .git se acepta únicamente si coincide con ese manifiesto.
verify_source_tree() {
    VERIFY_DIR=$1
    (CDPATH= cd -- "$VERIFY_DIR" && sha256sum -c "$SOURCE_MANIFEST" >/dev/null) \
        || die "$VERIFY_DIR no coincide con el árbol del commit fijado"
}

BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/dwl-shell-build.XXXXXX")
BUILD_DIR=$(CDPATH= cd -- "$BUILD_DIR" && pwd) || die "no se pudo resolver el directorio temporal"
if [ -e "$DWL_DIR/.git" ]; then
    ensure_commit
    ARCHIVE=$BUILD_DIR.source.tar
    git -C "$DWL_DIR" archive --format=tar --output="$ARCHIVE" "$DWL_COMMIT" \
        || die "no se pudo exportar el commit fijado"
    tar -xf "$ARCHIVE" -C "$BUILD_DIR"
    rm -f -- "$ARCHIVE"
    ARCHIVE=
else
    verify_source_tree "$DWL_DIR"
    cp -a "$DWL_DIR/." "$BUILD_DIR/"
fi
verify_source_tree "$BUILD_DIR"

# La configuración se copia al árbol temporal, nunca se pisa en ~/dwl.
if [ -n "${DWL_CONFIG:-}" ]; then
    CONFIG_SOURCE=$DWL_CONFIG
    [ -f "$CONFIG_SOURCE" ] || die "no existe DWL_CONFIG: $CONFIG_SOURCE"
elif [ -f "$DWL_DIR/config.h" ]; then
    CONFIG_SOURCE=$DWL_DIR/config.h
else
    CONFIG_SOURCE=$REPO_DIR/config/dwl-shell/config.h
fi
[ -f "$CONFIG_SOURCE" ] || die "no existe la configuración: $CONFIG_SOURCE"
CONFIG_SOURCE=$(absolute_file "$CONFIG_SOURCE") || die "no se pudo resolver la ruta de la configuración"
cd "$BUILD_DIR" || die "no se pudo entrar en el árbol temporal"
cp "$CONFIG_SOURCE" config.h

# -F0 es deliberado: no permite que patch inserte el bloque IPC con fuzz en
# otra función. El commit fijado produce exactamente dos hunks rechazados en
# dwl.c; dwl-ipc-fixups.pl los reconstruye y valida su contenido.
PATCH_LOG=$BUILD_DIR/.dwl-ipc-patch.log
set +e
patch -p1 -N -F0 --no-backup-if-mismatch < "$IPC_PATCH" >"$PATCH_LOG" 2>&1
PATCH_RC=$?
set -e
[ "$PATCH_RC" -eq 1 ] || {
    cat "$PATCH_LOG" >&2
    die "el parche IPC no produjo los dos rechazos previstos"
}
REJ_COUNT=$(find . -name '*.rej' -print | wc -l)
[ "$REJ_COUNT" -eq 1 ] && [ -f dwl.c.rej ] || {
    cat "$PATCH_LOG" >&2
    die "el parche IPC tiene rechazos inesperados"
}
perl "$REPO_DIR/scripts/dwl-ipc-fixups.pl" "$BUILD_DIR" \
    || { cat "$PATCH_LOG" >&2; die "los fixups IPC no son compatibles con este commit"; }
rm -f dwl.c.rej
if find . -name '*.rej' -print | grep -q .; then
    cat "$PATCH_LOG" >&2
    die "quedaron rechazos al aplicar el parche IPC"
fi

grep -q 'dwl_ipc_manager_bind' dwl.c || die "el parche IPC no modificó dwl.c"
[ -f protocols/dwl-ipc-unstable-v2.xml ] || die "el parche IPC no creó el protocolo"
grep -q 'dwl-ipc-unstable-v2-protocol.c' Makefile || die "el Makefile no incluye el protocolo IPC"
printf '%s  %s\n' "$IPC_XML_SHA" protocols/dwl-ipc-unstable-v2.xml | sha256sum -c - >/dev/null 2>&1 \
    || die "el XML IPC no conserva el contenido exacto del parche"
[ "$(grep -c '<event name="focused_geometry"' protocols/dwl-ipc-unstable-v2.xml || true)" -eq 1 ] \
    || die "falta focused_geometry en el XML IPC"
[ "$(grep -c 'zdwl_ipc_output_v2_send_focused_geometry' dwl.c || true)" -eq 1 ] \
    || die "falta el envío de focused_geometry en dwl.c"
[ "$(grep -c 'ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION' dwl.c || true)" -eq 1 ] \
    || die "falta el guard específico de focused_geometry en dwl.c"
[ "$(grep -cF 'focusclient(focustop(monitor), 1);' dwl.c || true)" -eq 0 ] \
    || die "quedó una llamada focusclient() con la firma antigua"
[ "$(grep -cF 'focusclient(focustop(monitor), NULL, 1);' dwl.c || true)" -eq 2 ] \
    || die "no se actualizaron las dos llamadas IPC de focusclient()"
[ "$(grep -cF 'wl_global_create(dpy, &zdwl_ipc_manager_v2_interface, 2, NULL, dwl_ipc_manager_bind);' dwl.c || true)" -eq 1 ] \
    || die "no quedó exactamente un global IPC"

make clean >/dev/null 2>&1 || true
if ! make CC="$CC_BIN"; then
    die "dwl con IPC no compiló; revisa wlroots 0.20 y las dependencias"
fi
[ -f dwl-ipc-unstable-v2-protocol.h ] && [ -f dwl-ipc-unstable-v2-protocol.c ] \
    || die "wayland-scanner no generó los archivos IPC v2"
awk '$1 == "#define" && $2 == "ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION" {
    if ($3 == "2") found = 1
} END { exit !found }' dwl-ipc-unstable-v2-protocol.h \
    || die "la cabecera IPC no define focused_geometry con versión 2"

# Solo se instalan binario y manual. install.sh gestiona la sesión y dwl.desktop,
# para que una recompilación no pise la configuración de inicio.
as_root mkdir -p "$DESTDIR$PREFIX/bin" "$DESTDIR$PREFIX/share/man/man1"
as_root install -m755 dwl "$DESTDIR$PREFIX/bin/dwl"
as_root install -m644 dwl.1 "$DESTDIR$PREFIX/share/man/man1/dwl.1"
MARKER_DIR=$DESTDIR$PREFIX/share/dwl
MARKER_FILE=$BUILD_DIR/ipc.marker
DWL_BIN_SHA=$(sha256sum dwl | awk '{print $1}')
printf 'commit=%s\npatch-sha256=%s\nxml-sha256=%s\ndwl-sha256=%s\n' \
    "$DWL_COMMIT" "$IPC_SHA" "$IPC_XML_SHA" "$DWL_BIN_SHA" > "$MARKER_FILE"
as_root mkdir -p "$MARKER_DIR"
as_root install -m644 "$MARKER_FILE" "$MARKER_DIR/ipc"
[ -x "$DESTDIR$PREFIX/bin/dwl" ] || die "no se instaló el binario dwl"
[ -s "$MARKER_DIR/ipc" ] || die "no se creó el marcador IPC"
grep -q "^commit=$DWL_COMMIT$" "$MARKER_DIR/ipc" \
    || die "el marcador IPC no corresponde al commit fijado"
grep -q "^patch-sha256=$IPC_SHA$" "$MARKER_DIR/ipc" \
    || die "el marcador IPC no corresponde al parche fijado"
grep -q "^xml-sha256=$IPC_XML_SHA$" "$MARKER_DIR/ipc" \
    || die "el marcador IPC no corresponde al XML fijado"
grep -q "^dwl-sha256=$DWL_BIN_SHA$" "$MARKER_DIR/ipc" \
    || die "el marcador IPC no corresponde al binario compilado"
info "dwl instalado con IPC ($DWL_COMMIT) en $PREFIX"
