# Guía de geocodificación masiva

## Objetivo

Convertir automáticamente las direcciones de instalaciones y guardias en coordenadas geográficas:

```text
Dirección escrita → latitud y longitud
```

Una vez guardadas esas coordenadas, la aplicación podrá mostrar los puntos en el mapa, buscar guardias dentro de un radio y ordenarlos por distancia sin volver a consultar el geocodificador cada vez.

## Datos disponibles actualmente

El archivo original `Necesidades de Completación de dotación.xlsx` contiene las instalaciones repartidas entre las hojas `RM` y `REGIONES`.

Ya se generaron dos archivos simplificados:

- `instalaciones_extraidas.xlsx`
- `instalaciones_extraidas.csv`

El resultado contiene 111 instalaciones sin duplicados exactos. Se conservaron:

- Código del centro.
- Nombre de la instalación.
- Dirección.
- Comuna.
- Hoja y fila de origen.
- Dirección preparada para buscar, por ejemplo: `Av. Egaña 1481, Peñalolén, Chile`.

El Excel contiene una hoja `REVISAR` para registros sin código, con código `S/N`, con direcciones sin número o con códigos repetidos. Un código faltante no impide obtener coordenadas; dirección y comuna son los campos geográficos importantes.

## Flujo completo

```text
Excel o CSV original
        ↓
Extracción de nombre, dirección y comuna
        ↓
Normalización automática
        ↓
Geocodificación por lotes
        ↓
Validación de coincidencia y precisión
        ↓
Revisión manual de excepciones
        ↓
Coordenadas guardadas en la base de datos
```

## 1. Normalización de direcciones

Antes de consultar un proveedor, un programa debe limpiar automáticamente las direcciones. Por ejemplo:

```text
AVDA. PAJARITOS # 1500  →  Avenida Pajaritos 1500
AV. EGAÑA 1481          →  Avenida Egaña 1481
```

La normalización puede:

- Quitar espacios repetidos.
- Homogeneizar `Av.`, `Avda.` y `Avenida`.
- Homogeneizar `Pje.` y `Pasaje`.
- Separar el número de departamento del número de calle.
- Agregar comuna y país.
- Conservar siempre la dirección original para auditoría.

No se deben corregir automáticamente nombres dudosos ni inventar numeraciones.

## 2. Geocodificación automática por lotes

El proceso no se ejecutará manualmente desde Flutter. Un backend o programa de importación leerá todas las filas y consultará un proveedor de geocodificación.

Ejemplo para 5.000 registros:

```text
Leer 5.000 direcciones
→ dividirlas en lotes admitidos por el proveedor
→ enviar cada lote
→ guardar resultados
→ reintentar errores temporales
→ producir un informe final
```

La propuesta es usar fuentes en cascada:

1. Buscar primero en una copia local de direcciones abiertas, como Overture.
2. Enviar los casos no encontrados a un servicio que permita guardar permanentemente sus resultados.
3. Dejar los casos ambiguos o no encontrados para revisión manual.

Es importante revisar la licencia del proveedor. Una modalidad gratuita puede permitir mostrar una respuesta temporal, pero no necesariamente almacenarla permanentemente en nuestra base.

## 3. Validación de precisión

Que un proveedor entregue coordenadas no significa que sean correctas. Cada respuesta debe compararse con la dirección solicitada.

### Alta confianza

- Coinciden calle, número y comuna.
- El resultado corresponde a un punto de dirección o edificio.
- Puede aceptarse automáticamente.

### Confianza media

- Coinciden calle y comuna, pero el número fue aproximado o interpolado.
- Debe marcarse para revisión, especialmente si hay otra instalación cercana.

### Baja confianza

- Solo coincide la calle o la comuna.
- El resultado corresponde al centro de una comuna o ciudad.
- No debe aceptarse automáticamente como ubicación exacta.

Los tipos de precisión más habituales son:

| Precisión | Significado | Acción recomendada |
|---|---|---|
| Punto de dirección o entrada | Coordenada asociada al domicilio o acceso | Aceptar si todos los campos coinciden |
| Edificio o parcela | Punto dentro del recinto | Aceptar o revisar según el uso |
| Interpolada | Posición estimada entre numeraciones conocidas | Revisar si se necesita mucha exactitud |
| Calle | No se encontró el número | Revisión obligatoria |
| Comuna o ciudad | Solo se encontró el sector general | Rechazar como punto exacto |

Para esta aplicación conviene ser conservador: es mejor dejar una instalación pendiente que ubicarla incorrectamente.

## 4. Revisión de excepciones

No debería revisarse manualmente todo el archivo. Solo se revisan los resultados dudosos.

