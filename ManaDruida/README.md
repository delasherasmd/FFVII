# Mana Druida

Addon para **WoW Forever** y **WoW Classic Era**. Cuando tu druida está en **forma de oso o de gato**, el retrato muestra furia o energía y el maná desaparece. Mana Druida te deja una **barra de maná accesoria** siempre a la vista, con el maná real del juego.

## Qué muestra

- **La barra de maná** con el número: por ejemplo `1520 / 2400`. Se actualiza diez veces por segundo.
- **Cuántos cambios de forma te alcanzan**: el número a la derecha de la barra, por ejemplo `3`. Transformado, cuenta con lo que cuesta volver a entrar en esa forma; en forma normal, con la más barata entre gato y oso. Es lo que necesitás para el *powershifting*: salir y volver a entrar en la forma para recargar energía o furia. En dorado si te alcanza para al menos uno; en rojo si no te alcanza para ninguno (`0`).
- **Una raya dorada** sobre la barra: marca lo que cuesta un cambio de forma. Si el maná está a la derecha de la raya, podés cambiar.
- **Un borde fino dorado**, con las puntas redondeadas. Se ilumina cuando pasás el mouse y más cuando la arrastrás. La parte vacía se ve azul oscuro y una punta brillante marca dónde termina tu maná.

El costo lo pide al juego, así que tiene en cuenta los talentos que lo bajan. Si el juego no lo da, lo lee del cartel del hechizo. En combate, si el juego lo esconde, usa el último que leyó. Con `/mana costo` ves cuánto cuesta cada forma; si el número no aparece, ese comando dice por qué.

En Forever el juego no deja que los addons lean tu maná actual, ni siquiera fuera de combate. Por eso, ahí el addon no hace la cuenta él mismo: le pasa al juego una "escalera" (cuánto maná hace falta para 1, 2, 3 cambios...) y el juego muestra el resultado en la barra. Si el número no se puede mostrar, aparece un `?` gris; pasando el mouse por la barra te dice por qué.

## Dónde y cuándo aparece

- **Al principio, en el medio de la pantalla**, un poco más abajo que tu personaje. **Arrastrala con el mouse** adonde quieras; el lugar queda guardado.
- **Se ve siempre con el druida**, en cualquier forma. Con `/mana formas` aparece solo en oso y gato.
- **Muerto:** no se ve.
- **Otras clases:** el addon no hace nada.
- **Al entrar** avisa en el chat: "Mana Druida: 1.1.5 lista". Si no ves ese mensaje con un druida, el addon no cargó: revisá que esté tildado en AddOns.

## Comandos

| Comando | Qué hace |
|---|---|
| `/mana` | Ayuda. |
| `/mana fijar` | La deja quieta y que no reciba clics, así no estorba. Otra vez para soltarla. |
| `/mana formas` | Mostrarla solo en oso y gato, o siempre. |
| `/mana tamaño 1.3` | Más grande o más chica, de 0.5 a 2.5. |
| `/mana reiniciar` | Vuelve al medio de la pantalla, con el tamaño de siempre. |
| `/mana costo` | Cuánto cuesta cada forma, para revisar si el número no aparece. |

## Instalación

Copiá la carpeta `ManaDruida` a `World of Warcraft\<versión>\Interface\AddOns\`. Las versiones son `_forever_` y `_classic_era_`. Si el juego estaba abierto, cerralo del todo y abrilo de nuevo.

## Notas

- En Forever, el cliente moderno puede esconder algunos números durante el combate. Si pasa, la barra se sigue moviendo y los números vuelven en cuanto el juego los deja leer.
- Si venías de la 1.0, la barra vuelve una vez al medio de la pantalla.

Adentro de la carpeta `ManaDruida` hay tres archivos de arranque, como en Questie: `ManaDruida_Forever.toc` para Forever, `ManaDruida_Vanilla.toc` para Classic Era y `ManaDruida.toc` de respaldo. Si en la lista de AddOns no la ves, escribí su nombre en el buscador de arriba.
