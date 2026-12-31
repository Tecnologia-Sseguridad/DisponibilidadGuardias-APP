import 'dart:convert';
import 'filtros.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic>? buscarAsignada(
  Map guardia,
  List<Map<String, dynamic>> catalogo,
) {
  String normal(Object? v) {
    var s = (v ?? '').toString().trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    for (final pair in ['áa', 'ée', 'íi', 'óo', 'úu']) {
      s = s.replaceAll(pair[0], pair[1]);
    }
    return s;
  }

  if (guardia.containsKey('instalacion_id')) {
    final id = guardia['instalacion_id'];
    return id == null ? null : catalogo.where((i) => i['id'] == id).firstOrNull;
  }
  final codigo = normal(guardia['codigo_instalacion']);
  final nombre = normal(
    guardia['instalacion_asignada'] ?? guardia['instalacion'],
  );
  final porCodigo = !['', 's/n', 'sn', 'sin codigo', '-'].contains(codigo);
  if (!porCodigo && nombre.isEmpty) return null;
  final matches = catalogo
      .where(
        (i) => porCodigo
            ? normal(i['codigo_instalacion'] ?? i['codigo']) == codigo
            : normal(i['nombre']) == nombre,
      )
      .toList();
  return matches.length == 1 ? matches.single : null;
}

class GestionRegistrosScreen extends StatefulWidget {
  final String entidad;
  final List<Map<String, dynamic>> instalaciones;
  final Widget Function() capaMapa;
  const GestionRegistrosScreen({
    super.key,
    required this.entidad,
    required this.instalaciones,
    required this.capaMapa,
  });
  @override
  State<GestionRegistrosScreen> createState() => _GestionRegistrosScreenState();
}

class _GestionRegistrosScreenState extends State<GestionRegistrosScreen> {
  final search = TextEditingController();
  List<dynamic> rows = [];
  List<dynamic> allRows = [];
  bool loading = true;
  String estado = 'Activo';
  Filtros aplicados = {};
  String get endpoint {
    final host = kIsWeb
        ? 'localhost'
        : (defaultTargetPlatform == TargetPlatform.android
              ? '10.0.2.2'
              : 'localhost');
    return 'http://$host:8787/api/${widget.entidad}';
  }

  bool get guards => widget.entidad == 'guardias';
  String _rut(String value) {
    final s = value.replaceAll(RegExp(r'[^0-9kK]'), '');
    if (s.length < 2) return value;
    final body = s.substring(0, s.length - 1);
    return '${body.replaceAllMapped(RegExp(r'(?=(\d{3})+$)'), (m) => '.')}-${s.substring(s.length - 1)}';
  }

  String _telefono(String value) {
    final clean = value.trim().replaceFirst(RegExp(r'[.,]0+$'), '');
    final digits = clean.replaceAll(RegExp(r'[\s()+-]'), '');
    final match = RegExp(r'^(?:56)?(\d)(\d{4})(\d{4})$').firstMatch(digits);
    if (match == null) return clean;
    return '+56 ${match[1]} ${match[2]} ${match[3]}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await http.get(Uri.parse('$endpoint?estado=$estado'));
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          allRows = data['resultados'] as List;
          _refiltrar();
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  void _refiltrar() {
    final q = normal(search.text);
    rows = allRows
        .where(
          (r) =>
              coincide(r, aplicados) &&
              [
                guards ? 'nombre_completo' : 'nombre',
                'rut',
                'codigo_instalacion',
                'comuna',
                'direccion',
                'instalacion_asignada',
                'alias',
              ].any((k) => normal('${r[k] ?? ''}').contains(q)),
        )
        .toList();
  }

  Future<void> _filtersProfessional() async {
    final result = await abrirPanel(
      context,
      allRows,
      aplicados,
      guardias: guards,
    );
    if (mounted && result != null)
      setState(() {
        aplicados = result;
        _refiltrar();
      });
  }

  Future<void> _deactivate(Map item) async {
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Desactivar registro'),
            content: const Text('Dejará de aparecer en el mapa.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Desactivar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    await http.delete(Uri.parse('$endpoint/${item['id']}'));
    _load();
  }

  Future<void> _deletePermanently(Map item) async {
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Eliminar definitivamente'),
            content: const Text(
              'Esta acción elimina el registro de la base de datos y no se puede deshacer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    final response = await http.delete(
      Uri.parse('$endpoint/${item['id']}/permanente'),
    );
    if (!mounted) return;
    if (response.statusCode == 200) {
      Navigator.pop(context);
      _load();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          response.statusCode == 200
              ? 'Registro eliminado'
              : 'No se pudo eliminar',
        ),
      ),
    );
  }

