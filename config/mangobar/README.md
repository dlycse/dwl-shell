# Mangobar y varios monitores

`config.jsonc` es un **objeto global fallback**. En Mangobar 0.2.3 se aplica a
las salidas que no tienen un perfil propio y crea una barra para cada salida, sin
fijar `DP-1`, `eDP-1` u otros nombres. El CSS se carga desde `style.css` o desde
`$MANGOBAR_CSS`.

Así se pueden combinar monitores de resolutiones, escalas y tamaños distintos.
Mangobar no fija coordenadas ni necesita un helper periódico para calcular la
disposición: se encarga del layer-shell, los módulos y las actualizaciones. El
helper opcional `config/mango/scripts/monitors.sh` sí calcula una disposición extendida al arrancar
Mango usando las salidas reales de `wlr-randr`; no forma parte del fallback de la
barra y no deshabilita pantallas.

Las acciones de tags y layout usan `@ipc:dispatch …`. Mangobar envía esas
comandas directamente a la instancia indicada por `MANGO_INSTANCE_SIGNATURE`, sin
depender de que `mmsg` esté en `PATH`. `mmsg` sigue siendo útil para diagnóstico
manual dentro de la sesión Mango.

La hoja `style.css` usa el subconjunto CSS implementado por Mangobar 0.2.3.
`background: none` produce una capa transparente. Se omite `font-weight` para
que Mangobar use su valor predeterminado `Regular` al construir la fuente con
fcft, en lugar de pasar el alias ambiguo `normal`.

## Módulos de lycs-shell

`network` usa `{icon}` en todos sus formatos y su clic ejecuta
`network-menu.sh`; no define `format-alt`, para que el clic no cambie a un modo
alternativo. El módulo `custom/session` imprime el icono `⏻` una sola
vez y su clic abre `session-menu.sh`. El módulo `custom/bluetooth` ejecuta
`bluetooth-menu.sh --status` cada cinco segundos y muestra ` ON`, ` OFF` o
` ?` (sin controlador disponible); su clic abre un selector Fuzzel que escanea
y lista los dispositivos con estados de conexión y emparejamiento. El clic en un
dispositivo lo conecta, lo desconecta si ya está activo o intenta emparejarlo y
conectarlo si es nuevo. El menú también permite buscar de nuevo, encender o
apagar el adaptador y abrir `bluetoothctl` en Kitty para los emparejamientos que
requieran PIN o confirmación. Ambas acciones usan `bash "$HOME/…"` para no
depender del permiso de ejecución del archivo ni de un `PATH` personalizado. Las
claves `exec`, `format`, `interval` y `on-click` se contrastaron con el parser de
módulos personalizados de Mangobar 0.2.3. `{bluetooth}` y `icon-bluetooth` del
módulo `pulseaudio` son sólo indicadores de salida de audio y no sustituyen este
control.

El módulo `clock#time` tiene `on-click` delegado a
`session-menu.sh calendar`. Abre un calendario interactivo en Kitty, en español:
←/→ o h/l cambian el mes, ↑/↓ o k/j cambian el año, `t` vuelve al mes actual y
`q` cierra la ventana. No requiere un script ni una dependencia nueva; el modo se
resuelve con el `session-menu.sh` que ya instala la configuración.

El módulo `backlight` delega `on-scroll-up` y `on-scroll-down` en
`osd.sh brightness up|down`. Así tanto el scroll como las teclas comparten el
mínimo del **5%**, en lugar de permitir que el ajuste interno de Mangobar 0.2.3
llegue a 0. El valor se envía después a wob con el porcentaje real obtenido de
`brightnessctl`.

## Perfiles opcionales

La versión 0.2.3 también acepta un **array JSONC de perfiles** como raíz. Cada
perfil puede tener `output` como cadena o array de cadenas; el perfil sin `output`
es el fallback y no puede repetirse. En modo array no se admiten las claves
`css`/`style` dentro de cada perfil: usa el `style.css` compartido o la variable
de entorno `MANGOBAR_CSS`.

Ejemplo para una copia personalizada (no está activo de forma predeterminada):

```jsonc
[
    {
        "output": ["DP-1", "HDMI-A-1"],
        "height": 32,
        "modules-left": ["workspaces", "layout", "window"],
        "modules-right": ["network", "clock#time"]
    },
    {
        // Fallback para cualquier otra salida.
        "height": 26,
        "modules-left": ["workspaces"],
        "modules-right": ["battery", "clock#time"]
    }
]
```

La raíz debe ser el array completo. No se pueden añadir objetos de perfil “antes”
de un objeto global. Los nombres deben coincidir con los nombres estables de
`xdg-output`; `wlr-randr` dentro de Mango ayuda a conocerlos. El objeto global
del archivo entregado es la opción más portable y no necesita conocer monitores.

## Comprobaciones

Desde la raíz del repositorio:

```bash
python3 scripts/validate-jsonc.py config/mangobar/config.jsonc
```

La estructura JSONC, los módulos y las acciones se contrastaron estáticamente con
Mangobar 0.2.3. La carga real de JSONC/CSS, IPC de Mango, hotplug y las barras en
monitores reales todavía debe probarse en Arch. `wlr-randr` no es un requisito
para crear el fallback global de la barra, pero sí lo requiere el helper de
pantalla extendida para leer y reorganizar las salidas.
