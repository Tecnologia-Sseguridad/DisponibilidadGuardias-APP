import 'package:flutter/material.dart';

typedef Filtros = Map<String, Set<String>>;
String normal(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ñ', 'n');

// Zonas de las comunas del catálogo geo_prueba.json.
const zonasRM = {
  'lo barnechea',
  'las condes',
  'vitacura',
  'la reina',
  'providencia',
  'colina',
  'nunoa',
  'santiago centro',
  'independencia',
  'san miguel',
  'pudahuel',
  'conchali',
  'cerrillos',
  'isla de maipo',
  'buin',
  'puente alto',
  'penaflor',
  'san bernardo',
  'maipu',
  'el bosque',
  'la florida',
  'lo espejo',
};
const zonasOtras = {
  'la serena',
  'valparaiso',
  'con con',
  'quilpue',
  'vina del mar',
  'mostazal',
  'talca',
  'linares',
  'curico',
  'santa cruz',
  'san fernando',
  'molina',
  'chiguayante',
  'coronel',
  'san pedro',
  'talcahuano',
  'los angeles',
  'chillan',
  'mulchen',
  'temuco',
  'valdivia',
  'la union',
  'osorno',
  'puerto montt',
};
String valorFiltro(Map r, String k) {
  String get(String key) {
    final s = '${r[key] ?? ''}'.trim();
    return s.toLowerCase() == 'null' ? '' : s;
  }

  if (k == 'region') {
    for (final key in ['region', 'zona']) {
      if (get(key).isNotEmpty) return get(key);
    }
    if (!r.containsKey('rut')) {
      final c = normal(get('comuna'));
      if (zonasRM.contains(c)) return 'RM';
      if (zonasOtras.contains(c)) return 'REGIONES';
    }
  }
  if (k == 'instalacion_asignada') {
    final codigo=get('codigo_instalacion');
    if (get(k).isEmpty || ['', 'sn', 's/n', '-'].contains(normal(codigo))) return get(k);
    return '${get(k)} · $codigo';
  }
  if (k == 'nombre')
    return [
      get(k),
      get('codigo_instalacion').isEmpty
          ? get('codigo')
          : get('codigo_instalacion'),
    ].where((s) => s.isNotEmpty).join(' · ');
  return get(k);
}

bool coincide(Map r, Filtros f) => f.entries.every(
  (e) => e.value.any((v) => normal(v) == normal(valorFiltro(r, e.key))),
);
String resumen(Filtros f) => f.values.expand((s) => s).join(' · ');

Future<Filtros?> abrirPanel(
  BuildContext context,
  List datos,
  Filtros actuales, {
  required bool guardias,
}) {
  final campos = {
    'region': ('Región o zona', Icons.map_outlined),
    'comuna': ('Comuna', Icons.location_city_outlined),
    if (guardias)
      'instalacion_asignada': ('Instalación asignada', Icons.business_outlined)
    else ...{
      'nombre': ('Instalación', Icons.business_outlined),
      'cliente': ('Cliente', Icons.groups_outlined),
      'tipo_instalacion': ('Tipo de instalación', Icons.category_outlined),
    },
  };
  final opciones = <String, Map<String, int>>{};
  final alias = <String, String>{};
  for (final k in campos.keys) {
    final etiquetas = <String, String>{};
    final counts = <String, int>{};
    for (final r in datos) {
      final v = valorFiltro(r, k);
      if (v.isEmpty) continue;
      final label = etiquetas.putIfAbsent(normal(v), () => v);
      if (k == 'nombre' || k == 'instalacion_asignada') {
        alias[label] = normal('${r['alias'] ?? ''}');
      }
      counts.update(label, (n) => n + 1, ifAbsent: () => 1);
    }
    if (counts.isNotEmpty || actuales.containsKey(k)) opciones[k] = counts;
  }
  final draft = <String, Set<String>>{
    for (final e in actuales.entries) e.key: {...e.value},
  };
  String? campo;
  String query = '';
  return showGeneralDialog<Filtros>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar filtros',
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(a.drive(CurveTween(curve: Curves.easeOutCubic))),
      child: child,
    ),
    pageBuilder: (c, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Colors.white,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: StatefulBuilder(
              builder: (ctx, refresh) {
                void go(String? k) {
                  FocusScope.of(ctx).unfocus();
                  refresh(() {
                    campo = k;
                    query = '';
                  });
                }

                final k = campo;
                final chosen = draft[k] ?? <String>{};
                final values =
                    <String>{...?opciones[k]?.keys, ...chosen}
                        .where(
                          (s) =>
                              normal(s).contains(normal(query)) ||
                              ((k == 'nombre' || k == 'instalacion_asignada') &&
                                  (alias[s] ?? '').contains(normal(query))),
                        )
                        .toList()
                      ..sort();
                return PopScope(
                  canPop: k == null,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) go(null);
                  },
                  child: SizedBox(
                    width: 360,
                    height: double.infinity,
                    child: ClipRect(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 210),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(
                              begin: Offset(
                                child.key == const ValueKey('inicio')
                                    ? -.18
                                    : .18,
                                0,
                              ),
                              end: Offset.zero,
                            ).animate(a),
                            child: child,
                          ),
                        ),
                        child: k == null
                            ? Padding(
                                key: const ValueKey('inicio'),
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  45,
                                  20,
                                  20,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text(
                                      'Filtros',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    Expanded(
                                      child: ListView(
                                        padding: EdgeInsets.zero,
                                        children: [
                                          for (final key in opciones.keys)
                                            ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              leading: Icon(campos[key]!.$2),
                                              title: Text(campos[key]!.$1),
                                              subtitle: Text(
                                                draft[key]?.join(', ') ??
                                                    'Seleccionar opciones',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              trailing: const Icon(
                                                Icons.chevron_right,
                                              ),
                                              onTap: () => go(key),
                                            ),
                                          if (opciones.isEmpty)
                                            const Text(
                                              'Sin opciones disponibles',
                                            ),
                                        ],
                                      ),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(c, draft),
                                      child: const Text('Aplicar filtros'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(
                                        c,
                                        <String, Set<String>>{},
                                      ),
                                      child: const Text('Limpiar filtros'),
                                    ),
                                  ],
                                ),
                              )
                            : Padding(
                                key: ValueKey(k),
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  20,
                                  24,
                                  12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      campos[k]!.$1,
                                      style: Theme.of(
                                        ctx,
                                      ).textTheme.headlineSmall,
                                    ),
                                    Text(
                                      '${values.length} opciones · ${chosen.length} seleccionadas',
                                      style: Theme.of(ctx).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      onChanged: (s) =>
                                          refresh(() => query = s),
                                      decoration: InputDecoration(
                                        hintText: 'Buscar opciones…',
                                        prefixIcon: const Icon(Icons.search),
                                        isDense: true,
                                        filled: true,
                                        fillColor: const Color(0xfff5f3f7),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: values.isEmpty
                                          ? const Center(
                                              child: Text('Sin resultados'),
                                            )
                                          : Scrollbar(
                                              child: ListView.builder(
                                                primary: false,
                                                itemCount: values.length,
                                                itemBuilder: (_, i) {
                                                  final v = values[i];
                                                  return CheckboxListTile(
                                                    title: Text(v),
                                                    secondary: CircleAvatar(
                                                      radius: 16,
                                                      backgroundColor:
                                                          const Color(
                                                            0xfff1eff4,
                                                          ),
                                                      child: Text(
                                                        '${opciones[k]![v] ?? 0}',
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                        ),
                                                      ),
                                                    ),
                                                    value: chosen.contains(v),
                                                    onChanged: (b) =>
                                                        refresh(() {
                                                          if (b == true) {
                                                            chosen.add(v);
                                                          } else {
                                                            chosen.remove(v);
                                                          }
                                                          if (chosen.isEmpty) {
                                                            draft.remove(k);
                                                          } else {
                                                            draft[k] = chosen;
                                                          }
                                                        }),
                                                  );
                                                },
                                              ),
                                            ),
                                    ),
                                    OverflowBar(
                                      alignment: MainAxisAlignment.end,
                                      spacing: 8,
                                      children: [
                                        TextButton(
                                          onPressed: () => go(null),
                                          child: const Text('Volver'),
                                        ),
                                        FilledButton(
                                          onPressed: () => go(null),
                                          child: const Text('Aplicar'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
