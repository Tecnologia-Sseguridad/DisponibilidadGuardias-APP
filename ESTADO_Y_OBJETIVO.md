# Disponibilidad de Guardias: objetivo y estado actual

## Actualización de progreso

- `assets/geo_prueba.json` contiene 111 instalaciones y 1.096 colaboradores geocodificados.
- La vista operativa muestra únicamente 1.009 cargos de guardia (`GUARDIA` y `GUARDIA JORNADA PARCIAL`); se excluyen administrativos, CCTV y supervisores.
- Los resultados cercanos respetan simultáneamente el radio y la instalación asignada.
- Los marcadores de guardias son interactivos: al tocarlos centran el mapa y abren el detalle.
- El estilo Minimalista Uber quedó fijo como estilo predeterminado.
- Se redujo la carga de teselas y se limitan los marcadores visibles para mejorar el rendimiento móvil.
- Los modales respetan SafeArea para no quedar ocultos por la barra nativa de Android.

## Objetivo

Consultar instalaciones y encontrar colaboradores cercanos dentro de un radio configurable. La instalación se selecciona desde el buscador y el mapa muestra sus coordenadas, el radio y los colaboradores que tienen coordenadas válidas dentro de ese radio.

## Datos preparados

- `Instalaciones_Ordenados.xlsx`: 111 instalaciones con coordenadas utilizables.
- `Colaboradores_Ordenados.xlsx`: maestro ordenado con datos personales, domicilio, comuna, instalación, cargo y jornada.
- `Colaboradores_Pendientes_Coordenadas.xlsx`: 787 colaboradores que todavía no están asociados a coordenadas válidas.
- `Prueba_Cercania_Coordenadas.xlsx`: resultado de la prueba de distancias entre colaboradores e instalaciones.
- `assets/geo_prueba.json`: datos locales usados por Flutter, con 111 instalaciones y 309 colaboradores ubicados.

## Estado de la app

- Mapa Flutter con estilos de mapa.
- Buscador superior de instalaciones por nombre, dirección, comuna o código.
- Sugerencias con scroll y cierre al tocar fuera.
- Animación de cámara al seleccionar una instalación.
- Agrupación automática de instalaciones cercanas cuando el mapa está alejado.
- Marcador azul para la instalación seleccionada.
- Radio configurable de 1 a 30 km.
- Círculo del radio con animación fluida al cambiar su tamaño.
- Marcadores de colaboradores dentro del radio.
- Conteo de colaboradores encontrados.
- Agrupación automática de instalaciones mediante clusters al alejar el mapa.
- El mapa inicia sin instalación seleccionada ni círculo de radio.
- La selección se puede quitar con la `X` del panel o tocando fuera.
- El radio tiene botones rápidos de 1, 2, 5 y 10 km, además de slider hasta 30 km.
- El zoom se ajusta de forma animada al cambiar la instalación o el radio.
- El círculo del radio se anima al cambiar de tamaño y muestra el radio en la etiqueta de la instalación.
- El buscador muestra sugerencias con scroll y filtra por nombre, dirección, comuna y código.

## Alcance actual

Las distancias son en línea recta usando latitud y longitud. La jornada `4x4`, `5x2`, etc. no determina por sí sola si una persona está disponible en una fecha concreta. Para eso falta importar el rol de turnos, descansos, permisos y ausencias.

La app todavía usa un JSON local. El siguiente paso técnico es reemplazarlo por una base de datos o API con consultas por radio.

## Pendientes

### Estado de la vista actual

- Panel de filtros lateral compacto con diseño blanco y negro.
- Filtros por región/zona, ciudad o comuna y cliente, tipo o código.
- Selección múltiple mediante ventana secundaria con checkboxes.
- Aplicar filtros oculta instalaciones no coincidentes y centra el mapa con animación.
- Limpiar filtros restaura las instalaciones y la posición anterior del mapa.
- Botón para recentrar una instalación y botón para quitar la selección.

### Siguiente trabajo de esta vista

- Mostrar la lista de colaboradores cercanos ordenada por distancia.
- Mejorar la presentación de etiquetas y grupos cuando el mapa está alejado.
- Mostrar estados visuales para filtros activos y cantidad de instalaciones encontradas.

1. Mejorar la presentación visual de marcadores y agrupaciones en esta vista.
2. Añadir filtros visuales de región, comuna, cliente y tipo de instalación.
3. Mostrar una lista ordenada por distancia dentro del panel actual.
4. Completar las coordenadas de los 787 colaboradores pendientes.
5. Incorporar el calendario real de turnos y disponibilidad.
6. Conectar la app a la base de datos real.
7. Diferenciar coordenadas exactas, aproximadas y pendientes.
8. Corregir o eliminar el test antiguo que todavía referencia `MyApp`.
