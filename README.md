# Medidor

**Un monitor del sistema para la barra de menús del Mac, hecho con IA en una tarde. Y tú también puedes hacerte el tuyo.**

![La barra de menús con Medidor](docs/img/barra.png)

Medidor enseña lo que pasa dentro de tu Mac sin abrir nada: CPU, memoria, temperatura y red en la barra de menús, y un panel con el detalle al pulsar.

<img src="docs/img/panel.png" alt="El panel de Medidor" width="360">

- **CPU:** uso total y por núcleo, gráfica del último minuto y carga media.
- **GPU** y **batería** (carga, si está enchufado y tiempo restante).
- **Temperatura:** CPU, GPU, SSD y batería, y la velocidad de los ventiladores.
- **Memoria:** cuánto usan las apps, la presión de memoria y la swap.
- **Red y disco:** velocidad de subida y bajada, espacio libre, lectura y escritura.
- **Procesos** que más gastan en este momento.
- **Ajustes:** qué sale en la barra, cada cuánto se actualiza y si se abre al iniciar sesión.

Funciona en cualquier Mac con Apple Silicon (M1 o posterior) y macOS 14 o superior. **No se conecta a internet, no guarda nada y no pide permisos.**

> No pretende competir con los monitores que tienen veinte módulos. Es pequeño (unas 1.500 líneas), se entiende de principio a fin y está pensado para que veas que algo así lo puede hacer cualquiera.

---

## Instalarlo

Elige la forma que prefieras.

### 1. Con una línea en la Terminal (la más rápida)

Abre la app **Terminal**, pega esto y pulsa Intro:

```sh
curl -fsSL https://raw.githubusercontent.com/aluisbanon/medidor/v0.1.1/instalar.sh | bash
```

Descarga la versión 0.1.1, comprueba que es exactamente la publicada (por su huella SHA-256), la copia a tu carpeta `Aplicaciones` y la abre. No pide contraseña. Si prefieres mirar antes qué hace, [lee `instalar.sh`](instalar.sh): está comentado paso a paso.

Para quitarlo: la misma línea terminada en `| bash -s -- --desinstalar`.

### 2. Descargando el `.dmg`

