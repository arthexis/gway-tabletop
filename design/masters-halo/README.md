# Masters of the Art Preview · 108 obras provisionales

Desde la raíz de esta rama con Python 3.11+ y Pillow 10.1–13, usa el archivo de 108 obras y su manifiesto verificado. La carpeta de salida debe ser nueva.

```powershell
py -3 masters_preview.py .\Galeria .\Masters-of-the-Art-108.zip .\manifest.csv
```

Copia solo `Galeria\Masters.json` a una ranura TS_Save_N.json libre en Saves. Mantén intacta la carpeta Galeria. Las rutas son locales y absolutas. Solo para una sesión individual. No cargues de forma aditiva ni publiques el guardado. El ZIP, las imágenes y la selección quedan fuera de Git. La carta 058 conserva la obra de Ingres del Met 459106.

En Games → Saved Games abre **Masters of the Art Preview** desde una sesión nueva. Usa White o Blue con cuenta Steam identificada. Comprueba el dorso geométrico y el contador 108. Sin barajar, saca cuatro cartas y voltéalas en la mesa. Se preparan 001, 028, 058 y 082 al inicio de la lista para comparar las estaciones. Las caras llevan solo pintura recortada a sangre. Una vez estabilizadas, pasa el puntero sobre cada carta para ver la composición entera. Si ya tenías el cursor encima, retíralo y vuelve a entrar o usa Scripting Button 1. Al retirar el puntero debe desaparecer el panel. Prueba también levantar, voltear, guardar en mano y devolver al mazo.

Arriba se muestran autor y obra, a la izquierda Poder, a la derecha estación, signo e ID, abajo disciplina y Efecto. Los títulos muy largos se abrevian. Los valores son sintéticos de P6. No hay habilidades definitivas. El color y los símbolos tienen función visual. El XML incluye referencias a toda la galería y no garantiza confidencialidad frente al host. La prueba visual dentro de TTS es independiente de la validación de archivos y CI.

# Laboratorio TTS · Masters

Desde la raíz del checkout de esta PR, con Python 3.11+ y Pillow 10.1–13, genera una carpeta nueva. El comando rechaza carpetas existentes.

```powershell
py -3 masters_lab.py .\HaloLab1 --pair 1
py -3 masters_lab.py .\HaloLab2 --pair 2
```

Cada carpeta contiene una partida independiente Halo.json y PNG locales. Para probar, usa una sesión vacía de laboratorio. Con el juego cerrado, copia **solo** Halo.json a la carpeta de Saves de TTS con un nombre TS_Save_N.json donde N sea un número libre. No reemplaces ningún archivo. Conserva la carpeta de PNG en su ubicación original. Abre Games → Saved Games y carga Masters Halo Lab 1 (Primavera y Verano) o 2 (Otoño e Invierno). Nunca uses Additive Load ni pegues el script en otra mesa. Los PNG locales son solo para un jugador o asiento compartido (hotseat), según la [guía oficial de importación de TTS](https://kb.tabletopsimulator.com/custom-content/asset-importing/#local-files). El invitado en línea no recibe estos archivos. Replicar rutas locales no es una solución admitida. El generador no sube imágenes.

**Antes de probar gestos con dos clientes**, se requiere una variante independiente con alojamiento aprobado exclusivamente para las imágenes sintéticas, incluidas las referencias de Global XML. Esta variante aún no se distribuye. Desde el cliente invitado sin caché previa, comprueba que se ven las caras y los reversos de las cartas de control. Enfoca luego cada carta pública para comprobar la pintura ampliada, el marco estacional y los textos del panel propio. Confirma que el anfitrión no ve ese panel. Si falta algún recurso, hay errores de carga o el panel aparece en el otro cliente, detén la prueba antes de evaluar manos y gestos.

Ocupa White o Blue en una cuenta Steam identificada. Apunta a una carta visible y mantén pulsado **Scripting Button 1** (revisa su asignación en Controls). Suelta o cambia el puntero para cerrar. ALT sigue siendo el visor nativo. El halo es una ampliación independiente de Global XML con imágenes, texto y medallón alrededor de la marina. Los dos objetos físicos por partida comparten la pintura sintética de control. No llevan texto en la cara. El presupuesto numérico procede del fixture P6 y no define habilidades. No se integra con la mano lógica del motor Custom.lua.

El ensayo usa exclusivamente cartas públicas boca arriba o cartas visibles en la mano física propia, sin otras zonas, scripts ni ocultaciones adicionales. Los paneles nacen inactivos y cada uno restringe su visibilidad a un solo color. Se comprueba la identidad Steam durante el foco. Trata el catálogo sintético y las referencias del XML como datos compartidos. Esto es aislamiento visual, sin confidencialidad ante inspección del XML, host o save. No introducir secretos. Pendiente validar en TTS real los tipos de zona, la asignación de teclas, la carga de assets, el escalado y la transición de asientos con dos clientes. Verificar que Blue no obtiene el panel de White cuando White examina su mano y viceversa, incluso al salir o cambiar de asiento.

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

## Criterios de integración a TTS

[Eventos](https://api.tabletopsimulator.com/events/) documenta `onObjectHover(player_color, object)` y botones de scripting, sin un evento específico documentado para detectar ALT ni coordenadas fiables del visor ampliado. Conservar ALT nativo. Usar un botón de scripting libre en Masters para mantener el foco explícito sobre el objeto bajo el puntero. Al soltar, cancelar. Para ese modo, pintar una imagen ampliada y halo en el mismo sistema de coordenadas de [Global UI](https://api.tabletopsimulator.com/ui/), con zonas decorativas sin captura de rayos. Object UI está ligada al objeto físico y no garantiza alineación ni privacidad en ALT. Integrar un contenedor reservado en el XML existente, sin reemplazar otras interfaces.

1. Antes de consultar metadatos, comprobar sesión, identidad estable, asiento actual, objeto registrado y visibilidad efectiva. Admitir carta pública visible o mano propia autorizada. Rechazar reversos, mazos, manos ajenas, zonas ocultas, espectadores y estados ambiguos. El ejemplo de mano usa White como propietario de prueba. La pertenencia a un mazo por sí sola no concede acceso.
2. Mantener una referencia por observador y generación de foco. Invalidar al salir, perder foco, voltear, entrar en mano o contenedor, desconectarse o cambiar asiento. Revalidar antes de publicar una respuesta tardía y durante la inspección. Descartar respuestas antiguas.
3. [visibility](https://api.tabletopsimulator.com/ui/attributes/) requiere un color explícito. Vacío permite acceso general. El filtrado gráfico no garantiza confidencialidad del XML replicado. No enviar secretos en XML compartido, chat o tooltips. Deshabilitar inspección de mano real hasta demostrar aislamiento. Sin garantía frente al host.
4. Prueba con dos clientes. Enfocar cartas distintas simultáneamente, intercambiar asiento, probar mano propia y ajena, girar y recoger durante el foco, soltar el botón, comprobar ALT y arrastre normal. Verificar ausencia de información residual y legibilidad en escala de grises. Pendiente en TTS.
