# Terceros, fuentes y licencias

## Tema SDDM actual

`config/sddm/obsidian-mango/` es un tema **original creado desde cero para este
repositorio**, distribuido bajo la licencia MIT de `LICENSE`. No se descarga un
tema externo, no se ejecuta su instalador y no se copian archivos de Elegant.

Archivos que lo componen:

- `Main.qml`: interfaz del greeter.
- `metadata.desktop`: metadatos SDDM, `Theme-API=2.0` y `QtVersion=6`.
- `theme.conf`: fondo y modelo de usuarios.
- `background.svg`: fondo vectorial propio.

## Dependencias externas

El instalador instala estas dependencias en el sistema; sus fuentes y binarios
no se redistribuyen en este repositorio. Conservan las licencias de sus paquetes
y de sus proyectos:

| Componente | Fuente de referencia | Nota de licencia |
|---|---|---|
| MangoWM | `https://github.com/mangowm/mango` | `LICENSE` de 0.19.24: GPL-3.0 o posterior; también remite a licencias de componentes heredados. |
| Mangobar | `https://github.com/mangowm/mangobar` | En 0.2.3, el archivo `LICENSE` contiene el texto GPLv3, mientras `flake.nix` declara MIT. Esta discrepancia del árbol upstream no se resuelve aquí; consulta los avisos de la versión instalada. La compilación desde fuente usa 0.2.3 y el commit `b9dbdf0912987cf12cff8bf7a73bead394a4c945`. |
| SDDM | `https://github.com/sddm/sddm` | Los archivos revisados de 0.21.0 indican GPL-2.0 o posterior; otras componentes pueden usar LGPL. Consulta los avisos del paquete Arch. |
| Mako | `https://github.com/emersion/mako` | MIT, según su `LICENSE`. |
| wob | `https://github.com/francma/wob` | ISC, según su `LICENSE`. |
| Kitty, Fish, Fuzzel, waylock, swayidle, swaybg, PipeWire, WirePlumber y demás dependencias | Proyectos y paquetes de Arch indicados por `install.sh` | Sus licencias pertenecen a cada proyecto/paquete; no se sustituyen por la MIT de este repositorio. |

Las referencias de Mango 0.19.23/0.19.24 y Mangobar 0.2.3 sirvieron para revisar
opciones, acciones, JSONC, CSS e IPC estáticamente. Esa revisión no equivale a
compilarlos ni a ejecutarlos.

## Artefactos legacy conservados

Los directorios `config/dwl-shell/`, `config/waybar/`, `config/swaylock/`,
`scripts/build-dwl-ipc.sh`, `scripts/dwl-ipc-fixups.pl` y `patches/` pertenecen a
la versión anterior dwl. Se conservan sin borrados para trazabilidad, pero **no
se utilizan por el instalador Mango actual**. `patches/dwl-ipc.patch` conserva
su licencia GPL-3.0 o posterior y el texto en `patches/LICENSE.dwl`.

Los archivos `licenses/elegant-archlinux-*.txt` también son legacy: pertenecen al
antiguo tema Elegant Arch Linux 1.2.1 de Djalel (sniper1720), con licencia CC
BY-SA 3.0. **No pertenecen al tema Obsidian Mango actual ni se instalan por
`scripts/install-sddm-theme.sh`.** Se conservan solamente para no perder su
atribución histórica.

## Aviso

La licencia MIT se aplica a los archivos propios de esta configuración y al tema
local. No cambia las licencias de Mango, Mangobar, SDDM, dwl, Elegant ni de las
demás dependencias.
