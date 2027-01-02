# lycs-shell

> **Fase alfa:** puede contener errores. Haz una copia de seguridad y no la uses
> como única configuración de un equipo real hasta validarla en ese equipo.

Configuración ligera para **Arch Linux + MangoWM/Mangobar**, con una estética
obsidiana oscura y acento violeta/turquesa. Usa **Kitty + Fish**, Fuzzel, Mako,
swaybg, waylock/swayidle y wob. El tema **SDDM Obsidian Mango** es local y se
creó desde cero; no descarga ni instala el tema Elegant.

**dwl queda descartado.** El nombre del repositorio se conserva por
compatibilidad con su URL, pero `install.sh` no compila dwl, no instala Waybar y
no usa el IPC legacy de dwl.

## Componentes

| Elemento | Función |
|---|---|
| MangoWM | Compositor Wayland y mosaico; configura ventanas, tags y salidas. |
| Mangobar | Barra layer-shell con tags, ventana, red, CPU/RAM, audio, brillo, batería, reloj y bandeja. |
| Kitty + Fish | Terminal y prompt, sin plugins ni servicios adicionales. |
| Fuzzel / Mako | Lanzador y notificaciones. |
| swaybg | Fondo estático para todas las salidas. |
| waylock / swayidle | Bloqueo manual y automático; waylock usa el protocolo de bloqueo de sesión. |
| wob | OSD de volumen y brillo alimentado por `config/mango/scripts/osd.sh`. |
| SDDM + Qt 6 | Tema greeter `obsidian-mango`, sin activar ni reiniciar SDDM automáticamente. |

La referencia estática se contrastó con Mango 0.19.23/0.19.24 y Mangobar 0.2.3.
Si instalas Mango desde Arch, AUR o una versión existente, comprueba su versión
real. La compilación desde fuente de Mangobar usa la etiqueta `0.2.3` y el commit
`b9dbdf0912987cf12cff8bf7a73bead394a4c945`.

## Instalación en Arch Linux

Ejecuta el instalador como usuario normal; él usa `sudo` para los archivos del
sistema:

```bash
git clone https://github.com/dlycse/dwl-shell.git
cd dwl-shell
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

**No se habilita `sddm.service`, no se reinicia SDDM y no se cambia el gestor de
pantalla actual.** Si ya usas otro gestor, puedes omitir la integración con
`--no-sddm-theme`.

### Orden de instalación y validación

1. Se comprueban los archivos de referencia, la sintaxis Bash y el JSONC.
2. Se instalan paquetes/compila Mangobar, salvo las opciones que lo omitan.
3. Se copian las configuraciones de usuario, creando respaldos cuando corresponde.
4. Se validan la copia instalada: `mango -c … -p` (si Mango está disponible),
   JSONC con `scripts/validate-jsonc.py` y `fish -n` (si Fish está disponible).
5. Sólo después se registra la sesión, se instala/selecciona SDDM y se habilitan
   los servicios previstos.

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
cambiaste manualmente el gestor de pantalla, selecciona de nuevo el gestor
anterior; el instalador no lo hace por ti.

## Multi-monitor

El `config/mangobar/config.jsonc` entregado es un **objeto global fallback**: crea
una barra para cada salida y no fija nombres como `DP-1` o `eDP-1`.
`config/mango/monitors.conf` viene sin reglas activas, por lo que Mango coloca las
salidas automáticamente. Esto evita coordenadas fijas con paneles de
distintas resolutiones y escalas.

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

## Atajos de `config/mango/bind.conf`

| Atajo | Acción |
|---|---|
| Super + r | Recargar la configuración de Mango |
| Super/Alt + Enter | Abrir Kitty |
| Super/Alt + Espacio | Abrir Fuzzel |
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
| Super + Shift + l | Bloquear con waylock |
| Imprimir / Shift + Imprimir | Captura completa / región con grim+slurp |
| Teclas de volumen/brillo | Cambiar el valor y mostrar wob |
| Reproductor multimedia | play-pause/next/previous con playerctl, si está disponible |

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
NetworkManager salvo que iwd o systemd-networkd ya estén activos. En un chroot
sin systemd activo no arranca servicios. Estos comandos son pasos de diagnóstico,
no una prueba realizada en este sandbox.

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

Esta prueba directa **no ejercita la selección de metadatos del daemon**. Para
validar `Current=obsidian-mango`, reinicia posteriormente en SDDM después de
revisar los respaldos y comprueba los logs del greeter. No se ha probado QML real
ni el arranque de SDDM en este sandbox.

## Validación realizada y pendientes

Se han hecho comprobaciones estáticas y de sintaxis: `bash -n`, dry-runs del
instalador, parseo JSONC positivo/negativo, contraste de claves y acciones con las
fuentes de Mango/Mangobar, y pruebas de OSD/capturas con dobles de `wob`, `wpctl`,
`brightnessctl`, `grim` y `slurp`.

**No se ha ejecutado una sesión Arch real.** Todavía faltan validar en el equipo
de destino: compilación e instalación de paquetes, Wayland, Mango y Mangobar en
ejecución, IPC y hotplug, salidas y escalas, audio, red, capturas reales, waylock,
QML, selección y arranque de SDDM. No se declara funcionamiento en ejecución
por las pruebas estáticas.

## Artefactos legacy

`config/dwl-shell/`, `config/waybar/`, `config/swaylock/`,
`scripts/build-dwl-ipc.sh`, `scripts/dwl-ipc-fixups.pl` y `patches/` son artefactos
legacy conservados en el árbol, **no borrados** y no utilizados por la instalación
Mango actual. Sus licencias se explican en `THIRD_PARTY.md`; no son una
recomendación de uso.

## Licencias

Los archivos propios de esta configuración y el tema SDDM local se distribuyen
bajo MIT. Las dependencias externas conservan sus propias licencias; Mango incluye GPL-3.0
o posterior en su fuente. En Mangobar 0.2.3, `LICENSE` contiene GPLv3 y
`flake.nix` declara MIT: la discrepancia upstream se documenta sin inventar una
resolución. Consulta `THIRD_PARTY.md` y `licenses/` para las atribuciones y los
archivos legacy.
