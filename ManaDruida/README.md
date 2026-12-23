# Mana Druida

Addon para **WoW Forever** y **WoW Classic Era**. Cuando tu druida está en **forma de oso o de gato**, el retrato muestra furia o energía y el maná desaparece. Mana Druida te deja una **barra de maná accesoria** a la vista, con el maná real del juego.

## Qué muestra

- **La barra de maná** con el número: por ejemplo `1520 / 2400`. Se actualiza diez veces por segundo.
- **Cuántos cambios de forma te alcanzan**, a la derecha: `3 cambios`. Es lo que necesitás para el *powershifting*: salir y volver a entrar en la forma para recargar energía o furia. En dorado si te alcanza para al menos uno; en rojo si no te alcanza para ninguno (`0 cambios`).
- **Una raya dorada** sobre la barra: marca lo que cuesta un cambio de forma. Si el maná está a la derecha de la raya, podés cambiar.

El costo lo pide al juego para la forma en la que estás, así que tiene en cuenta los talentos que lo bajan.

## Cuándo aparece

- **Oso y gato:** sí.
- **Forma normal, viaje, acuática y lechúcico:** no, porque ahí el maná ya se ve en el retrato.
- **Muerto:** no.
- **Otras clases:** el addon no hace nada.

## Dónde aparece

- **Classic Era:** debajo de la barra de furia o energía del retrato.
- **Forever:** debajo del retrato, para no tapar los puntos de combo.

Si moviste el retrato, la barra lo sigue hasta que la acomodes vos.

## Comandos

| Comando | Qué hace |
|---|---|
| `/mana` | Ayuda. |
| `/mana mover` | Desbloquea la barra: se ve aunque no estés transformado y la arrastrás con el mouse. Otra vez `/mana mover` para dejarla fija. |
| `/mana tamaño 1.3` | Más grande o más chica, de 0.5 a 2.5. |
| `/mana reiniciar` | Vuelve al lugar y tamaño de siempre. |

Fija, la barra **no recibe clics**, así no te estorba al jugar.

## Instalación

Copiá la carpeta `ManaDruida` a `World of Warcraft\<versión>\Interface\AddOns\`. Las versiones son `_forever_` y `_classic_era_`.

## Notas

- En Forever, el cliente moderno puede esconder algunos números durante el combate. Si pasa, la barra se sigue moviendo y el número y los cambios vuelven en cuanto el juego los deja leer.
