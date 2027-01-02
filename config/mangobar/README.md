# Mangobar y varios monitores

`config.jsonc` es un **objeto global fallback**. En Mangobar 0.2.3 se aplica a
las salidas que no tienen un perfil propio y crea una barra para cada salida, sin
fijar `DP-1`, `eDP-1` u otros nombres. El CSS se carga desde `style.css` o desde
`$MANGOBAR_CSS`.

Así se pueden combinar monitores de resolutiones, escalas y tamaños distintos.
No hay scripts de coordenadas ni un proceso periódico propio: Mangobar se
encarga del layer-shell, los módulos y las actualizaciones.

Las acciones de tags y layout usan `@ipc:dispatch …`. Mangobar envía esas
comandas directamente a la instancia indicada por `MANGO_INSTANCE_SIGNATURE`, sin
depender de que `mmsg` esté en `PATH`. `mmsg` sigue siendo útil para diagnóstico
manual dentro de la sesión Mango.

La hoja `style.css` usa el subconjunto CSS implementado por Mangobar 0.2.3.
`background: none` produce una capa transparente. Se omite `font-weight` para
que Mangobar use su valor predeterminado `Regular` al construir la fuente con
fcft, en lugar de pasar el alias ambiguo `normal`.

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
monitores reales todavía debe probarse en Arch. `wlr-randr` es una herramienta de
diagnóstico, no un requisito para el fallback global.