1. Descarga `Medidor.dmg` de la [última versión](https://github.com/aluisbanon/medidor/releases/latest).
2. Ábrelo y arrastra **Medidor** a **Aplicaciones**.
3. La primera vez macOS dirá que no puede comprobar el desarrollador. Es porque Medidor no está firmado con una cuenta de pago de Apple. Ve a **Ajustes del Sistema → Privacidad y seguridad**, baja hasta el aviso de Medidor y pulsa **Abrir igualmente**.

### 3. Compilándolo tú

Necesitas las herramientas de desarrollo de Apple (gratis). Si no las tienes, en la Terminal: `xcode-select --install`.

```sh
git clone https://github.com/aluisbanon/medidor.git
cd medidor
./build.sh install
```

---

## Hazlo tú: cómo se hizo

Medidor se construyó conversando con [Claude Code](https://claude.com/claude-code), un asistente de programación que trabaja en la Terminal de tu Mac. No hizo falta saber Swift: hizo falta saber **qué querías** y **probarlo**.

### Lo que necesitas

- Un Mac con Apple Silicon.
- Claude Code (o un asistente parecido).
- Las herramientas de desarrollo de Apple: `xcode-select --install`.

### Las peticiones, en orden

Estas fueron, más o menos con estas palabras, las peticiones que dieron forma a Medidor. Puedes seguirlas tal cual o cambiarlas a tu gusto.

1. **«Me gustaría tener un visualizador parecido a iStat Menus, hecho aquí con Claude Code.»**
   Salió la primera versión en una sesión: barra de menús con CPU, memoria y red, y un panel con el detalle. Compiló a la primera.
2. **«Me gustaría tener la temperatura, es una de las cosas que echo de menos.»**
   Apple no ofrece la temperatura de forma oficial. Claude leyó los más de 2.000 valores del chip que vigila sensores y ventiladores (el SMC) y eligió los de CPU, GPU, SSD y batería. De paso aparecieron los ventiladores.
3. **«Quiero que funcione en todos los chips, del M1 al M6, también Pro y Max.»**
   No existe una lista oficial de sensores y las que hay en internet se contradicen. La solución: una tabla propia recopilada de varias fuentes, que además se comprueba en cada Mac, y si un chip no está en la tabla, la app busca los sensores sola. Detalle en [docs/sensores.md](docs/sensores.md).
4. **«Pruébalo en el otro Mac.»**
   En un MacBook Air M1 los sensores se llamaban distinto que en el M1 Max: la CPU marcaba hasta 20 °C de más y la GPU no salía. Se corrigió en un rato. **Lección: prueba siempre en más de un equipo.**
5. **«Hazlo autoinstalable, además de que la gente pueda montarlo.»** y **«Haz una auditoría de seguridad.»**
   Salieron el instalador de una línea y el `.dmg`, y la auditoría encontró cuatro problemas que se corrigieron antes de publicar (están en el historial del proyecto).

### Lo que falló por el camino (y está bien que falle)

- **La app se colgaba al cambiar los ajustes.** SwiftUI dibujaba la barra dentro de otro dibujo. Se arregló aplazando el redibujado.
- **Los sensores del M1 normal no eran los del M1 Max.** Se descubrió probando en otro Mac, no leyendo.
- **El instalador tenía un error de una sola letra.** Unos puntos suspensivos pegados a una variable. Lo encontró una prueba antes de publicarlo.

Equivocarse y corregir forma parte del proceso. La IA no acierta siempre; lo que cambia es lo rápido que se arregla cuando pruebas y le cuentas lo que ves.

### Si tu Mac no sale bien

Ejecuta esto en la Terminal:

```sh
~/Applications/Medidor.app/Contents/MacOS/Medidor --sensors
```

Te dice qué sensores ha elegido y lista todos los que tiene tu Mac. Pásale el resultado a tu asistente («adapta la tabla de sensores de Medidor a mi chip») o [abre una incidencia](https://github.com/aluisbanon/medidor/issues) con él.

---

## Cómo funciona por dentro

| Qué | De dónde sale |
|---|---|
| CPU, memoria, red | Funciones estándar de macOS (`host_processor_info`, `host_statistics64`, `getifaddrs`) |
| GPU, disco, batería | IOKit, el sistema de macOS para hablar con el hardware |
| Temperaturas y ventiladores | El SMC y los sensores HID del chip (solo lectura), en `Sources/CSensors` |
| Procesos | `/bin/ps`, que viene con macOS |

```
Sources/Medidor/    la app (SwiftUI): barra, panel, lecturas
Sources/CSensors/   lectura de sensores en C
docs/sensores.md    la tabla de sensores por chip y cómo se eligen
build.sh            compila la app y prepara el .zip y el .dmg
instalar.sh         el instalador de una línea
```

Las temperaturas usan interfaces que Apple no documenta. Medidor solo lee (nunca escribe en el SMC) y no necesita permisos, pero una actualización de macOS podría cambiarlas.

## Seguridad y privacidad

- Medidor **no se conecta a internet** y no envía nada a ningún sitio.
- El instalador comprueba la huella SHA-256 del `.zip` antes de instalar y no hace nada si la descarga se corta.
- La app lleva una firma local, no la firma de pago de Apple. Por eso el `.dmg` necesita el paso de «Abrir igualmente».
- ¿Has encontrado un problema de seguridad? Escribe a hola@aluisbanon.com antes de publicarlo.

## Licencia

[MIT](LICENSE). Úsalo, cámbialo y compártelo.

Hecho por [@aluisbanon](https://aluisbanon.com) con Claude Code.
