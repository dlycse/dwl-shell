#!/usr/bin/env bash
# Aplica una disposición extendida sin inventar salidas, modos ni coordenadas.
# wlr-randr no tiene una opción --right-of: se calculan posiciones --pos a
# partir de las geometrías reales leídas después de activar las salidas.
set -u

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a lycs-shell "Pantallas lycs-shell" "$1" >/dev/null 2>&1 || true
    fi
}

if ! command -v wlr-randr >/dev/null 2>&1; then
    notify "wlr-randr no está instalado; no se puede configurar las pantallas"
    exit 0
fi
if ! command -v awk >/dev/null 2>&1; then
    notify "awk no está disponible; no se puede leer la disposición de pantallas"
    exit 0
fi

# Convierte la salida legible de wlr-randr en registros TSV. Además del nombre,
# guarda el modo actual (o preferred si la salida está apagada), su posición,
# escala y transformación. Las salidas sin modos se omitirán.
parse_outputs() {
    awk '
        function emit(    mw, mh) {
            if (name == "") return
            mw = current_w
            if (mw <= 0) mw = preferred_w
            if (mw <= 0) mw = first_w
            mh = current_h
            if (mh <= 0) mh = preferred_h
            if (mh <= 0) mh = first_h
            if (mw <= 0 || mh <= 0) return
            printf "%s\t%d\t%d\t%d\t%d\t%d\t%.6f\t%s\t%d\t%d\t%d\t%d\n", \
                name, enabled, mw, mh, x, y, scale, transform, \
                have_pos, have_scale, have_transform, have_current
        }
        /^[^[:space:]]+[[:space:]]+"/ {
            emit()
            name = $1
            enabled = 0
            first_w = first_h = 0
            preferred_w = preferred_h = 0
            current_w = current_h = 0
            x = y = 0
            scale = 1
            transform = "normal"
            have_pos = have_scale = have_transform = have_current = 0
            in_modes = 0
            next
        }
        name == "" { next }
        /^[[:space:]]+Enabled:/ {
            enabled = ($2 == "yes" ? 1 : 0)
            next
        }
        /^[[:space:]]+Modes:/ {
            in_modes = 1
            next
        }
        /^[[:space:]]+Position:/ {
            in_modes = 0
            if (match($0, /-?[0-9]+,-?[0-9]+/)) {
                position = substr($0, RSTART, RLENGTH)
                split(position, xy, ",")
                x = xy[1] + 0; y = xy[2] + 0
                have_pos = 1
            }
            next
        }
        /^[[:space:]]+Transform:/ {
            in_modes = 0
            value = $0
            sub(/^[^:]*:[[:space:]]*/, "", value)
            sub(/[[:space:]]+$/, "", value)
            transform = value
            have_transform = 1
            next
        }
        /^[[:space:]]+Scale:/ {
            in_modes = 0
            value = $0
            sub(/^[^:]*:[[:space:]]*/, "", value)
            scale = value + 0
            have_scale = 1
            next
        }
        in_modes && match($0, /[0-9]+x[0-9]+/) {
            mode = substr($0, RSTART, RLENGTH)
            split(mode, dimensions, "x")
            if (first_w == 0) {
                first_w = dimensions[1] + 0
                first_h = dimensions[2] + 0
            }
            if (index($0, "current") > 0) {
                current_w = dimensions[1] + 0
                current_h = dimensions[2] + 0
                have_current = 1
            }
            if (index($0, "preferred") > 0 && preferred_w == 0) {
                preferred_w = dimensions[1] + 0
                preferred_h = dimensions[2] + 0
            }
            next
        }
        END { emit() }
    '
}

declare -a names=()
declare -A enabled=() mode_w=() mode_h=()
declare -A pos_x=() pos_y=() pos_scale=() pos_transform=()
declare -A have_pos=() have_scale=() have_transform=() have_current=()

load_randr() {
    local output=$1
    local name state mw mh x y scale transform hp hs ht hc
    names=()
    enabled=(); mode_w=(); mode_h=()
    pos_x=(); pos_y=(); pos_scale=(); pos_transform=()
    have_pos=(); have_scale=(); have_transform=(); have_current=()
    while IFS=$'\t' read -r name state mw mh x y scale transform hp hs ht hc; do
        [[ -n $name ]] || continue
        names+=("$name")
        enabled["$name"]=$state
        mode_w["$name"]=$mw
        mode_h["$name"]=$mh
        pos_x["$name"]=$x
        pos_y["$name"]=$y
        pos_scale["$name"]=$scale
        pos_transform["$name"]=$transform
        have_pos["$name"]=$hp
        have_scale["$name"]=$hs
        have_transform["$name"]=$ht
        have_current["$name"]=$hc
    done < <(printf '%s\n' "$output" | parse_outputs)
}

