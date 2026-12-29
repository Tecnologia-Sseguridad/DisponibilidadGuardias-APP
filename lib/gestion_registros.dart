import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class GestionRegistrosScreen extends StatefulWidget {
  final String entidad;
  const GestionRegistrosScreen({super.key, required this.entidad});
  @override
  State<GestionRegistrosScreen> createState() => _GestionRegistrosScreenState();
}

class _GestionRegistrosScreenState extends State<GestionRegistrosScreen> {
  final search = TextEditingController();
  List<dynamic> rows = [];
  List<dynamic> allRows = [];
  bool loading = true;
  String estado = 'Activo';
  String activeFilterSummary = '';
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
    final s = value.replaceAll(RegExp(r'[^0-9+]'), '');
    if (s.startsWith('+56')) return s;
    final n = s.replaceFirst(RegExp(r'^0+'), '');
    return n.length == 9
        ? '+56 ${n.substring(0, 1)} ${n.substring(1, 5)} ${n.substring(5)}'
        : n;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await http.get(
        Uri.parse(
          '$endpoint?q=${Uri.encodeQueryComponent(search.text)}&estado=$estado',
        ),
      );
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      if (mounted)
        setState(() {
          allRows = (data['resultados'] as List?) ?? [];
          rows = allRows;
          loading = false;
        });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _filters() async {
    final comuna = TextEditingController();
    final zona = TextEditingController();
    final instalacion = TextEditingController();
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Filtros',
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (c, a, b) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(24),
          ),
          child: SizedBox(
            width: MediaQuery.of(c).size.width.clamp(300, 390),
            height: double.infinity,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(c).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Filtrar registros',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: zona,
                    decoration: const InputDecoration(
                      labelText: 'Región o zona',
                      prefixIcon: Icon(Icons.map_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: comuna,
                    decoration: const InputDecoration(
                      labelText: 'Comuna',
                      prefixIcon: Icon(Icons.location_city_outlined),
                    ),
                  ),
                  if (guards) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: instalacion,
                      decoration: const InputDecoration(
                        labelText: 'Instalación asignada',
                        prefixIcon: Icon(Icons.business_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Sugerencias rápidas',
                    style: Theme.of(c).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children:
                        (allRows
                                .map((r) => '${r['comuna'] ?? ''}')
                                .where((v) => v.trim().isNotEmpty)
                                .toSet()
                                .take(8))
                            .map(
                              (v) => FilterChip(
                                avatar: const Icon(
                                  Icons.check_box_outline_blank,
                                  size: 16,
                                ),
                                label: Text(v),
                                selected: comuna.text == v,
                                onSelected: (_) {
                                  comuna.text = v;
                                },
                              ),
                            )
                            .toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final z = zona.text.toLowerCase(),
                            co = comuna.text.toLowerCase(),
                            ins = instalacion.text.toLowerCase();
                        setState(() {
                          rows = allRows
                              .where(
                                (r) =>
                                    ('${r['region'] ?? ''}'
                                        .toLowerCase()
                                        .contains(z)) &&
                                    ('${r['comuna'] ?? ''}'
                                        .toLowerCase()
                                        .contains(co)) &&
                                    (!guards ||
                                        '${r['instalacion_asignada'] ?? ''}'
                                            .toLowerCase()
                                            .contains(ins)),
                              )
                              .toList();
                        });
                        Navigator.pop(c);
                      },
                      child: const Text('Aplicar filtros'),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => rows = allRows);
                      Navigator.pop(c);
                    },
                    child: const Text('Limpiar filtros'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (c, anim, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }

  Future<void> _filtersProfessional() async {
    final selected = <String, Set<String>>{
      'region': {},
      'comuna': {},
      'instalacion_asignada': {},
    };
    Future<void> pick(String key, String title) async {
      final values =
          allRows
              .map((r) => '${r[key] ?? ''}'.trim())
              .where((v) => v.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final chosen = <String>{...selected[key]!};
      final query = TextEditingController();
      await showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: title,
        pageBuilder: (c, a, b) => Align(
          alignment: Alignment.centerRight,
          child: SafeArea(
            child: Material(
              color: Colors.white,
              child: SizedBox(
                width: MediaQuery.of(c).size.width.clamp(310, 400),
                height: double.infinity,
                child: StatefulBuilder(
                  builder: (c, set) => Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 28),
                      child: AlertDialog(
                        alignment: Alignment.topCenter,
                        insetPadding: EdgeInsets.zero,
                        elevation: 0,
                        backgroundColor: Colors.white,
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title),
                            const SizedBox(height: 4),
                            Text(
                              '${values.length} opciones · ${chosen.length} seleccionadas',
                              style: Theme.of(c).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        content: SizedBox(
                          width: 360,
                          height: MediaQuery.of(c).size.height - 180,
                          child: Column(
                            children: [
                              TextField(
                                controller: query,
                                onChanged: (_) => set(() {}),
                                decoration: InputDecoration(
                                  hintText: 'Buscar opciones…',
                                  prefixIcon: const Icon(Icons.search),
                                  isDense: true,
                                  filled: true,
                                  fillColor: const Color(0xFFF5F3F7),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Expanded(
                                child: ListView(
                                  children: values
                                      .where(
                                        (v) => v.toLowerCase().contains(
                                          query.text.toLowerCase(),
                                        ),
                                      )
                                      .map(
                                        (v) => CheckboxListTile(
                                          value: chosen.contains(v),
                                          title: Text(v),
                                          secondary: CircleAvatar(
                                            radius: 16,
                                            backgroundColor: const Color(
                                              0xFFF1EFF4,
                                            ),
                                            child: Text(
                                              '${allRows.where((r) => '${r[key] ?? ''}'.trim() == v).length}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                          onChanged: (x) {
                                            set(() {
                                              if (x == true) {
                                                chosen.add(v);
                                              } else {
                                                chosen.remove(v);
                                              }
                                            });
                                          },
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Volver'),
                          ),
                          FilledButton(
                            onPressed: () {
                              selected[key] = chosen;
                              Navigator.pop(c);
                            },
                            child: const Text('Aplicar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    StateSetter? panelRefresh;
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Filtros',
      pageBuilder: (c, a, b) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: 360,
            height: double.infinity,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 45, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Filtros',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 24),
                  for (final x in [
                    ['region', 'Región o zona', Icons.map_outlined],
                    ['comuna', 'Comuna', Icons.location_city_outlined],
                    if (guards)
                      [
                        'instalacion_asignada',
                        'Instalación asignada',
                        Icons.business_outlined,
                      ],
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(x[2] as IconData),
                      title: Text(x[1] as String),
                      subtitle: Text(
                        selected[x[0] as String]!.isEmpty
                            ? 'Seleccionar opciones'
                            : '${selected[x[0] as String]!.length} seleccionadas',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await pick(x[0] as String, x[1] as String);
                        panelRefresh?.call(() {});
                      },
                    ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        setState(
                          () => rows = allRows
                              .where(
                                (r) => selected.entries.every(
                                  (e) =>
                                      e.value.isEmpty ||
                                      e.value.contains(
                                        '${r[e.key] ?? ''}'.trim(),
                                      ),
                                ),
                              )
                              .toList(),
                        );
                        activeFilterSummary = selected.entries
                            .where((e) => e.value.isNotEmpty)
                            .map((e) => '${e.value.length} ${e.key}')
                            .join(' · ');
                        setState(() {});
                        Navigator.pop(c);
                      },
                      child: const Text('Aplicar filtros'),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () {
                        setState(() => rows = allRows);
                        Navigator.pop(c);
                      },
                      child: const Text('Limpiar filtros'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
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

  Future<void> _edit(Map item) async {
    final address = TextEditingController(text: '${item['direccion'] ?? ''}');
    final comuna = TextEditingController(text: '${item['comuna'] ?? ''}');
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
      body: jsonEncode({'direccion': address.text, 'comuna': comuna.text}),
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
      backgroundColor: Colors.transparent,
      builder: (c) => DraggableScrollableSheet(
        initialChildSize: .45,
        maxChildSize: .72,
        builder: (_, controller) => Container(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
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
                            child: Text(
                              '${e.value}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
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
            onChanged: (_) => _load(),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${rows.length} registros'),
                  if (activeFilterSummary.isNotEmpty)
                    Text(
                      'Filtros: $activeFilterSummary',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.deepPurple,
                      ),
                    ),
                ],
              ),
              const Spacer(),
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
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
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
