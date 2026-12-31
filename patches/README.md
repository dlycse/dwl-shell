# Fuentes fijadas para dwl+IPC

- `dwl-ipc.patch`: copia del parche IPC v0.9, SHA-256
  `9d553e3956cd35960ec31d1375fc256ab7bee605d1912d491716c9830a783ca6`.
  Sus bytes fueron contrastados con `patches/ipc.patch` del commit público
  `84d5569d62d43209a3943cd02d5f55d6bdff9bc4` de `Alonsoo/dwl` en GitHub.
  La procedencia original en Codeberg no se usa como única garantía: el hash
  local es la ancla de compilación.
- `dwl-source.sha256`: hashes de los 21 archivos del árbol dwl
  `01db8aea354fe38dea5d4db82285d7dd51b99385`, usado para comprobar copias
  locales sin `.git`. El commit y ese árbol se contrastaron con
  `djpohly/dwl` en GitHub.
- `LICENSE.dwl`: texto de la licencia GPL-3.0 o posterior de dwl.

El parche y los fixups se aplican en una copia temporal. No se modifica el XML
`protocols/dwl-ipc-unstable-v2.xml`: su SHA-256 después del parche es
`b5a8c6cd3a532dbf60fbdee8598cccd3ee3e7caa544fff3fb9cca9b9276d5295` y conserva
`focused_geometry`. El código fuente de dwl no se versiona aquí.

Licencia del parche y de las modificaciones derivadas de dwl: GPL-3.0 o
posterior. Las configuraciones y scripts propios de dwl-shell conservan MIT.
