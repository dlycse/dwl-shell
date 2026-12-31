# dwl-shell

> **Fase alfa:** el proyecto está en desarrollo temprano y **puede tener errores**.
> Pruébalo con copias de seguridad y evita usarlo como única configuración de un
> equipo real hasta haberlo validado.

Shell ligera para **dwl** con Waybar en tres islas, fuzzel, mako, swaybg y
swaylock. Usa la paleta Catppuccin base `#1e1e2e`, texto `#cdd6f4` y acento
`#cba6f7`; no incluye Quickshell, desenfoque, fondos animados ni bucles de
scripts cada segundo.

`dlycse/dwl-instalador` sigue siendo la preconfiguración simple **dwl + dwlb**.
Este repositorio no lo sustituye: ambos comparten rutas como `~/dwl` y
`/usr/local/bin/dwl`, por lo que no conviene mezclar sus sesiones.

## Componentes e interacciones

- **Waybar:** `dwl/tags` por IPC, reloj, volumen, red y batería.
- **fuzzel:** lanzador y menú WiFi; **mako:** notificaciones.
- **swaybg:** imagen estática; **swaylock:** bloqueo estático.
- **Terminal:** `foot` (incluido entre las dependencias).

| Elemento | Acción |
|---|---|
| Tags `1`…`9` | Clic para cambiar de tag; el activo se resalta en `#cba6f7` |
| Reloj | Clic abre `gsimplecal`; el tooltip muestra el calendario de Waybar |
| Reloj, rueda | Cambia el mes del calendario del tooltip |
| Reloj, clic derecho | Alterna mes/año mediante la acción interna `mode` de Waybar |
| Volumen | Rueda: ±5 % nativo de Waybar; clic: silenciar |
| Red | Solo un icono, sin SSID en la barra; clic abre el menú WiFi |
| Batería | Nivel y estado de carga, sin scripts propios periódicos |

El reloj y la batería se actualizan con intervalos lentos de Waybar (60 s), no
con procesos propios cada segundo. El menú WiFi solo se ejecuta al pulsar. Usa
la salida terse escapada de nmcli y decodifica `:` y `\` antes de comparar o
pasar el SSID; las llamadas a nmcli usan `LC_ALL=C`.

## Instalación en Arch Linux x86_64 con systemd

```bash
git clone https://github.com/dlycse/dwl-shell.git
cd dwl-shell
./install.sh --dry-run   # opcional: muestra las acciones sin modificar nada
./install.sh             # instala dependencias, compila dwl+IPC y configura la sesión
```

Ejecuta `install.sh` como usuario normal; él utiliza `sudo` internamente.
El instalador:

1. Instala las dependencias con `pacman -S --needed`, incluida `wlroots0.20`,
   Waybar, fuzzel, mako, swaybg, swaylock, gsimplecal, NetworkManager, PipeWire,
   `foot` y JetBrainsMono Nerd Font.
2. Respalda las configuraciones y binarios existentes en
   `~/.config/dwl-shell-backup-<fecha>/`, con `MANIFEST.txt`.
3. Ejecuta `scripts/build-dwl-ipc.sh`, que compila en una **copia temporal** y
   instala `/usr/local/bin/dwl`, su manual y `/usr/local/share/dwl/ipc`. El
   marcador registra el commit y los hashes del parche, XML y binario.
4. Usa `DWL_CONFIG` si se indica; si no, conserva `$DWL_DIR/config.h` (por
   defecto `~/dwl/config.h`) cuando ya existe y crea ese archivo con la
   configuración de referencia solo si falta.
   La copia instalada en `~/.config/dwl-shell/config.h` es la misma que usa el
   build, no una configuración de referencia distinta.
5. Copia las configuraciones a `~/.config/` e instala
   `/usr/local/bin/dwl-session`.
6. Registra la sesión canónica en
   `/usr/local/share/wayland-sessions/dwl.desktop`. Si existe una copia antigua
   en `/usr/share/wayland-sessions/dwl.desktop`, se respalda y se retira para
   evitar dos entradas `dwl` con contenido distinto.
7. Habilita `dbus.service` y `NetworkManager.service`; si systemd ya está
   activo, también los arranca. Desde un chroot solo deja la habilitación para
   el próximo arranque. Si alguna unidad no se puede habilitar, el instalador
   termina con error en lugar de ocultar el fallo.

Opciones: `--skip-dwl-build` (requiere el marcador IPC verificado de este
instalador), `--no-session` (no copia ni registra los archivos de sesión),
`--no-deps` y `--dry-run`. **No se acepta un
dwl compilado sin IPC como fallback**: si el parche, los fixups o la compilación
fallan, la instalación se detiene.

Después de instalar, coloca una imagen en `~/Pictures/wallpaper.jpg` o exporta
`DWL_SHELL_WALLPAPER`, y elige **dwl** en el gestor de sesión. Para otro layout
de teclado, exporta `XKB_DEFAULT_LAYOUT` (por ejemplo, `latam`).

## dwl y el parche IPC

Las anclas son:

- dwl commit `01db8aea354fe38dea5d4db82285d7dd51b99385`, verificado en
  `djpohly/dwl` (árbol `8c492ba21ab04782754ff0d88b4e7a6066bf01c6`).
- wlroots `0.20`.
- Parche `patches/dwl-ipc.patch`, SHA-256
  `9d553e3956cd35960ec31d1375fc256ab7bee605d1912d491716c9830a783ca6`.
- XML IPC resultante, SHA-256
  `b5a8c6cd3a532dbf60fbdee8598cccd3ee3e7caa544fff3fb9cca9b9276d5295`.

El parche se aplica con `-F0`. Para este commit produce dos hunks rechazados en
`dwl.c` (prototipos e implementación IPC); `scripts/dwl-ipc-fixups.pl` los
reconstruye en los puntos correctos y comprueba el resultado. Los fixups
actualizan las llamadas a `focusclient` a la firma con `LayerSurface`, eliminan
el global IPC duplicado y hacen que `set_client_tags` reorganice el monitor que
recibió la solicitud. **El XML se conserva byte a byte, incluido
`focused_geometry`**; no se recorta ni se sustituye por un fallback.

`patches/dwl-source.sha256` cubre los 21 archivos del árbol fijado para verificar
copias locales sin `.git`. Si `$DWL_DIR` (por defecto `~/dwl`) no existe, el
instalador obtiene el commit de `https://github.com/djpohly/dwl.git`; si ya
existe un repositorio, exporta exactamente ese commit. El SHA y el árbol se
verifican antes de compilar.