  Future<void> _edit(Map item) async {
    final address = TextEditingController(text: '${item['direccion'] ?? ''}');
    final comuna = TextEditingController(text: '${item['comuna'] ?? ''}');
    final instalacion = TextEditingController(
      text: '${item['instalacion_asignada'] ?? ''}',
    );
    final saved =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Editar registro'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: address,
                  decoration: const InputDecoration(labelText: 'Dirección'),
                ),
                TextField(
                  controller: comuna,
                  decoration: const InputDecoration(labelText: 'Comuna'),
                ),
                if (guards)
                  TextField(
                    controller: instalacion,
                    decoration: const InputDecoration(
                      labelText: 'Instalación asignada',
                    ),
                  ),
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancelar'),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Guardar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!saved) return;
    await http.patch(
      Uri.parse('$endpoint/${item['id']}'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'direccion': address.text,
        'comuna': comuna.text,
        if (guards &&
            instalacion.text.trim() !=
                (item['instalacion_asignada'] ?? '')) ...{
          'instalacion_asignada': instalacion.text.trim(),
          'codigo_instalacion': null,
        },
      }),
    );
    _load();
  }

  void _details(Map item) {
    final title = guards ? item['nombre_completo'] : item['nombre'];
    final fields = guards
        ? {
            'RUT': _rut('${item['rut'] ?? ''}'),
            'Teléfono': _telefono('${item['telefono'] ?? ''}'),
            'Jornada': item['jornada'],
            'Instalación asignada':
                item['instalacion_asignada'] ?? 'No registrada',
            'Dirección': item['direccion'],
            'Comuna': item['comuna'],
            'Región': item['region'],
            'Estado': item['estado'],
          }
        : {
            'Código': item['codigo_instalacion'],
            'Dirección': item['direccion'],
            'Comuna': item['comuna'],
            'Región': item['region'],
            'Cliente': item['cliente'],
            'Estado': item['estado'],
          };
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: Colors.transparent,
      builder: (c) => DraggableScrollableSheet(
        initialChildSize: .62,
        maxChildSize: .92,
        builder: (_, controller) => Container(
          padding: EdgeInsets.fromLTRB(
            22,
            12,
            22,
            MediaQuery.of(context).viewPadding.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: controller,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '$title',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              ...fields.entries
                  .where(
                    (e) => e.value != null && '${e.value}'.trim().isNotEmpty,
                  )
                  .map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 15),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 145,
                            child: Text(
                              e.key,
                              style: const TextStyle(color: Colors.black54),
                            ),
                          ),
                          Expanded(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${e.value}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if ((e.key == 'Dirección' ||
                                        e.key.contains('Instalación')) &&
                                    '${e.value}'.trim().toLowerCase() !=
                                        'no registrada')
                                  IconButton(
                                    tooltip: 'Ver en mapa',
                                    onPressed: () => _openRecordMap(
                                      item,
                                      asignada: e.key == 'Instalación asignada',
                                    ),
                                    icon: const Icon(
                                      Icons.map_outlined,
                                      size: 20,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(c);
                        _edit(item);
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(c);
                        _deactivate(item);
                      },
                      icon: const Icon(Icons.block_outlined),
                      label: const Text('Desactivar'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  _deletePermanently(item);
                },
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                label: const Text(
                  'Eliminar definitivamente',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openRecordMap(Map item, {required bool asignada}) {
    final destino = asignada
        ? buscarAsignada(item, widget.instalaciones)
        : item;
    final lat = double.tryParse('${destino?['latitud'] ?? destino?['lat']}');
    final lng = double.tryParse('${destino?['longitud'] ?? destino?['lng']}');
    if (lat == null || lng == null) {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Ubicación no disponible'),
          content: Text(
            destino == null
                ? 'No se pudo identificar una instalación única para “${item['instalacion_asignada']}”. Revisa el nombre o código asignado.'
                : 'Faltan coordenadas para esta ubicación.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
      return;
    }
    final point = LatLng(lat.toDouble(), lng.toDouble());
    final title = guards ? '${item['nombre_completo']}' : '${item['nombre']}';
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog.fullscreen(
        child: SafeArea(
          child: Stack(
            children: [
              FlutterMap(
                options: MapOptions(initialCenter: point, initialZoom: 15),
                children: [
                  widget.capaMapa(),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 48,
                        height: 48,
                        child: const Icon(
                          Icons.location_on,
                          size: 44,
                          color: Colors.deepPurple,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Card(
                  child: ListTile(
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      asignada
                          ? 'Instalación · ${destino?['nombre']}'
                          : guards
                          ? 'Dirección del guardia'
                          : 'Instalación seleccionada',
                    ),
                    trailing: IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(guards ? 'Gestionar guardias' : 'Gestionar instalaciones'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(_refiltrar),
            decoration: InputDecoration(
              hintText: guards
                  ? 'Buscar nombre o RUT'
                  : 'Buscar nombre o código',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${rows.length} registros'),
                    if (aplicados.isNotEmpty)
                      Text(
                        'Filtros: ${resumen(aplicados)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              DropdownButton<String>(
                value: estado,
                items: const [
                  DropdownMenuItem(value: 'Activo', child: Text('Activos')),
                  DropdownMenuItem(value: 'Inactivo', child: Text('Inactivos')),
                  DropdownMenuItem(value: 'todos', child: Text('Todos')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => estado = v);
                    _load();
                  }
                },
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: _filtersProfessional,
                icon: const Icon(Icons.tune_outlined),
                tooltip: 'Filtros',
              ),
            ],
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
              ? const Center(child: Text('No hay registros'))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final item = rows[i] as Map;
                    final title = guards
                        ? item['nombre_completo']
                        : item['nombre'];
                    final id = guards
                        ? item['rut']
                        : item['codigo_instalacion'];
                    return Card(
                      margin: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: Color(0xFFE8E5EA)),
                      ),
                      color: Colors.white,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 7,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFF1EFF4),
                          child: Icon(
                            guards
                                ? Icons.person_outline
                                : Icons.business_outlined,
                            color: Colors.black54,
                            size: 20,
                          ),
                        ),
                        onTap: () => _details(item),
                        title: Text(
                          '$title',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${guards ? _rut('$id') : id}\n${item['direccion'] ?? ''}, ${item['comuna'] ?? ''}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'off') _deactivate(item);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'off',
                              child: Text('Desactivar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}
