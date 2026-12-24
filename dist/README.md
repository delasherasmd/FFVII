# Addons en español para WoW Forever y Classic Era

Seis addons gratis, en español. Cada uno se baja con un clic y se instala copiando una carpeta.

También está como PDF, con dibujos de cada addon y los botones de descarga: [GuiaAddons.pdf](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/GuiaAddons.pdf).

| Addon | Para qué sirve | Juego | Comando | Bajar |
|---|---|---|---|---|
| **Questie Relevancia** | Ordena tus misiones por puntaje de 0 a 100 y evalúa tu equipo. Necesita **Questie**. | Forever y Era | `/qr` | [QuestieRelevancia.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/QuestieRelevancia.zip) |
| **Mana Druida** | Barra de maná del druida, también en oso y gato, con cuántos cambios de forma te alcanzan. | Forever y Era | `/mana` | [ManaDruida.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/ManaDruida.zip) |
| **Pendientes** | Una lista de cosas para hacer: escribís, tildás y borrás. | Forever y Era | `/lista` | [Pendientes.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/Pendientes.zip) |
| **Barra Libre** | Barras propias para pociones, objetos y hechizos, con teclas del teclado, aunque juegues con mando. | Forever y Era | `/barra` | [BarraLibre.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/BarraLibre.zip) |
| **Modo Foto** | Capturas sin interfaz, con temporizador y control de cámara. | Forever y Era | `/foto` | [ModoFoto.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/ModoFoto.zip) |
| **Gráficos al Máximo** | Pone los gráficos al máximo que aguanta tu placa y baja solo lo justo para llegar a los FPS que quieras. | Solo Forever | `/graficos` | [GraficosMax.zip](https://github.com/delasherasmd/FFVII/raw/claude/eager-feynman-huczc9/dist/GraficosMax.zip) |

## Cómo instalarlos

1. **Bajá el zip** del addon con el link de la tabla.
2. **Cerrá el juego** del todo.
3. **Abrí la carpeta del juego:** en Battle.net elegí la versión (WoW Forever o Classic Era), tocá el **engranaje** al lado de **Jugar** y elegí **Mostrar en el Explorador**.
4. Entrá a la carpeta de esa versión, si la ves: `_forever_` para Forever o `_classic_era_` para Era. Después entrá a **Interface** y a **AddOns**. Si no existen, crealas con esos nombres.
5. **Abrí el zip** y arrastrá la carpeta del addon (por ejemplo `ManaDruida`) adentro de **AddOns**. Copiá la carpeta, no el zip entero.
6. **Abrí el juego.** En la pantalla de personajes tocá **AddOns** y fijate que el addon esté tildado.

Tiene que quedar así:

```
World of Warcraft
└─ _forever_            (o _classic_era_)
   └─ Interface
      └─ AddOns
         └─ ManaDruida
            ├─ ManaDruida.toc
            ├─ ManaDruida_Forever.toc
            ├─ ManaDruida_Vanilla.toc
            └─ ManaDruida.lua
```

Cada zip trae un archivo **COMO INSTALAR.txt** con estos mismos pasos y los comandos del addon.

## Si no aparece

- **No figura en la lista de AddOns:** la carpeta no quedó donde la lee el juego. Revisá que esté adentro de `Interface\AddOns` de la versión correcta (Forever y Era tienen cada una la suya), y que los archivos `.toc` estén sueltos adentro de la carpeta del addon. Si quedó una carpeta adentro de otra (`AddOns\ManaDruida\ManaDruida\...`), subila un nivel.
- **Figura, pero dice "desactualizado" (out of date):** arriba de la lista de AddOns tildá **Load out of date AddOns**.
- **Lo copiaste con el juego abierto:** cerralo del todo y abrilo de nuevo. `/reload` no alcanza para un addon nuevo.
- **Para confirmar que cargó:** escribí su comando en el chat (por ejemplo `/mana`). Si contesta, está funcionando.

## Cada addon, en corto

### Questie Relevancia (`/qr`)
Necesita **Questie** instalado (con su base QuestieDB, que viene en el mismo paquete). Pone un puntaje de 0 a 100 delante de cada misión en la barra de seguimiento de Questie y las ordena por relevancia: historia, experiencia, oro, equipo, mazmorras y misiones de clase. La ventana (botón del libro en el minimapa o `/qr`) tiene pestañas con tus misiones, las recomendadas, por nivel, mazmorras y equipo, y una de **Estadísticas** que evalúa tu equipo según tu rama de talentos y rol. El filtro **Zona** agrupa las misiones por zona, y cada zona se abre y se cierra como en Questie.

### Mana Druida (`/mana`)
Solo para druidas. Una barra de maná con borde dorado que aparece en el medio de la pantalla y se arrastra con el mouse. El número de la derecha dice cuántos cambios de forma te alcanzan para el *powershifting*: dorado si te alcanza, rojo si no. La raya dorada marca lo que cuesta un cambio. `/mana fijar` la deja quieta, `/mana formas` la muestra solo en oso y gato y `/mana tamaño 1.3` la agranda.

### Pendientes (`/lista`)
`/lista` abre la ventana. Escribís arriba y apretás Enter, tildás lo que hiciste y borrás con la cruz. Se reordena arrastrando las rayitas de la izquierda. `/lista comprar flechas` agrega algo sin abrir la ventana. Cada personaje tiene su propia lista. Para abrirla con una tecla: Options > Keybindings > AddOns > Pendientes.

### Barra Libre (`/barra`)
Hasta 6 barras propias, horizontales o verticales, para lo que usás de vez en cuando. Arrastrá objetos, hechizos o macros a los botones, o usá `/barra auto` para llenarlas con lo que tenés en las bolsas. `/barra teclas` te deja asignar teclas del teclado. Funciona aunque juegues con mando (modo mando o ConsolePort). También trae la barra especial de tu clase: tótems del chamán, mascota del cazador y del brujo, y posturas y formas.

### Modo Foto (`/foto`)
Un botón con un catalejo arriba a la derecha. **Clic:** saca la foto sin nada de interfaz. **Clic derecho:** lo mismo con 3 segundos de cuenta regresiva. **Ctrl+clic:** entra al modo foto, donde **Impr Pant** saca fotos y **Esc** sale. En el modo foto aparece un control de cámara para correrla a un costado, inclinarla y alejarla, y ese control nunca sale en la foto.

### Gráficos al Máximo (`/graficos`, solo Forever)
Parate en un lugar tranquilo, escribí `/graficos` y quedate quieto. Pone todo al máximo que acepta tu placa, mide los FPS y baja de a una las opciones más pesadas hasta llegar al objetivo (60 FPS de fábrica). `/graficos objetivo 144` cambia el objetivo y `/graficos deshacer` vuelve a lo que tenías antes.