La futura pantalla administrativa debería mostrar:

```text
Instalación: Local de ejemplo
Dirección original: Avenida Ejemplo 1234, Maipú
Resultado encontrado: Avenida Ejemplo 1200, Maipú
Confianza: Media

[Confirmar] [Buscar otra opción] [Mover pin]
```

Mover el pin permitirá resolver instalaciones nuevas, rurales o desconocidas por los proveedores.

## 5. Datos que deben guardarse

No basta con guardar solamente latitud y longitud. La base debería conservar el origen y estado del resultado:

```text
id
codigo
nombre
direccion_original
direccion_normalizada
comuna
latitud
longitud
proveedor_geocodificacion
precision
confianza
estado_geocodificacion
fecha_geocodificacion
revisado_manualmente
```

Estados sugeridos:

```text
PENDIENTE
CONFIRMADO_AUTOMATICAMENTE
REQUIERE_REVISION
CONFIRMADO_MANUALMENTE
NO_ENCONTRADO
```

Así podremos volver a procesar solo los registros pendientes y saber de dónde salió cada coordenada.

## 6. Carga de guardias

El mismo proceso se aplicará posteriormente al archivo o base de datos de guardias:

```text
Direcciones de guardias
→ normalización
→ geocodificación masiva
→ validación
→ almacenamiento de coordenadas
```

Los guardias no necesitan descargar ni utilizar la aplicación. El sistema trabajará con su domicilio administrativo registrado. Por lo tanto, la cercanía calculada será respecto a ese domicilio, no respecto a la ubicación real del guardia en ese momento.

Los domicilios son datos personales sensibles dentro de la operación. El acceso debe limitarse por roles y la aplicación del supervisor puede mostrar distancia y sector sin exponer la dirección completa cuando no sea necesario.

## 7. Cálculo de guardias cercanos

Cuando instalaciones y guardias tengan coordenadas, la geocodificación termina. Las búsquedas de cercanía se realizan en nuestra propia base de datos.

Se recomienda PostgreSQL con PostGIS. La consulta debe:

1. Obtener las coordenadas de la instalación seleccionada.
2. Considerar únicamente guardias disponibles.
3. Filtrar los guardias dentro del radio solicitado.
4. Ordenarlos desde el más cercano al más lejano.

Ejemplo conceptual:

```sql
SELECT
    g.id,
    g.nombre,
    ST_Distance(g.ubicacion, i.ubicacion) AS distancia_metros
FROM guardias g
JOIN instalaciones i ON i.id = :instalacion_id
WHERE g.disponible = true
  AND ST_DWithin(g.ubicacion, i.ubicacion, :radio_metros)
ORDER BY distancia_metros;
```

Con un índice geoespacial, esta búsqueda puede operar eficientemente con miles de guardias.

## 8. Qué podrá hacer la aplicación

Después de guardar las coordenadas será posible:

- Mostrar instalaciones y guardias como marcadores.
- Seleccionar una instalación.
- Elegir un radio de búsqueda.
- Mostrar únicamente guardias disponibles dentro del radio.
- Ordenarlos por distancia.
- Filtrar por comuna, turno, cargo u otros atributos.
- Detectar instalaciones sin cobertura cercana.

El cálculo inicial será en línea recta. Si en el futuro se requieren kilómetros por carretera o minutos de viaje, se necesitará adicionalmente un servicio de rutas.

## 9. Diferencia entre los componentes

```text
Geocodificador
Dirección → coordenadas
Se usa una vez por dirección o cuando esta cambia.

PostgreSQL/PostGIS
Coordenadas → distancia y filtros
Se usa en cada búsqueda de cercanía.

Proveedor de mapas
Dibuja el fondo de calles y los marcadores
No determina qué guardias están cerca.
```

Cambiar el proveedor del mapa no obliga a geocodificar nuevamente los registros.

## Próximos pasos

1. Probar las 111 instalaciones con una o más fuentes de geocodificación.
2. Medir cuántas obtienen alta, media y baja confianza.
3. Revisar manualmente una muestra para comprobar precisión real.
4. Elegir el proveedor y modalidad que permita almacenamiento permanente.
5. Crear la base PostgreSQL/PostGIS.
6. Importar las coordenadas confirmadas.
7. Reemplazar los marcadores de ejemplo de Flutter por instalaciones reales.
8. Repetir el proceso con el archivo de guardias.
9. Implementar disponibilidad, radio y filtros.

La meta no es que un proveedor encuentre ciegamente el 100 %. La meta es automatizar la gran mayoría, detectar resultados dudosos y revisar manualmente solo las excepciones.
