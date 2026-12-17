import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_animations/flutter_map_animations.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const DisponibilidadGuardiasApp());
}

class DisponibilidadGuardiasApp extends StatelessWidget {
  const DisponibilidadGuardiasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PrototipoMapaScreen(),
    );
  }
}

class PrototipoMapaScreen extends StatefulWidget {
  const PrototipoMapaScreen({super.key});

  @override
  State<PrototipoMapaScreen> createState() => _PrototipoMapaScreenState();
}

class _PrototipoMapaScreenState extends State<PrototipoMapaScreen>
    with TickerProviderStateMixin {
  static const String _mapTilerKey = '3PoaU95tAoURz7AH7a8W';
  static const LatLng _centroInicial = LatLng(-33.5106, -70.7573);

  late final AnimatedMapController _animatedMapController;
  final TextEditingController _busquedaController = TextEditingController();
  final FocusNode _focusBusqueda = FocusNode();
  final http.Client _httpClient = http.Client();

  final Map<String, String> _mapasDisponibles = {
    'Google': 'streets-v2',
    'Uber Moderno': 'bright-v2',
    'Minimalista Uber': 'dataviz-light',
    'Nocturno': 'streets-v2-dark',
  };

  late String _nombreEstiloActual;
  Timer? _debounce;
  List<Map<String, dynamic>> _resultadosBusqueda = [];
  bool _buscando = false;
  bool _busquedaRealizada = false;
  String _fuenteBusqueda = 'Photon (actual)';
  List<Map<String, dynamic>>? _muestraOverture;
  LatLng? _destinoBuscado;
  String? _nombreDestinoBuscado;
  int _solicitudBusqueda = 0;

  @override
  void initState() {
    super.initState();
    _nombreEstiloActual = _mapasDisponibles.keys.first;
    _animatedMapController = AnimatedMapController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      cancelPreviousAnimations: true,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _httpClient.close();
    _busquedaController.dispose();
    _focusBusqueda.dispose();
    _animatedMapController.dispose();
    super.dispose();
  }

  String _construirUrlTiles(String mapId) {
    final uri = Uri.https(
      'api.maptiler.com',
      '/maps/$mapId/256/{z}/{x}/{y}@2x.png',
      {'key': _mapTilerKey},
    );
    return Uri.decodeFull(uri.toString());
  }

  void _moverCamaraFluida(LatLng destino, double zoomObjetivo) {
    _animatedMapController.animateTo(
      dest: destino,
      zoom: zoomObjetivo,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      cancelPreviousAnimations: true,
    );
  }

  void _alEscribirBusqueda(String texto) {
    _debounce?.cancel();
    _solicitudBusqueda++;

    final consulta = texto.trim();
    _busquedaRealizada = false;
    if (consulta.length < 2) {
      setState(() {
        _resultadosBusqueda = [];
        _buscando = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (_fuenteBusqueda == 'Overture (muestra local)') {
        _buscarEnMuestraOverture(consulta);
      } else {
        _buscarConPhoton(consulta);
      }
    });
  }

  Future<void> _buscarEnMuestraOverture(String consulta) async {
    final solicitudActual = ++_solicitudBusqueda;
    setState(() {
      _buscando = true;
      _busquedaRealizada = false;
    });

    try {
      _muestraOverture ??=
          ((jsonDecode(
                    await rootBundle.loadString(
                      'assets/overture_test_addresses.json',
                    ),
                  )
                  as List<dynamic>))
              .whereType<Map<String, dynamic>>()
              .toList();
      if (!mounted || solicitudActual != _solicitudBusqueda) return;

      final palabras = _normalizarTexto(consulta)
          .split(' ')
          .where(
            (palabra) =>
                palabra.isNotEmpty && palabra != 'av' && palabra != 'avenida',
          )
          .toSet();
      final resultados = _muestraOverture!
          .where((direccion) {
            final texto = _normalizarTexto(
              [
                direccion['number'],
                direccion['street'],
                direccion['city'],
                ...(direccion['admin'] as List<dynamic>? ?? []),
                'Chile',
              ].whereType<Object>().join(' '),
            );
            return palabras.isNotEmpty && palabras.every(texto.contains);
          })
          .map((direccion) {
            final niveles = direccion['admin'] as List<dynamic>? ?? [];
            final comuna = niveles.isEmpty ? null : niveles.last;
            final nombre = [
              '${direccion['street']} ${direccion['number']}',
              if (comuna != null) comuna,
              'Chile',
            ].join(', ');
            return <String, dynamic>{
              'nombre': nombre,
              'lat': (direccion['lat'] as num).toDouble(),
              'lng': (direccion['lng'] as num).toDouble(),
            };
          })
          .toList();

      setState(() {
        _resultadosBusqueda = resultados;
        _busquedaRealizada = true;
      });
    } catch (_) {
      if (mounted && solicitudActual == _solicitudBusqueda) {
        setState(() {
          _resultadosBusqueda = [];
          _busquedaRealizada = true;
        });
      }
    } finally {
      if (mounted && solicitudActual == _solicitudBusqueda) {
        setState(() => _buscando = false);
      }
    }
  }

  String _normalizarTexto(String texto) {
    const equivalencias = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    var normalizado = texto.toLowerCase();
    equivalencias.forEach((original, reemplazo) {
      normalizado = normalizado.replaceAll(original, reemplazo);
    });
    return normalizado
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<void> _buscarConPhoton(String consulta) async {
    final solicitudActual = ++_solicitudBusqueda;
    if (!mounted) return;
    setState(() => _buscando = true);

    try {
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': consulta,
        'limit': '10',
      });
      final respuesta = await _httpClient.get(uri);
      if (!mounted || solicitudActual != _solicitudBusqueda) return;

      if (respuesta.statusCode != 200) {
        setState(() {
          _resultadosBusqueda = [];
          _busquedaRealizada = true;
        });
        return;
      }

      final data = jsonDecode(respuesta.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>? ?? [];
      final resultados = <Map<String, dynamic>>[];

      for (final feature in features) {
        if (feature is! Map<String, dynamic>) continue;
        final geometry = feature['geometry'];
        if (geometry is! Map<String, dynamic>) continue;
        final coordenadas = geometry['coordinates'];
        if (coordenadas is! List || coordenadas.length < 2) continue;
        final longitud = coordenadas[0];
        final latitud = coordenadas[1];
        if (longitud is! num || latitud is! num) continue;

        final properties = feature['properties'];
        if (properties is! Map<String, dynamic>) continue;
        final partes = <String>[];
        final numero = properties['housenumber']?.toString();
        final calle = properties['street']?.toString();
        final nombreLugar = properties['name']?.toString();
        if (numero != null && numero.isNotEmpty) partes.add(numero);
        if (calle != null && calle.isNotEmpty) {
          partes.add(calle);
        } else if (nombreLugar != null && nombreLugar.isNotEmpty) {
          partes.add(nombreLugar);
        }
        for (final clave in [
          'district',
          'city',
          'county',
          'state',
          'country',
        ]) {
          final valor = properties[clave]?.toString();
          if (valor != null && valor.isNotEmpty && !partes.contains(valor)) {
            partes.add(valor);
          }
        }
        final nombre = partes.isEmpty
            ? properties['label']?.toString() ?? consulta
            : partes.join(', ');
        resultados.add({
          'nombre': nombre,
          'lat': latitud.toDouble(),
          'lng': longitud.toDouble(),
        });
      }

      setState(() {
        _resultadosBusqueda = resultados;
        _busquedaRealizada = true;
      });
    } catch (_) {
      if (mounted && solicitudActual == _solicitudBusqueda) {
        setState(() {
          _resultadosBusqueda = [];
          _busquedaRealizada = true;
        });
      }
    } finally {
      if (mounted && solicitudActual == _solicitudBusqueda) {
        setState(() => _buscando = false);
      }
    }
  }

  void _seleccionarDireccion(Map<String, dynamic> lugar) {
    final nuevoPunto = LatLng(lugar['lat'] as double, lugar['lng'] as double);
    _debounce?.cancel();
    _solicitudBusqueda++;
    _focusBusqueda.unfocus();

    setState(() {
      _destinoBuscado = nuevoPunto;
      _nombreDestinoBuscado = lugar['nombre'] as String;
      _busquedaController.text = _nombreDestinoBuscado!;
      _resultadosBusqueda = [];
      _buscando = false;
      _busquedaRealizada = false;
    });
    _moverCamaraFluida(nuevoPunto, 17.0);
  }

  void _limpiarBusqueda() {
    _debounce?.cancel();
    _solicitudBusqueda++;
    _busquedaController.clear();
    setState(() {
      _resultadosBusqueda = [];
      _buscando = false;
      _busquedaRealizada = false;
      _destinoBuscado = null;
      _nombreDestinoBuscado = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mapIdActual = _mapasDisponibles[_nombreEstiloActual]!;
    final urlTilesActual = _construirUrlTiles(mapIdActual);

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _animatedMapController.mapController,
            options: MapOptions(
              initialCenter: _centroInicial,
              initialZoom: 15.5,
              maxZoom: 20,
              onTap: (_, __) {
                _focusBusqueda.unfocus();
                if (_resultadosBusqueda.isNotEmpty) {
                  setState(() => _resultadosBusqueda = []);
                }
              },
            ),
            children: [
              TileLayer(
                key: ValueKey(urlTilesActual),
                urlTemplate: urlTilesActual,
                tileSize: 256,
                retinaMode: true,
                userAgentPackageName: 'com.disponibilidad.guardias',
              ),
              MarkerLayer(
                markers: [
                  _crearMarcadorGuardia(
                    punto: _centroInicial,
                    nombre: 'Guardia Plaza Maipú',
                    disponible: true,
                  ),
                  _crearMarcadorGuardia(
                    punto: const LatLng(-33.5082, -70.7545),
                    nombre: 'Guardia Pajaritos',
                    disponible: true,
                  ),
                  _crearMarcadorGuardia(
                    punto: const LatLng(-33.4535, -70.5982),
                    nombre: 'Guardia Plaza Ñuñoa',
                    disponible: true,
                  ),
                  if (_destinoBuscado != null)
                    Marker(
                      point: _destinoBuscado!,
                      width: 160,
                      height: 75,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _nombreDestinoBuscado ?? 'Destino',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.location_on,
                            color: Colors.black87,
                            size: 38,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 14),
                            const Icon(Icons.search, color: Colors.black87),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _busquedaController,
                                focusNode: _focusBusqueda,
                                onChanged: _alEscribirBusqueda,
                                decoration: const InputDecoration(
                                  hintText: 'Buscar dirección en Chile...',
                                  border: InputBorder.none,
                                  hintStyle: TextStyle(fontSize: 15),
                                ),
                              ),
                            ),
                            if (_buscando)
                              const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.black87,
                                  ),
                                ),
                              )
                            else if (_busquedaController.text.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                onPressed: _limpiarBusqueda,
                              ),
                            Container(
                              height: 24,
                              width: 1,
                              color: Colors.grey.shade300,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: DropdownButton<String>(
                                value: _nombreEstiloActual,
                                underline: const SizedBox(),
                                icon: const Icon(
                                  Icons.layers_outlined,
                                  size: 20,
                                  color: Colors.black87,
                                ),
                                onChanged: (nuevo) {
                                  if (nuevo != null) {
                                    setState(() => _nombreEstiloActual = nuevo);
                                  }
                                },
                                items: _mapasDisponibles.keys.map((nombre) {
                                  return DropdownMenuItem<String>(
                                    value: nombre,
                                    child: Text(
                                      nombre.split(' ').first,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 10, 4),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.storage_outlined,
                                size: 16,
                                color: Colors.black54,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Fuente',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                              const Spacer(),
                              DropdownButton<String>(
                                value: _fuenteBusqueda,
                                underline: const SizedBox(),
                                isDense: true,
                                onChanged: (nuevaFuente) {
                                  if (nuevaFuente == null) return;
                                  setState(() {
                                    _fuenteBusqueda = nuevaFuente;
                                    _resultadosBusqueda = [];
                                    _busquedaRealizada = false;
                                  });
                                  if (_busquedaController.text.trim().length >=
                                      2) {
                                    _alEscribirBusqueda(
                                      _busquedaController.text,
                                    );
                                  }
                                },
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Photon (actual)',
                                    child: Text('Photon (actual)'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Overture (muestra local)',
                                    child: Text('Overture (muestra local)'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_resultadosBusqueda.isNotEmpty) ...[
                          const Divider(height: 1),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _resultadosBusqueda.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final lugar = _resultadosBusqueda[index];
                              return ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.location_on_outlined,
                                  color: Colors.black54,
                                ),
                                title: Text(
                                  lugar['nombre'] as String,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                onTap: () => _seleccionarDireccion(lugar),
                              );
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                _fuenteBusqueda == 'Photon (actual)'
                                    ? 'Búsqueda: © OpenStreetMap contributors'
                                    : 'Muestra: Overture Maps · INE Chile (CC BY 4.0)',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_busquedaRealizada &&
                            !_buscando &&
                            _busquedaController.text.trim().length >= 2 &&
                            _resultadosBusqueda.isEmpty) ...[
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              _fuenteBusqueda == 'Overture (muestra local)'
                                  ? 'La prueba local contiene solo dos direcciones. Prueba “Ignacio García Silva 2339” o “Av. Egaña 1481”.'
                                  : 'No encontramos coincidencias. Prueba con el nombre de la calle, número y comuna.',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Marker _crearMarcadorGuardia({
    required LatLng punto,
    required String nombre,
    required bool disponible,
  }) {
    final colorEstado = disponible ? const Color(0xFF00C853) : Colors.grey;

    return Marker(
      point: punto,
      width: 130,
      height: 68,
      child: GestureDetector(
        onTap: () => _moverCamaraFluida(punto, 17.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                nombre,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: colorEstado,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 5,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.shield, color: Colors.white, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