if ! randr_output=$(wlr-randr 2>/dev/null); then
    notify "No se pudo leer wlr-randr; revisa la sesión Wayland"
    exit 0
fi
load_randr "$randr_output"
if ((${#names[@]} == 0)); then
    notify "No se encontraron salidas con modos; no se cambió la disposición"
    exit 0
fi

# Con una sola salida sólo se reactiva si estaba apagada; no se toca su modo,
# escala, rotación ni posición.
if ((${#names[@]} == 1)); then
    only=${names[0]}
    if [[ ${enabled[$only]:-0} != 1 ]]; then
        if ! wlr-randr --dryrun --output "$only" --on >/dev/null 2>&1; then
            notify "wlr-randr rechazó reactivar $only; no se cambió la disposición"
            exit 0
        fi
        if ! wlr-randr --output "$only" --on >/dev/null 2>&1; then
            notify "No se pudo reactivar $only; revisa la sesión Wayland"
        fi
    fi
    exit 0
fi

outputs=("${names[@]}")

# Una salida apagada no muestra Position/Scale/Transform en wlr-randr. La
# activamos primero con sus opciones reales y luego leemos de nuevo el estado;
# así el cálculo posterior usa datos observados, no valores inventados.
disabled_args=()
activated_for_read=0
for name in "${outputs[@]}"; do
    if [[ ${enabled[$name]:-0} != 1 ]]; then
        disabled_args+=(--output "$name" --on)
    fi
done
if ((${#disabled_args[@]} > 0)); then
    if ! wlr-randr --dryrun "${disabled_args[@]}" >/dev/null 2>&1; then
        notify "wlr-randr rechazó activar las salidas; no se cambió la disposición"
        exit 0
    fi
    if ! wlr-randr "${disabled_args[@]}" >/dev/null 2>&1; then
        notify "No se pudieron activar todas las salidas; revisa la sesión Wayland"
        exit 0
    fi
    activated_for_read=1
    if ! randr_output=$(wlr-randr 2>/dev/null); then
        notify "No se pudo releer las salidas después de activarlas"
        exit 0
    fi
    load_randr "$randr_output"
fi

# No continuamos si alguna salida desapareció o sigue apagada: hacerlo podría
# dejar una configuración parcial o calcular con datos incompletos.
for name in "${outputs[@]}"; do
    if [[ -z ${mode_w[$name]:-} || ${enabled[$name]:-0} != 1 ]]; then
        notify "No se pudo leer el estado completo de $name; no se cambió la disposición"
        exit 0
    fi
done

# Mango IPC ofrece la geometría logical ya calculada por el compositor. Si no
# está disponible, se usa wlr-randr y se calcula el tamaño rotado/escalado.
# Después de activar salidas se omite IPC: su lista puede aún estar obsoleta y
# la lectura fresca de wlr-randr es la fuente más segura para esa transición.
declare -A ipc_x=() ipc_y=() ipc_width=() ipc_height=()
use_ipc=1
if ((${#disabled_args[@]} > 0)); then
    use_ipc=0
fi
ipc_tsv=
if ((use_ipc)) && command -v mmsg >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    ipc_json=$(mmsg get all-monitors 2>/dev/null || true)
    if [[ -n $ipc_json ]]; then
        if ipc_tsv=$(printf '%s\n' "$ipc_json" | jq -r '
            (if type == "array" then .[] else .monitors[]? end)
            | select(.name != null and .x != null and .y != null
                and .width != null and .height != null)
            | [.name, .x, .y, .width, .height]
            | @tsv' 2>/dev/null); then
            while IFS=$'\t' read -r name x y width height; do
                [[ -n $name ]] || continue
                ipc_x["$name"]=$x
                ipc_y["$name"]=$y
                ipc_width["$name"]=$width
                ipc_height["$name"]=$height
            done <<< "$ipc_tsv"
        fi
    fi
fi
# No mezclar geometrías IPC y wlr-randr: o IPC tiene todas las salidas o se
# utiliza exclusivamente la lectura wlr-randr para toda la disposición.
if ((use_ipc)); then
    for name in "${outputs[@]}"; do
        if [[ -z ${ipc_width[$name]:-} ]]; then
            use_ipc=0
            break
        fi
    done
fi

declare -A current_x=() current_y=() layout_w=() layout_h=()
logical_size() {
    awk -v value="$1" -v scale="$2" 'BEGIN {
        if (value <= 0 || scale <= 0) exit 1
        printf "%.0f", value / scale
    }'
}
is_integer() {
    [[ $1 =~ ^-?[0-9]+$ ]]
}

for name in "${outputs[@]}"; do
    if ((use_ipc)) && [[ -n ${ipc_width[$name]:-} ]]; then
        current_x["$name"]=${ipc_x[$name]}
        current_y["$name"]=${ipc_y[$name]}
        layout_w["$name"]=${ipc_width[$name]}
        layout_h["$name"]=${ipc_height[$name]}
    else
        if [[ ${have_pos[$name]:-0} != 1 \
            || ${have_scale[$name]:-0} != 1 \
            || ${have_transform[$name]:-0} != 1 \
            || ${have_current[$name]:-0} != 1 ]]; then
            notify "No hay geometría real suficiente para $name; no se cambió la disposición"
            exit 0
        fi
        current_x["$name"]=${pos_x[$name]}
        current_y["$name"]=${pos_y[$name]}
        width=${mode_w[$name]}
        height=${mode_h[$name]}
        case ${pos_transform[$name]} in
            90|270|flipped-90|flipped-270)
                width=${mode_h[$name]}
                height=${mode_w[$name]}
                ;;
        esac
        if ! logical_w=$(logical_size "$width" "${pos_scale[$name]}") \
            || ! logical_h=$(logical_size "$height" "${pos_scale[$name]}"); then
            notify "La escala de $name no es válida; no se cambió la disposición"
            exit 0
        fi
        layout_w["$name"]=$logical_w
        layout_h["$name"]=$logical_h
    fi
    if ! is_integer "${current_x[$name]}" \
        || ! is_integer "${current_y[$name]}" \
        || ! is_integer "${layout_w[$name]}" \
        || ! is_integer "${layout_h[$name]}"; then
        notify "La geometría de $name no es numérica; no se cambió la disposición"
        exit 0
    fi
    if ((${layout_w[$name]} <= 0 || ${layout_h[$name]} <= 0)); then
        notify "La geometría de $name no es válida; no se cambió la disposición"
        exit 0
    fi
done

# La salida bajo el cursor es una base preferida, no una supuesta pantalla
# principal. Si el IPC no está disponible, se usa la primera salida real.
base=
if command -v mmsg >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    cursor_json=$(mmsg get cursorpos 2>/dev/null || true)
    if [[ -n $cursor_json ]]; then
        candidate=$(printf '%s\n' "$cursor_json" | jq -r '.monitor // empty' 2>/dev/null || true)
        for name in "${outputs[@]}"; do
            if [[ $candidate == "$name" ]]; then
                base=$name
                break
            fi
        done
    fi
fi
if [[ -z $base ]]; then
    base=${outputs[0]}
fi

# Conserva la posición real de la base y coloca las demás a su derecha. Todos
# los valores de --pos proceden de la lectura anterior; no hay coordenadas,
# nombres, resoluciones ni escalas fijos en este script.
ordered=("$base")
for name in "${outputs[@]}"; do
    [[ $name == "$base" ]] || ordered+=("$name")
done
base_x=${current_x[$base]}
base_y=${current_y[$base]}
next_x=$((base_x + layout_w[$base]))
apply_args=()
needs_apply=0
for name in "${ordered[@]}"; do
    if [[ $name == "$base" ]]; then
        target_x=${current_x[$name]}
        target_y=${current_y[$name]}
    else
        target_x=$next_x
        target_y=$base_y
        next_x=$((target_x + layout_w[$name]))
    fi
    if [[ ${current_x[$name]} != "$target_x" || ${current_y[$name]} != "$target_y" ]]; then
        needs_apply=1
    fi
    apply_args+=(--output "$name" --on --pos "$target_x,$target_y")
done

if ((needs_apply == 0)); then
    exit 0
fi

# Una sola configuración atómica: primero wlr-randr la valida y después se
# aplica. No se desactiva ninguna salida con modos.
if ! wlr-randr --dryrun "${apply_args[@]}" >/dev/null 2>&1; then
    if ((activated_for_read)); then
        notify "wlr-randr rechazó la disposición final; las salidas activadas para leer sus datos permanecen activadas"
    else
        notify "wlr-randr rechazó la configuración; no se cambió ninguna pantalla"
    fi
    exit 0
fi
if ! wlr-randr "${apply_args[@]}" >/dev/null 2>&1; then
    notify "No se pudo aplicar la pantalla extendida; revisa la sesión Wayland"
fi