Para recompilar después de editar la configuración:

```bash
# Edita ~/dwl/config.h (creado por install.sh) y luego:
./scripts/build-dwl-ipc.sh
```

El script usa `DWL_DIR` (por defecto `~/dwl`) y su `config.h` si existe; si no,
usa `config/dwl-shell/config.h`. También puedes indicar otra copia con
`DWL_CONFIG=/ruta/config.h`; las rutas relativas del parche y de la configuración
se resuelven antes de entrar en el árbol temporal. No pisa la configuración del
usuario ni instala un `dwl.desktop` nuevo durante una recompilación.

## Atajos de `config/dwl-shell/config.h`

| Atajo | Acción |
|---|---|
| `Super` + `D` | fuzzel |
| `Super` + `Enter` | Terminal `foot` |
| `Super` + `Q` | Cerrar ventana |
| `Super` + `F` | Pantalla completa / restaurar |
| `Super` + `W` | Ocultar / mostrar Waybar |
| `Super` + `Shift` + `L` | Bloquear con swaylock |
| `Super` + `Shift` + `E` | Cerrar sesión |
| `Super` + `1`…`9` | Ir al tag |
| `Super` + `Space` | Mosaico / monocle |
| `Super` + rueda | Subir / bajar volumen |

## Validación

Las comprobaciones ya realizadas incluyen `sh -n`/`dash -n`, `perl -c`, el parseo
de JSONC y XML, la verificación del objeto y del árbol del commit en GitHub, y el
contraste del parche con una copia pública idéntica. Una copia temporal limpia
aplicó el parche, ejecutó los fixups y conservó el XML con `focused_geometry`.
El bloque IPC también pasó una comprobación de sintaxis y tipos con la cabecera
generada y tipos Wayland simulados. El build aislado comprueba además los archivos
generados y el macro `ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION=2`.
El instalador se probó aisladamente con
`--dry-run`, instalación, `--skip-dwl-build`, respaldo del marcador y rechazo de
un binario alterado; WiFi, autostart y sesión se probaron con dobles que
registraron sus argumentos y entorno. Las pruebas WiFi incluyen SSID con `:` y
`\`, guion inicial, red desconocida y desconexión; el build aislado también
aceptó rutas relativas de `DWL_CONFIG` y `DWL_IPC_PATCH`.

**No se ha completado una compilación real de dwl ni una sesión Wayland con
Waybar en este sandbox**: faltan `wayland-scanner`, las cabeceras de
Wayland/wlroots y las herramientas de build. La compilación, la negociación IPC
y WiFi/sesión reales deben probarse en Arch Linux con las dependencias
instaladas; no se declara funcionamiento runtime hasta hacerlo.

La fuente de Waybar consultada enlaza el módulo `dwl/tags` con la versión 1 del
manager IPC. Esto no es un fallback sin IPC, pero ese módulo no consume los
eventos exclusivos de v2, incluido `focused_geometry`. El XML y el envío v2 se
conservan para clientes que negocian v2; la recepción de `focused_geometry` por
Waybar no se da por validada y no se recorta el evento para ocultarlo.

## Licencia

MIT para las configuraciones y scripts propios. `patches/dwl-ipc.patch` es una
modificación de dwl bajo **GPL-3.0 o posterior**; se conserva el texto en
`patches/LICENSE.dwl`. El código fuente de dwl se descarga al compilar y no se
incluye en este repositorio.
