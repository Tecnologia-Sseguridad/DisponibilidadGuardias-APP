import 'package:flutter_test/flutter_test.dart';
import '../lib/gestion_registros.dart';

void main() {
  final sitios = <Map<String, dynamic>>[
    {'codigo': 'A', 'nombre': 'Local Maipú', 'lat': -33},
    {'codigo': 'B', 'nombre': 'Local Norte', 'lat': -31},
  ];
  test('La asignación usa el punto del catálogo y conserva el domicilio', () {
    final g = {'instalacion_asignada': 'LOCAL  MAIPU', 'lat': -35};
    expect(buscarAsignada(g, sitios)?['lat'], -33);
    expect(g['lat'], -35);
    expect(buscarAsignada({'codigo_instalacion':'B'}, sitios), sitios.last);
  });
  test('No elige por proximidad ni por coincidencia parcial o ambigua', () {
    expect(buscarAsignada({'instalacion_asignada':'Local'}, sitios), isNull);
    expect(buscarAsignada({'instalacion_asignada':'Local Norte'}, [...sitios, sitios.last]), isNull);
  });
}
