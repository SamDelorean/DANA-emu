# DANA-emu — auditoría de hardware real no representado (2026-12-04)

Base: `main@517c9a7`. Auditoría estática (código, documentos H2–H8 y del 18-nov, port EmuTOS-Dana, especificaciones publicadas). No se compiló, no se ejecutó invitado nuevo ni se midió placa.

## A. Huecos que se pueden cerrar sin placa física

| # | Hardware real | Estado en el emulador | Evidencia | Impacto |
|---|---|---|---|---|
| A1 | Retención de SDRAM con batería (documentos y ajustes sobreviven al apagado) | **Ausente.** La SDRAM es `.ram().share("ram")` sin NVRAM; solo la NOR tiene `nvram_read/write`. Cada arranque parte de RAM nueva (quedan los save states) | `alphasdana.cpp` (mapa de memoria), `dana_nor_flash.h` | Alto: se pierde el trabajo al cerrar |
| A2 | Retroiluminación (PK4) | **Ausente.** `screen_update` no la consulta | `alphasdana_lcd.h::screen_update`; EmuTOS `dana_screen_init` (`PKSEL/PKDATA \|= 0x90`) | Medio: función visible del equipo |
| A3 | Encendido del panel (PK7) | **Ausente en la imagen.** La pantalla solo se apaga con `LCKCON` | Igual que A2 | Bajo |
| A4 | Ajuste de contraste externo (serie: PF6 datos, PK6 reloj, PK3 strobe) | **Ausente.** No hay receptor de la secuencia. `PWMR/PF0` sí está modelado, pero no cambia la imagen | `bios/dana2.S::_dana_set_lcd_contrast`, citado en docs | Bajo/medio |

Reservas: la asignación PK4/PK7 y la secuencia de contraste proceden de EmuTOS-Dana y POSE; polaridad y circuito no están medidos. Antes de implementar A2–A4 hay que confirmar con la ROM original que escribe esos pines.

A1–A4 no figuran como pendientes en el cierre H8-E. A2–A4 sí constaban en la auditoría del 30-oct (contraste y retroiluminación no emulados).

## B. Funciones presentes en el equipo, no acreditadas de extremo a extremo

| # | Función | Estado |
|---|---|---|
| B1 | USB Device hacia PC (teclado USB / «Send», HotSync) | Ruta digital ISP1161 + USB/IP probada con código de diagnóstico; flujo Palm original y enumeración en PC pendientes (diferido) |
| B2 | IrDA Beam | La ROM transmite y recibe por UART2; transferencia Beam sin acreditar |
| B3 | SDIO (Dana revisada y Wireless) | No emulado (excluido) |
| B4 | Wi-Fi 802.11b | Solo monitor digital PK0 (excluido por decisión) |
| B5 | Batería, cargador, alimentación por USB/AC | Solo niveles crudos PG1 y ADC A4/E4; sin modelo de carga ni de tensión |
| B6 | Audio | PWM1 mono; PWM2 digital sin altavoz asignado |
| B7 | Modos VZ: ICE, cascada TIN/TOUT, TEST de SPI1, B-record | Sin implementar; protegidos o fuera de alcance |

## C. Dependen de una Dana física o de una imagen completa

- NOR U7: marcado y continuidad; no hay volcado completo autenticado de 4/8 MiB.
- Ranuras SD: orientación izquierda/derecha, detección de inserción, polaridad.
- Etapa analógica de audio, óptica y polarización del LCD, J100/RESET/EMUBRK.

## D. Representado y con prueba registrada (no es hueco)

CPU/VZ en las rutas usadas, SDRAM 8/16 MiB, NOR 4/8 MiB, LCD 560×160 1/2/4 bpp, teclado 81/81, lápiz, dos SD en modo SPI, UART1/2, USB host (impresión), RTC y watchdog.

Las pruebas «PASS» citadas son las registradas en T; en Vontar se ha acreditado validación, arranque y la prueba `palm_uk15_keyboard_native.lua` (08:34, rc=0): AlphaWord, escritura, edición y regreso al lanzador.

## Orden sugerido

A1, A2, A4/A3. B1 si se quiere recuperar la función «Send».
