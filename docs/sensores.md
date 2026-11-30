# Sensores de temperatura en Apple Silicon

Apple no publica qué sensor es cada clave del SMC (el chip que vigila temperaturas y ventiladores)
y cambia los nombres en cada generación. Esta tabla se ha recopilado cruzando varias fuentes públicas
(monitores de código abierto, el trabajo para llevar Linux a los Mac con Apple Silicon y artículos
técnicos) y está en `Sources/Medidor/Sensors.swift` (`ChipCatalog`).

Como las fuentes no siempre coinciden, Medidor **no se fía de la tabla a ciegas**: al arrancar
comprueba cada clave en tu Mac y solo usa las que existen y dan entre 10 y 120 °C. Si una
generación tiene varios esquemas de nombres, prueba todos y se queda con el que más responde.

Lo aprendido al probarlo en un M1 normal: **no basta con saber la generación**. El M1 normal
nombra sus sensores de forma completamente distinta al M1 Max (grupos de 4 claves `…a/b/x/z`,
donde solo la `a` coincide con la temperatura real; las otras marcan hasta 20 °C de más), y
su GPU está en claves `Th`/`Ts`, no en `Tg`.

## Qué tan segura es cada generación

| Chip | CPU | GPU | Confianza |
|---|---|---|---|
| M1 Pro, M1 Max, M1 Ultra | `Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b` (rendimiento), `Tp09 Tp0T` (eficiencia) | `Tg05 Tg0D Tg0L Tg0T…` | Alta: probado en un M1 Max |
| M1 normal | `Tp2a Tp3a Tp4a Tp5a Tp7a Tp8a Tp9a`, `Te0a Te3a` | `Th1a Ts1a` | Alta: probado en un MacBook Air M1 |
| M2 y variantes | `Tp01 Tp05 Tp09 Tp0D…`, `Te05` | `Tg0f Tg0j Tg0n Tg0r…` | Media: M2 básico comprobado con carga por terceros |
| M3 y variantes | `Tp…` por grupos de núcleos, `Te05 Te0H Te0L Te0S` | `Tg…` | Baja: listas sin pruebas publicadas y fuentes que se contradicen |
| M4 y variantes | `Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e Tp1B Tp1F Tp1R…`, `Te05 Te09 Te0H Te0S` | `Tg…` | Media en CPU (M4 básico comprobado por terceros); baja en GPU |
| M5 y variantes | `Tp00 Tp04 Tp08 Tp0C…` (18 claves), `Te04 Te08 Te0C Te0R` | `Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g` | Baja: sin lecturas reales publicadas |
| M6 y posteriores | — | — | Sin tabla: se detectan solos |

## Las tres capas

1. **Tabla de la generación** (si responde al menos un tercio de sus claves).
2. **Detección automática:** todas las claves `Tp`/`Te` (CPU) y `Tg` (GPU) con valores razonables.
   Si un sensor viene en 4 claves `…a/b/x/z`, solo se usa la `a`. La media sale igual que con
   la tabla; el máximo puede salir más alto porque incluye los puntos más calientes de cada núcleo.
3. **Sensores genéricos** del chip (HID): los de los grupos de núcleos («pACC/eACC MTR») si existen,
   y si no «PMU tdie». No dan GPU, y en algunos chips (M1 Max) marcan bastantes grados menos.

Ventiladores (`F0Ac`, `F0Mn`, `F0Mx`…) y batería (`TB0T`…) usan las mismas claves en todos los Mac.

## Si tu Mac sale mal

```sh
~/Applications/Medidor.app/Contents/MacOS/Medidor --sensors
```

Enseña qué capa usa, qué claves ha elegido y la lista completa. Pásale el resultado a Claude
(«adapta la tabla de Medidor a mi chip») o abre una incidencia con él.
Para probar las otras capas: `MEDIDOR_SENSORES=auto` o `MEDIDOR_SENSORES=generico` delante del comando.
