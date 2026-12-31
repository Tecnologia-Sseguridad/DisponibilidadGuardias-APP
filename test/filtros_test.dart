import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/filtros.dart';

void main() {
  testWidgets('Seleccionar, reabrir y limpiar por sección', (t) async {
    final datos = [
      {
        'comuna': 'Maipú',
        'nombre': 'Local',
        'codigo': 'A1',
        'instalacion_asignada': 'Central',
      },
      {'comuna': 'La Serena', 'nombre': 'Centro'},
    ];
    final filtros = [<String, Set<String>>{}, <String, Set<String>>{}];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => Row(
              children: [
                for (final i in [0, 1])
                  TextButton(
                    onPressed: () async {
                      final f = await abrirPanel(
                        c,
                        datos,
                        filtros[i],
                        guardias: i == 1,
                      );
                      if (f != null) filtros[i] = f;
                    },
                    child: Text('Abrir $i'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String s) async {
      await t.tap(find.text(s));
      await t.pumpAndSettle();
    }

    await tap('Abrir 0');
    await tap('Región o zona');
    expect(find.text('RM'), findsOneWidget);
    await tap('Volver');
    await tap('Comuna');
    await t.enterText(find.byType(TextField), 'maipu');
    await t.pumpAndSettle();
    expect(find.text('La Serena'), findsNothing);
    await tap('Maipú');
    await tap('Aplicar');
    expect(find.text('Maipú'), findsOneWidget);
    await tap('Aplicar filtros');
    expect(datos.where((r) => coincide(r, filtros.first)).length, 1);
    await tap('Abrir 1');
    expect(find.text('Maipú'), findsNothing);
    await tap('Instalación asignada');
    await tap('Central');
    await tap('Volver');
    await tap('Aplicar filtros');
    await tap('Abrir 0');
    expect(find.text('Maipú'), findsOneWidget);
    await tap('Limpiar filtros');
    expect(filtros.first, isEmpty);
    expect(resumen(filtros.last), 'Central');
  });
}
