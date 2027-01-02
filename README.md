# lycs-shell

**Versión: 0.18**

> **Fase alfa:** puede contener errores. Haz una copia de seguridad y no la uses
> como única configuración de un equipo real hasta validarla en ese equipo.

Configuración ligera para **Arch Linux + MangoWM/Mangobar**, con una estética
obsidiana oscura y acento violeta/turquesa. Usa **Kitty + Fish**, Fuzzel, Mako,
swaybg, waylock y wob. El tema **SDDM Obsidian Mango** es local y se
creó desde cero; no descarga ni instala el tema Elegant.

**dwl queda descartado.** El proyecto se llama **lycs-shell**; `install.sh` no
compila dwl, no instala Waybar y no usa el IPC legacy de dwl.

## Componentes

| Elemento | Función |
|---|---|
| MangoWM | Compositor Wayland y mosaico; configura ventanas, tags y salidas. |
| Mangobar | Barra layer-shell con tags, ventana, red, Bluetooth, CPU/RAM, audio, brillo, batería, reloj, calendario al clic y bandeja. |
| Kitty + Fish | Terminal y prompt, sin plugins ni servicios adicionales. |
| Fuzzel / Mako | Lanzador, menús de red/sesión y notificaciones. |
| Menú lycs-shell | Botón superior derecho para sesión, energía, configuración y atajos. |
| Bienvenida opcional | Guía al entrar, desactivable y reactivable desde Fuzzel. |
| swaybg | Fondo estático para todas las salidas. |
| waylock / swayidle | Bloqueo manual; waylock usa el protocolo de bloqueo de sesión. |
| wob | OSD de volumen y brillo alimentado por `config/mango/scripts/osd.sh`. |
| SDDM + Qt 6 | Tema greeter `obsidian-mango`; se habilita e inicia `sddm.service` al finalizar una instalación completa. |

La referencia estática se contrastó con Mango 0.19.23/0.19.24 y Mangobar 0.2.3.
Si instalas Mango desde Arch, AUR o una versión existente, comprueba su versión
real. Los menús usan `--mesg` y `colors.message`, disponibles en Fuzzel 1.14 o
posterior; con una versión anterior actualiza Fuzzel. La compilación desde fuente
de Mangobar usa la etiqueta `0.2.3` y el commit
`b9dbdf0912987cf12cff8bf7a73bead394a4c945`.

## Instalación en Arch Linux

Ejecuta el instalador como usuario normal; él usa `sudo` para los archivos del
sistema:

```bash
git clone https://github.com/dlycse/lycs-shell.git
cd lycs-shell
./install.sh --dry-run   # opcional: no modifica archivos ni instala paquetes
./install.sh
```

Opciones principales:

```text
--dry-run                 simula las acciones, sin requerir Arch ni un helper AUR
--config-only             instala sólo archivos en ~/.config; no toca paquetes ni sistema
--no-deps                 no instala paquetes; comprueba los binarios existentes
--no-sddm-theme           omite SDDM y sus dependencias/tema
--force-config            reemplaza configuraciones existentes, primero con respaldo
--mango-package=arch|aur  mangowm de Arch (defecto) o mangowm-git de AUR
--mangobar-package=auto|aur|source|existing
--aur-helper=COMANDO      yay, paru, pikaur u otro helper compatible
--backup-root=DIRECTORIO  cambia la raíz de los respaldos de usuario/sistema
```

Por defecto se **conservan** los archivos existentes de `~/.config`. Con
`--force-config` se reemplazan después de copiarlos a un respaldo. La sesión se
registra en `/usr/share/wayland-sessions/mango.desktop`; el tema se instala en
`/usr/share/sddm/themes/obsidian-mango` y se selecciona con
`Current=obsidian-mango` en `/etc/sddm.conf`.

**Al finalizar una instalación completa con el tema SDDM, se ejecuta
`systemctl enable --now sddm.service`.** Esto habilita e inicia SDDM y puede
cambiar el gestor de pantalla. `--config-only` y `--no-sddm-theme` omiten esa
activación; usa esta última opción si no deseas integrarlo.

### Orden de instalación y validación

1. Se comprueban los archivos de referencia, la sintaxis Bash de los scripts de
   Mango y el JSONC; también se comprueba la entrada de bienvenida de Fuzzel.
