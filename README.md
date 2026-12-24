# Disponibilidad de Guardias

## Estado actual

La aplicación trabaja con 111 instalaciones y 1.096 colaboradores geocodificados. Para la búsqueda operativa se muestran 1.009 guardias y se excluyen cargos administrativos, CCTV y supervisión. Los marcadores de guardias abren su detalle al tocarlos y el mapa usa el estilo minimalista fijo.

Prototipo Flutter para seleccionar una instalación y visualizar colaboradores cercanos dentro de un radio configurable.

## Ejecutar

```bash
flutter pub get
flutter run -d chrome
```

## Prueba actual

La app usa `assets/geo_prueba.json`, generado desde los Excel preparados. Contiene 111 instalaciones y 309 colaboradores con coordenadas utilizables.

El mapa permite buscar instalaciones por nombre, dirección, comuna o código. Las instalaciones se agrupan cuando el mapa está alejado. Al seleccionar una instalación se muestra el radio, los marcadores cercanos y el conteo correspondiente.

La vista actual inicia sin selección. El panel de radio aparece solo al elegir una instalación, incluye accesos rápidos de 1, 2, 5 y 10 km, slider hasta 30 km, animación del círculo y botón para limpiar la selección. Al tocar fuera del mapa también se limpia la selección.

El panel lateral de filtros permite seleccionar múltiples regiones o ciudades/comunas, aplicar el filtro con traslado animado del mapa y restaurar la posición anterior al limpiar los filtros.

## Documentación

Consulta [`ESTADO_Y_OBJETIVO.md`](ESTADO_Y_OBJETIVO.md) para el detalle de los archivos, cifras actuales y pendientes del proyecto.
