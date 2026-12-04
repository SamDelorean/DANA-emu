# EmuTOS desde SD en dana-diag (2026-12-04, Vontar)

**Resultado: arranca.** Palm OS UK1.5 → tarjeta DANAPALM → DanaRun → TRAP #0 → EmuTOS → escritorio GEM.
Reproducido en dos corridas headless (`out_20261204_0918`, `out_20261204_0927`; Drive `TMP_DANA_VONTAR/danarun/`).
Solo lápiz y teclas físicas de MAME; sin inyección de PC, registros ni memoria. No se recompiló `dana-diag`.

Reproducir: `tools/run-danarun-boot.sh WORKDIR`.

## Entradas
- `emutos-dana.rom` SHA-256 `efb055e5ac02526db069aec23c4b71b092fc48317aa4305e93a4a2f4e369243c` (privada) como `/KERNEL.IMG`.
- `danarun.prc` original, blob `37bb786229b6aafa0965750291b52b50e66f2d76`, como `/PALM/LAUNCHER/DANARUN.PRC`.
- `-sd1` DANAPALM, `-sd2` DANATOS (64 MiB MBR/FAT16, protegidas contra escritura).

## Evidencia
- DanaRun imprime por UART1 la lista de bloques y escribe el vector TRAP #0 = `00016586` (cuadro 6673).
- EmuTOS 20261017: M68000, ST-RAM 4 MB, unidad C:, `fda: MBR at 0 $06`, vídeo 560x160, escritorio estable hasta el final.

## Límites
- Imagen Palm derivada del actualizador, con el perfil `config/palm-uk15`; no es un volcado físico.
- No verificado de qué ranura sale la unidad C: de EmuTOS.
- Teclado en EmuTOS sin confirmar: Ctrl+Z (EmuCON) + `ls` por los campos físicos no cambió la pantalla; causa no investigada.
- Táctil, escritura en SD y sonido en EmuTOS: no probados.