2. Se instalan paquetes/compila Mangobar, salvo las opciones que lo omitan.
3. Se copian las configuraciones y scripts de usuario, creando respaldos cuando
   corresponde. Se detecta la distribución XKB y se genera
   `~/.config/mango/keyboard.conf`, enlazado desde `config.conf`. La entrada
   `lycs-shell-welcome.desktop` se instala en `~/.local/share/applications`.
4. Se validan la copia instalada: `mango -c … -p` (si Mango está disponible),
   JSONC con `scripts/validate-jsonc.py` y `fish -n` (si Fish está disponible).
5. Sólo después se registra la sesión, se instala/selecciona SDDM y se habilitan
   los servicios previstos. Al final, se activa `sddm.service` si se instaló el tema.

`mango -p` comprueba sintaxis y conflictos de configuración, pero **no inicia
Wayland**, no prueba las salidas, no ejecuta `exec_once` y no demuestra que la
sesión funcione. La validación JSONC admite comentarios y comas finales sin
borrar contenido dentro de cadenas.

## Respaldos y recuperación

Los respaldos principales se guardan en:

```text
~/.config/mango-shell-backup/AAAA-MM-DD-HHMMSS-PID/MANIFEST.txt
```

El tema SDDM tiene un respaldo independiente en
`~/.config/mango-shell-sddm-backup/AAAA-MM-DD-HHMMSS-PID/`. Cada manifiesto
contiene la ruta original y la ruta de la copia, separadas por una tabulación.
`--backup-root` y `MANGO_BACKUP_ROOT` cambian la raíz principal;
`MANGO_SDDM_BACKUP_ROOT` cambia la de SDDM.

Para revisar qué se copió:

```bash
backup=~/.config/mango-shell-backup/AAAA-MM-DD-HHMMSS-PID
cat "$backup/MANIFEST.txt"
# Para SDDM, consulta el manifiesto de mango-shell-sddm-backup correspondiente.
```

Restaura cada entrada sólo después de comprobar su tipo y destino. Por ejemplo,
para un archivo de usuario:

```bash
cp -a -- /ruta/dentro/del/respaldo "$HOME/.config/mango/config.conf"
```

Para `/etc/sddm.conf`, `/usr/share/wayland-sessions/mango.desktop` o archivos de
`/usr`, usa `sudo` y la ruta original exacta del manifiesto. No borres directorios
enteros ni restaures un manifiesto de otra fecha sin revisar su contenido. Si
cambiaste manualmente el gestor de pantalla, revisa los respaldos y selecciona
de nuevo el gestor anterior si deseas revertir la activación automática de SDDM.

## Multi-monitor

El `config/mangobar/config.jsonc` entregado es un **objeto global fallback**: crea
una barra para cada salida y no fija nombres como `DP-1` o `eDP-1`.
`config/mango/monitors.conf` no contiene reglas activas. En su lugar,
`config/mango/scripts/monitors.sh` se ejecuta al arrancar Mango y lee la salida
real de `wlr-randr`: usa la pantalla bajo el cursor como base, activa las salidas
con modos disponibles y vuelve a leer sus geometrías. Calcula posiciones `--pos`
a partir de los modos, escalas y rotaciones reales; conserva la posición de la
salida base y no deshabilita ninguna pantalla ni inventa nombres, resoluciones o
coordenadas. `wlr-randr` no admite `--right-of`.

Con una sola pantalla no cambia nada; si está apagada, intenta reactivarla. Con
dos o más aplica una disposición extendida horizontal. Si `wlr-randr` no puede
leer o aplicar la configuración, la función avisa y deja el escritorio usable.
Puedes reaplicarla desde **Configurar sistema → Aplicar pantalla extendida**.

Dentro de una sesión Mango puedes inspeccionar las salidas y el IPC:

```bash
wlr-randr
mmsg get layouts
mmsg watch all-monitors    # Ctrl+C para terminar
```

Si necesitas reglas fijas, adapta los ejemplos comentados de `monitors.conf` con
los nombres/make/model reales. Los perfiles de Mangobar son opcionales: la raíz
del archivo debe ser un **array** de perfiles, no un objeto con perfiles añadidos
“antes”. Consulta `config/mangobar/README.md`.

## Menú de sesión, configuración y bienvenida

El módulo `custom/session` de Mangobar añade el botón **⏻** al extremo superior
derecho. Su clic abre un único menú Fuzzel con:

- cerrar la sesión, apagar y reiniciar;
- configuración de Mango, Mangobar, Kitty y Fuzzel;
- edición de `bind.conf` y consulta de los atajos principales;
- aplicación de la pantalla extendida, recarga de Mango y bloqueo;
- apertura manual de la bienvenida.

El editor se abre en Kitty con `$EDITOR`; si no está definido, se prueba `vi`,
`vim` o `nano`. Apagar y reiniciar pueden pedir autorización al sistema mediante
polkit; el menú informa si la acción no se puede completar.

Al elegir **Cerrar sesión**, el menú solicita primero `mmsg dispatch quit` para
que Mango cierre ordenadamente sus clientes y targets de sesión. Si el IPC no está
disponible, usa `loginctl kill-session` como alternativa. Así se evita terminar
bruscamente el compositor antes de que pueda hacer su limpieza y se evita el
fallado de `terminate-session` que puede dejar SDDM en una pantalla negra.

El reloj de Mangobar abre un calendario interactivo en Kitty. Usa **←/→** o
**h/l** para cambiar de mes, **↑/↓** o **k/j** para cambiar de año, **t** para
volver al mes actual y **q** para cerrarlo. El calendario está en español y usa
Python estándar; si no está disponible, recurre a `cal`.

La bienvenida se ejecuta con `exec_once` al entrar en Mango y explica la shell,
Kitty/Fish, Fuzzel, la red y los atajos. **Desactivar al entrar** guarda
`~/.local/state/lycs-shell/welcome-disabled`; cerrar o cancelar no cambia esa
preferencia. La entrada **lycs-shell · Bienvenida** se instala en
`~/.local/share/applications`, por lo que puedes abrirla desde Fuzzel
(`Super+D`, o `Super+Espacio` como alternativa) y elegir **Activar al entrar** cuando quieras.

## Atajos de `config/mango/bind.conf`

| Atajo | Acción |
|---|---|
| Super + r | Recargar la configuración de Mango |
| Super + t / Super + Enter / Alt + Enter | Abrir Kitty |
| Super + D / Super + Espacio / Alt + Espacio | Abrir Fuzzel |
| Super + q | Cerrar la ventana activa |
| Super + m | Salir de Mango (cierra la sesión) |
| Super + f | Pantalla completa/restaurar |
| Super + v | Flotante/mosaico |
| Super + a | Maximizar en la salida |
| Super + i / Super + Shift + I | Minimizar / restaurarse |
| Alt + flechas | Cambiar el foco en dirección |
| Super + Shift + flechas | Mover la ventana en dirección |
| Super + Tab / Alt + Tab | Overview de workspaces / overcircle |
| Super + n | Cambiar layout |
| Ctrl + 1…9 | Ver tag 1…9 |
| Alt + 1…9 | Enviar la ventana al tag 1…9 |
| Alt + Shift + flechas | Cambiar de salida |
| Super + Alt + flechas | Enviar la ventana a otra salida |
| Super + Shift + l / Super + Alt + l | Bloquear con waylock |
| Super + x / Super + coma | Abrir el menú de sesión, energía y configuración de lycs-shell |
| Imprimir / Shift + Imprimir / Ctrl + Imprimir | Captura completa / región / completa con grim+slurp |
| Teclas de volumen/brillo | Cambiar el valor y mostrar wob |
| Reproductor multimedia | play-pause/next/previous con playerctl, si está disponible |

Además se incorporaron como alias nativos de Mango los atajos de DMS para foco,
movimiento, monitores, tags, layout, overview y gestos táctiles, sin duplicar los
bindings actuales. No se copiaron los comandos `dms ipc` ni las funciones de DMS
que lycs-shell no instala (clipboard, notepad, notificaciones, perfiles de salida,
navegador o dash); sus teclas actuales se conservan cuando ya hacen otra acción
nativa. Los atajos de DMS que chocan con bindings actuales no se sobrescriben.

## Bloqueo y suspensión

No se inicia `swayidle` al arrancar Mango y `config/swayidle/config` no contiene
ningún `timeout` ni `before-sleep`. Por tanto, esta configuración no programa el
bloqueo por inactividad ni el bloqueo antes de una suspensión. Se conservan el
bloqueo manual con **Super+Shift+l**, la opción **Bloquear pantalla** del menú y
los controles manuales de energía de SDDM/Mangobar.

