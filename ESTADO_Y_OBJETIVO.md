# Disponibilidad de Guardias — objetivo y estado

## Qué se busca construir

Una app para consultar instalaciones y guardias disponibles. Al elegir una instalación, el mapa debería centrarse en ella y mostrar los guardias disponibles que estén dentro de un radio configurable.

La información de partida disponible puede ser una dirección escrita. La idea es convertir cada dirección a coordenadas una sola vez, guardar latitud y longitud junto al registro y reutilizar esas coordenadas para mostrar puntos y calcular distancias. Así, abrir una instalación no necesita geocodificar su dirección cada vez.

## Qué tiene hoy el prototipo

- Una pantalla Flutter con mapa, estilos seleccionables y tres marcadores de guardias de ejemplo.
- Un campo de búsqueda con autocompletado de Photon, basado en OpenStreetMap.
- Al seleccionar una sugerencia, se agrega un marcador y el mapa se desplaza con zoom animado.
- Un selector **Fuente** con dos opciones:
  - **Photon (actual):** búsqueda en línea con el servicio público de Photon.
  - **Overture (muestra local):** búsqueda local de prueba sobre dos direcciones extraídas del conjunto de Overture.
- La muestra local está en `assets/overture_test_addresses.json` e incluye:
  - Ignacio García Silva 2339, Maipú.
  - Egaña 1481, Peñalolén. En los datos aparece como “Egaña”, sin el prefijo “Av.”.
- El mapa usa teselas de MapTiler y el paquete `flutter_map`.

## Qué demuestra la prueba de Overture

Se consultó el conjunto abierto de direcciones de Overture y se encontraron las dos direcciones de prueba con coordenadas. La app contiene solo esas dos filas para comparar la experiencia de búsqueda; **no contiene el conjunto completo de Chile**.

La documentación de Overture informa alrededor de 4,2 millones de registros de direcciones para Chile en el conjunto consultado. Esos datos tienen distintas fuentes y calidad; que una dirección esté en el conjunto no garantiza que el punto represente exactamente la puerta del domicilio. El conjunto y sus campos pueden cambiar entre versiones.

## Qué falta para la app final

1. Definir cómo se importarán las direcciones de instalaciones y guardias desde la base de datos o un archivo.
2. Preparar una prueba por lote que intente asociar cada dirección a coordenadas, normalizando abreviaturas y acentos.
3. Guardar el resultado y su nivel de confianza; dejar los casos ambiguos o no encontrados para revisión.
4. Mantener latitud y longitud en los registros para no repetir la búsqueda.
5. Consultar los guardias disponibles dentro del radio de la instalación seleccionada.
6. Reemplazar los marcadores de ejemplo por datos reales de la base de datos.
7. Elegir una fuente de mapas y revisar sus cuotas, atribuciones y condiciones antes de publicar.

## Límites conocidos

- Ningún proveedor garantiza que tenga todas las direcciones o numeraciones.
- Photon público sirve para probar y para un uso razonable; no ofrece garantía de disponibilidad.
- La opción local de Overture está limitada a las dos filas de muestra y no busca en millones de registros dentro del teléfono.
- El prototipo todavía no tiene conexión con la base real, importación masiva, estado real de disponibilidad ni filtro por radio.
- La búsqueda de direcciones y las teselas del mapa son servicios distintos: cambiar el geocodificador no cambia el proveedor de mapas.

## Referencias de datos

- [Guía de direcciones de Overture](https://docs.overturemaps.org/guides/addresses/)
- [Fuentes y licencias de los datos de Overture](https://docs.overturemaps.org/attribution/)
- [Photon, geocodificador de OpenStreetMap](https://github.com/komoot/photon)
