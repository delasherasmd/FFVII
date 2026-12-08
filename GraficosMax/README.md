# Gráficos al Máximo (WoW Forever)

Pone WoW Forever al máximo que acepta tu placa de video y después **mide los FPS reales**.
Si no llegan al objetivo (60 de fábrica), baja de a una las opciones más pesadas y
**solo se queda con los cambios que de verdad suben los FPS**. Si te sobra placa, sube la
escala de render para que la imagen se vea más nítida.

Qué acepta tu placa no lo adivina: se lo pregunta al juego, con la misma validación que usa el
menú de gráficos (por eso no prende sombras con trazado de rayos en una placa que no las tiene).

## Cómo se usa

1. Entrá al juego en un lugar tranquilo, mejor al aire libre que en una ciudad llena.
2. Escribí `/graficos`.
3. Quedate quieto, sin mover la cámara ni abrir menús, y con la ventana del juego al frente.
   Tarda entre 15 segundos y unos 4 minutos. En el chat vas viendo qué prueba y cuántos FPS da.
4. Al final te dice con cuántos FPS quedó y qué bajó.

Si entrás en combate o hay una pantalla de carga, se pone en pausa y sigue solo después.
Lo que deja queda guardado en la configuración del juego: no hace falta repetirlo cada vez.

## Comandos

| Comando | Qué hace |
|---|---|
| `/graficos` | Todo al máximo, mide y baja solo lo necesario |
| `/graficos todo` | Todo al máximo que acepta la placa, sin medir ni bajar nada |
| `/graficos objetivo 60` | Los FPS mínimos que querés (por ejemplo 144 si tenés monitor de 144 Hz, o 45 si preferís imagen antes que fluidez) |
| `/graficos rayos` | Permitir o no las sombras con trazado de rayos (si te da cuelgues, apagalas) |
| `/graficos parar` | Corta el ajuste y deja lo que hay en ese momento |
| `/graficos info` | Tu placa, el último ajuste y los valores actuales |
| `/graficos deshacer` | Vuelve a los gráficos que tenías antes de usar el addon |

## Qué pone al máximo

Todo lo que el juego acepta para tu placa, con los nombres del menú en inglés:

- **Graphics Quality** en 10 y cada opción avanzada en su nivel más alto: Shadow Quality,
  Liquid Detail, PBR Liquid Detail, Particle Density, SSAO, Depth Effects, Compute Effects,
  Outline Mode, Texture Resolution, Spell Density, Projected Textures, Secondary Lighting,
  View Distance, Environment Detail y Ground Clutter.
- **Ray Traced Shadows** al máximo si la placa los tiene.
- Suavizado: **CMAA 2** (o lo mejor disponible) más el **MSAA** más alto, con MSAA en el follaje.
- **Texture Filtering** 16x, sombreado variable (VRS) apagado y física del entorno completa.
- **HD Textures** si las tenés descargadas. Si no, te avisa: se bajan desde
  Options > Graphics > HD Textures.
- Las bandas y campos de batalla quedan con la misma calidad.

No toca la resolución, el modo de ventana, el límite de FPS ni la sincronización vertical.

## En qué orden baja

De lo que más FPS cuesta a lo que menos:

1. Sombras con trazado de rayos
2. Iluminación secundaria (Secondary Lighting), lo más pesado de Forever
3. MSAA
4. Sombras, oclusión ambiental (SSAO), efectos de cómputo
5. Distancia de visión, detalle del entorno, vegetación, partículas, agua

Cada cambio se mide. Si no sube los FPS al menos un 4 %, lo vuelve a como estaba.
Si cuatro cambios seguidos no ayudan, deja de probar: en ese caso el límite lo pone el
procesador o el lugar (ciudades, mucha gente), no la placa, y bajar gráficos solo empeora la imagen.

## Bueno saber

- Si tenés un límite de FPS (Max Foreground FPS) más bajo que el objetivo, usa ese límite como objetivo.
- Las ciudades y las bandas grandes tiran más que el campo: si ahí te va justo, probá `/graficos`
  de nuevo en ese lugar o bajá el objetivo.
- Solo para WoW Forever.