## Teclado

Al instalar, `install.sh` ejecuta `scripts/detect-keyboard-layout.sh` y genera
`~/.config/mango/keyboard.conf` con la distribución XKB detectada. No hace falta
que executes comandos ni copies archivos manualmente. La prioridad es:

1. `localectl status`: `X11 Layout`, `X11 Variant` y `X11 Options`.
2. `/etc/vconsole.conf`: `XKBLAYOUT`, `XKBVARIANT` y `XKBOPTIONS`.
3. `/etc/default/keyboard`: los mismos valores XKB, como respaldo adicional.

Si no hay una distribución XKB válida en esas fuentes, se genera `us`. **No se usa `KEYMAP` de la
consola como sustituto de `XKBLAYOUT`**: por ejemplo, `la-latin1` no se convierte
automáticamente en `latam`. Tampoco se modifican la distribución de consola ni
los archivos del sistema; sólo se genera la configuración de usuario de Mango.
Las variantes y opciones detectadas se conservan, incluidos layouts como
`us,latam`.

`config/mango/config.conf` incluye `source=~/.config/mango/keyboard.conf`. Si se
conserva una configuración existente que no tiene esa línea, el instalador la
añade al final y crea un respaldo antes de modificarla. El archivo generado se
actualiza en cada instalación y su versión anterior también se respalda.

## Audio, red y fondo

PipeWire, WirePlumber y PulseAudio se instalan como dependencias. Si systemd del
usuario está disponible, puedes activarlos con:

```bash
systemctl --user enable --now pipewire pipewire-pulse wireplumber
wpctl status
brightnessctl -l
nmcli general status
```

El instalador habilita `dbus.service` y `seatd.service` cuando están disponibles,
omitiendo las unidades `alias` o enlazadas que `systemctl enable` rechaza, y
NetworkManager salvo que iwd o systemd-networkd ya estén activos. También habilita
e inicia `bluetooth.service` para que el daemon BlueZ esté disponible de inmediato.
En un chroot sin systemd activo no arranca servicios. Estos comandos son pasos de
diagnóstico, no una prueba realizada en este sandbox.

El brillo no baja del **5%** con las teclas ni con el scroll de Mangobar.
`osd.sh` calcula el valor absoluto y aplica ese mínimo; el scroll de la barra usa
el mismo script en lugar del ajuste interno de Mangobar 0.2.3, que permite llegar
a 0. Si el brillo ya está en 0, bajar también lo lleva al 5%.

El módulo `network` de Mangobar muestra **sólo `{icon}`** en todos sus formatos
y no define `format-alt`: no muestra SSID, interfaz, velocidad ni porcentaje y el
clic no activa un modo alternativo. Al presionarlo se
abre `network-menu.sh`, que solicita una exploración fresca, lista las redes de
NetworkManager y permite buscar o desconectar. Para una red protegida, Fuzzel
oculta la contraseña y `nmcli --ask` la recibe por `stdin`; no se pasa como
argumento. El selector usa `--with-nth=1` para ocultar el BSSID y, cuando
NetworkManager lo proporciona, lo pasa a `nmcli` para conectar al AP elegido en
lugar de otro con el mismo SSID. Después se activa la conexión y se intenta dejar
`connection.autoconnect` habilitado para el perfil con el nombre habitual del
SSID. NetworkManager debe estar activo y cualquier red corporativa con secretos
adicionales puede requerir su editor interactivo.

El botón Bluetooth junto a la red muestra ` ON`, ` OFF` o ` ?` según
`bluetoothctl show`. Al presionarlo, el menú escanea y lista los dispositivos
conocidos con sus estados. Elegir un dispositivo emparejado lo conecta; elegir
uno conectado lo desconecta; y elegir uno disponible intenta emparejarlo y
conectarlo. También permite buscar de nuevo, activar o desactivar el adaptador y
abrir `bluetoothctl` en Kitty. Si BlueZ exige PIN o confirmación, el menú indica
que se use esa gestión interactiva en lugar de eludir la autenticación. El
instalador añade `bluez` y `bluez-utils` y habilita e inicia `bluetooth.service`;
el estado `Powered` del adaptador se cambia desde el botón. Si el servicio está
detenido o no hay controlador, el botón muestra `?` y el menú explica el problema.

