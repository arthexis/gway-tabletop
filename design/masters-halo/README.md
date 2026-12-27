# Masters of the Art · Estudio 01

![Cuatro variantes](contact.svg)

Abre `index.html` localmente sin servidor. Pasa el cursor o usa Tab y mantén Espacio. Cambia de asiento y ubicación. La prueba simula dos perspectivas en un navegador. Todo su contenido es sintético, inspeccionable en el archivo y ajeno a la partida. No uses datos secretos aquí.

## Composición

La cara final contiene exclusivamente una reproducción autorizada de una obra de dominio público del artista correspondiente. Verificar por separado autor, obra, fuente, derechos de la reproducción y recorte aprobado. La misma marina vectorial original se repite como control visual en este estudio. Los rótulos de artista y obra son ficticios. No se descargaron obras ni se modificó la colección. En producción vincular el ID estable del catálogo con la obra y su crédito, el epíteto, la estación, Poder, habilidades contextuales y texto de efecto y condiciones. El GUID temporal solo localiza la instancia. Nunca deducir identidad por imagen.

Un corte diagonal abre la ficha. El crédito y el título usan la jerarquía de una cartela de museo. El medallón izquierdo, la pestaña derecha y el pie permanecen fuera de los 224 × 320 puntos de pintura. Reservar márgenes y reflujo antes de reducir el texto. Comprobar nombres largos, perspectiva, escala y solapamientos. La versión impresa remite a una guía por identidad.

## Evidencia y límites

[Catálogo de autoría](https://docs.google.com/spreadsheets/d/11lk7fIHP_2KLpYG4Trshqkg8lTac6RMbJFA7aG1OF0M/edit). La revisión encontró 36 borradores sin probar, 72 huecos y ninguna regla general de habilidad estacional en el perfil P6. Los valores de esta lámina vienen solo de [games/masters.json](../../games/masters.json). Su presupuesto numérico no sustituye el texto autoral.

| Estación | Señal monocroma | Fundamento |
| --- | --- | --- |
| Primavera | Brotes ascendentes y círculo abierto al espacio | 27 borradores. Varios de Aries se disparan al invocar. La línea dirige la mirada al título. |
| Verano | Arcos concéntricos y escudo | Los nueve de Cáncer contienen respuestas a desafíos. El escudo destaca Poder. No extrapolar a Leo ni Virgo. |
| Otoño | Dos platillos y rombo | Libra abre la estación. Equilibrio visual provisional. Sin mecánica inferida. |
| Invierno | Crestas quebradas y hexágono | Capricornio abre la estación. Silueta provisional. Sin mecánica inferida. |

## Adaptación futura a TTS

[Eventos](https://api.tabletopsimulator.com/events/) documenta `onObjectHover(player_color, object)` y botones de scripting, sin un evento específico documentado para detectar ALT ni coordenadas fiables del visor ampliado. Conservar ALT nativo. Usar un botón de scripting libre en Masters para mantener el foco explícito sobre el objeto bajo el puntero. Al soltar, cancelar. Para ese modo, pintar una imagen ampliada y halo en el mismo sistema de coordenadas de [Global UI](https://api.tabletopsimulator.com/ui/), con zonas decorativas sin captura de rayos. Object UI está ligada al objeto físico y no garantiza alineación ni privacidad en ALT. Integrar un contenedor reservado en el XML existente, sin reemplazar otras interfaces.

1. Antes de consultar metadatos, comprobar sesión, identidad estable, asiento actual, objeto registrado y visibilidad efectiva. Admitir carta pública visible o mano propia autorizada. Rechazar reversos, mazos, manos ajenas, zonas ocultas, espectadores y estados ambiguos. El ejemplo de mano usa White como propietario de prueba. La pertenencia a un mazo por sí sola no concede acceso.
2. Mantener una referencia por observador y generación de foco. Invalidar al salir, perder foco, voltear, entrar en mano o contenedor, desconectarse o cambiar asiento. Revalidar antes de publicar una respuesta tardía y durante la inspección. Descartar respuestas antiguas.
3. [visibility](https://api.tabletopsimulator.com/ui/attributes/) requiere un color explícito. Vacío permite acceso general. El filtrado gráfico no garantiza confidencialidad del XML replicado. No enviar secretos en XML compartido, chat o tooltips. Deshabilitar inspección de mano real hasta demostrar aislamiento. Sin garantía frente al host.
4. Prueba con dos clientes. Enfocar cartas distintas simultáneamente, intercambiar asiento, probar mano propia y ajena, girar y recoger durante el foco, soltar el botón, comprobar ALT y arrastre normal. Verificar ausencia de información residual y legibilidad en escala de grises. Pendiente en TTS.