Coloca una imagen en `~/Pictures/wallpaper.png` o `wallpaper.jpg`, o exporta
`MANGO_WALLPAPER=/ruta/imagen`. Si no hay imagen, swaybg usa el color `#101018`.

## SDDM Obsidian Mango

El tema incluye `Main.qml`, `metadata.desktop`, `theme.conf` y `background.svg`.
Declara `QtVersion=6` y `Theme-API=2.0`; requiere SDDM con Qt 6 y los paquetes
`qt6-base`, `qt6-declarative` y `qt6-svg`.

Para probar únicamente la carga QML en una sesión gráfica con SDDM instalado:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/obsidian-mango
```

La fecha usa la locale `es_ES` y el reloj muestra formato de 12 horas. Esta prueba
directa **no ejercita la selección de metadatos del daemon**. Tras la activación
automática de `sddm.service` al finalizar una instalación completa, comprueba el
greeter y sus logs para validar `Current=obsidian-mango`; no necesitas ejecutar
`sddm` manualmente. No se ha probado QML real ni el arranque de SDDM en este sandbox.

## Validación realizada y pendientes

Se han hecho comprobaciones estáticas y de sintaxis: `bash -n`, dry-runs del
instalador, parseo JSONC positivo/negativo, contraste de claves y acciones con las
fuentes de Mango/Mangobar, y pruebas de OSD/capturas con dobles de `wob`, `wpctl`,
`brightnessctl`, `grim` y `slurp`, incluidos los límites de brillo desde 0, 5 y
100%. Las pruebas nuevas con dobles locales cubren red segura (contraseña por
`stdin`, sin clave en argv), menú de energía/logout, edición de atajos,
bienvenida desactivar/omitir/reactivar, dos salidas con `pantalla extendida` y
Bluetooth (estado, dispositivos, conexión, emparejamiento, error simulado y
Gestionar dispositivos). Una instalación `--config-only` en un `HOME` temporal
también comprobó copias, permisos `755`, la entrada de Fuzzel y los respaldos de archivos
previos en `.config` y `.local`. Las pruebas del detector cubren la prioridad de
`localectl`, los respaldos `vconsole`/keyboard, layouts múltiples, variantes,
opciones, fallback `us` y la separación entre `KEYMAP` y XKB. Una instalación
`--config-only` en un `HOME` temporal comprobó el `keyboard.conf` generado, la
línea `source` y los respaldos de configuraciones existentes. Las pruebas con
dobles del calendario cubren cambio de mes y año, flechas, retorno al mes actual
y apertura desde el reloj;
las de logout comprueban IPC primero, `kill-session` como respaldo y el aviso de
error. La entrada `.desktop` también se decodificó con `GKeyFile` y
`g_shell_parse_argv`; el argv resultante se ejecutó con un `HOME` temporal y
llegó a `welcome.sh manual`.

**No se ha ejecutado una sesión Arch real.** Todavía faltan validar en el equipo
de destino: compilación e instalación de paquetes, Wayland, Mango y Mangobar en
ejecución, IPC y hotplug, salidas y escalas, audio, red real, menús de sesión y
energía, bienvenida en Fuzzel, Bluetooth y sus dispositivos reales, capturas reales,
waylock, QML, selección y arranque de SDDM, calendario en una sesión gráfica y
cambio efectivo de distribución XKB. No se declara funcionamiento en ejecución
por las pruebas estáticas o con dobles.

## Artefactos legacy

`config/dwl-shell/`, `config/waybar/`, `config/swaylock/`,
`scripts/build-dwl-ipc.sh`, `scripts/dwl-ipc-fixups.pl` y `patches/` son artefactos
legacy conservados en el árbol, **no borrados** y no utilizados por la instalación
Mango actual. El nombre `config/dwl-shell/` es histórico y no identifica el
repositorio, que se llama `lycs-shell`. Sus licencias se explican en
`THIRD_PARTY.md`; no son una recomendación de uso.

## Licencias

Los archivos propios de esta configuración y el tema SDDM local se distribuyen
bajo MIT. Las dependencias externas conservan sus propias licencias; Mango incluye GPL-3.0
o posterior en su fuente. En Mangobar 0.2.3, `LICENSE` contiene GPLv3 y
`flake.nix` declara MIT: la discrepancia upstream se documenta sin inventar una
resolución. Consulta `THIRD_PARTY.md` y `licenses/` para las atribuciones y los
archivos legacy.
