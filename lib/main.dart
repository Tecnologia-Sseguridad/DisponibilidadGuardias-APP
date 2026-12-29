import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_map_animations/flutter_map_animations.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'gestion_registros.dart';
import 'web_auth_stub.dart'
    if (dart.library.html) 'web_auth_web.dart'
    as web_auth;

const _tenantId = '81ac587f-660b-4838-84b1-f8e2378e330b';
const _mobileClientId = '6aeaef6d-58ae-4195-8acf-1102a4ed37ba';
const _redirectUri =
    'msauth://com.sseguridad.disponibilidadguardias/ooqUXYGla0txzeAPkhq9GelQXQU=';
const _apiScope = 'api://6913647d-821b-4033-b5f6-14a9b947286d/access_as_user';

String get _localApiBase {
  final host = kIsWeb || defaultTargetPlatform != TargetPlatform.android
      ? 'localhost'
      : '10.0.2.2';
  return 'http://$host:8787';
}

void main() {
  runApp(const DisponibilidadGuardiasApp());
}

class DisponibilidadGuardiasApp extends StatelessWidget {
  const DisponibilidadGuardiasApp({super.key});
  @override
  Widget build(BuildContext context) =>
      const MaterialApp(debugShowCheckedModeBanner: false, home: AuthGate());
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _appAuth = const FlutterAppAuth();
  final _storage = const FlutterSecureStorage();
  bool _loading = true;
  String? _token;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final token = await _storage.read(key: 'access_token');
    if (kIsWeb && token == null) {
      final code = web_auth.webAuthorizationCode();
      final verifier = await _storage.read(key: 'web_code_verifier');
      if (code != null && verifier != null) {
        try {
          final response = await http.post(
            Uri.https(
              'login.microsoftonline.com',
              '/$_tenantId/oauth2/v2.0/token',
            ),
            body: {
              'client_id': _mobileClientId,
              'grant_type': 'authorization_code',
              'code': code,
              'redirect_uri': '${Uri.base.origin}/',
              'code_verifier': verifier,
            },
          );
          final recovered =
              (jsonDecode(response.body)
                      as Map<String, dynamic>)['access_token']
                  as String?;
          if (recovered != null) {
            await _storage.write(key: 'access_token', value: recovered);
            web_auth.clearWebAuthorizationCode();
          }
          if (mounted)
            setState(() {
              _token = recovered;
              _loading = false;
            });
          return;
        } catch (_) {}
      }
    }
    if (mounted)
      setState(() {
        _token = token;
        _loading = false;
      });
  }

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (kIsWeb) {
        final verifier = base64Url
            .encode(
              List<int>.generate(32, (_) => math.Random.secure().nextInt(256)),
            )
            .replaceAll('=', '');
        final challenge = base64Url
            .encode(sha256.convert(utf8.encode(verifier)).bytes)
            .replaceAll('=', '');
        await _storage.write(key: 'web_code_verifier', value: verifier);
        final authorize = Uri.https(
          'login.microsoftonline.com',
          '/$_tenantId/oauth2/v2.0/authorize',
          {
            'client_id': _mobileClientId,
            'response_type': 'code',
            'redirect_uri': '${Uri.base.origin}/',
            'response_mode': 'query',
            'scope': 'openid profile offline_access $_apiScope',
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
            'prompt': 'select_account',
          },
        );
        web_auth.startWebAuthorization(authorize.toString());
        return;
      }
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          _mobileClientId,
          _redirectUri,
          discoveryUrl:
              'https://login.microsoftonline.com/$_tenantId/v2.0/.well-known/openid-configuration',
          scopes: ['openid', 'profile', 'offline_access', _apiScope],
          promptValues: ['select_account'],
        ),
      );
      if (result?.accessToken == null)
        throw Exception('No se recibió un token válido');
      await _storage.write(key: 'access_token', value: result!.accessToken);
      if (mounted)
        setState(() {
          _token = result.accessToken;
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'No se pudo iniciar sesión. ${e.toString()}';
        });
    }
  }

  Future<void> _logout() async {
    await _storage.delete(key: 'access_token');
    if (mounted) setState(() => _token = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _token == null) return const _LoginScreen(loading: true);
    if (_token == null) return _LoginScreen(onLogin: _login, error: _error);
    return PrototipoMapaScreen(onLogout: _logout);
  }
}

class _LoginScreen extends StatelessWidget {
  final VoidCallback? onLogin;
  final String? error;
  final bool loading;
  const _LoginScreen({this.onLogin, this.error, this.loading = false});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F5F7),
    body: Stack(
      children: [
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 42, 14, 36),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: Column(
                  children: [
                    Image.asset(
                      'Logo.png',
                      width: 190,
                      height: 150,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Disponibilidad Guardias',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Acceso para supervisores autorizados',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 30),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: OutlinedButton(
                              onPressed: loading ? null : onLogin,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF242424),
                                side: const BorderSide(
                                  color: Color(0xFFBDBDBD),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const _MicrosoftMark(),
                                  const SizedBox(width: 12),
                                  Text(
                                    loading
                                        ? 'Conectando...'
                                        : 'Iniciar sesión con Microsoft',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (error != null) ...[
                            const SizedBox(height: 18),
                            Text(
                              error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          const SizedBox(height: 72),
                          const Text(
                            'Acceso autorizado para personal de supervisión',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.black45,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 100,
          child: IgnorePointer(child: CustomPaint(painter: _BuildingPainter())),
        ),
      ],
    ),
  );
}

class _BuildingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x120B2341);
    final path = ui.Path()
      ..moveTo(size.width * .28, size.height)
      ..lineTo(size.width * .58, size.height * .25)
      ..lineTo(size.width * .92, size.height * .62)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, paint);
    final line = Paint()
      ..color = const Color(0x180B2341)
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final y = size.height * (.48 + i * .1);
      canvas.drawLine(
        Offset(size.width * .47, y),
        Offset(size.width * .85, y + size.width * .25),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MicrosoftMark extends StatelessWidget {
  const _MicrosoftMark();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 20,
    height: 20,
    child: GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 2,
      crossAxisSpacing: 2,
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        ColoredBox(color: Color(0xFFF25022)),
        ColoredBox(color: Color(0xFF7FBA00)),
        ColoredBox(color: Color(0xFF00A4EF)),
        ColoredBox(color: Color(0xFFFFB900)),
      ],
    ),
  );
}

class PrototipoMapaScreen extends StatefulWidget {
  final VoidCallback? onLogout;
  const PrototipoMapaScreen({super.key, this.onLogout});

  @override
  State<PrototipoMapaScreen> createState() => _PrototipoMapaScreenState();
}

class _PrototipoMapaScreenState extends State<PrototipoMapaScreen>
    with TickerProviderStateMixin {
  int _tabActual = 0;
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
  String _fuenteBusqueda = 'Instalaciones';
  List<Map<String, dynamic>>? _muestraOverture;
  LatLng? _destinoBuscado;
  String? _nombreDestinoBuscado;
  int _solicitudBusqueda = 0;
  List<Map<String, dynamic>> _instalaciones = [];
  List<Map<String, dynamic>> _guardias = [];
  int _totalGuardias = 0;
  int _totalInstalaciones = 0;
  List<Map<String, dynamic>> _resultadosInstalaciones = [];
  Map<String, dynamic>? _instalacionSeleccionada;
  double _radioKm = 5;
  double _radioVisualKm = 5;
  bool _panelExpandido = true;
  bool _cargandoRadio = false;
  bool _toqueMarcadorGuardia = false;
  bool _viendoInstalacionAsignada = false;
  Map<String, dynamic>? _instalacionVista;
  Map<String, dynamic>? _guardiaVista;
  String _filtroZona = '';
  String _filtroComuna = '';
  String _filtroClienteTipo = '';
  LatLng? _centroAntesDeFiltro;
  double? _zoomAntesDeFiltro;

  double _distanciaKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0088;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.pow(math.sin(dLon / 2), 2);
    return r * 2 * math.asin(math.sqrt(a));
  }

  List<Map<String, dynamic>> get _guardiasCercanos {
    final i = _instalacionSeleccionada;
    if (i == null) return [];
    final lat = (i['lat'] as num).toDouble(),
        lng = (i['lng'] as num).toDouble();
    final nombreInstalacion = _normalizarTexto('${i['nombre']}');
    final result = _guardias.where((g) {
      final asignada = _normalizarTexto('${g['instalacion']}');
      final palabras = nombreInstalacion
          .split(' ')
          .where((p) => p.length > 3)
          .toList();
      final coincide =
          asignada.isNotEmpty &&
          asignada != '0 0 0' &&
          (asignada.contains(nombreInstalacion) ||
              nombreInstalacion.contains(asignada) ||
              palabras.where(asignada.contains).length >= 2);
      return coincide &&
          _distanciaKm(
                lat,
                lng,
                (g['lat'] as num).toDouble(),
                (g['lng'] as num).toDouble(),
              ) <=
              _radioKm;
    }).toList();
    result.sort(
      (a, b) =>
          _distanciaKm(
            lat,
            lng,
            (a['lat'] as num).toDouble(),
            (a['lng'] as num).toDouble(),
          ).compareTo(
            _distanciaKm(
              lat,
              lng,
              (b['lat'] as num).toDouble(),
              (b['lng'] as num).toDouble(),
            ),
          ),
    );
    return result;
  }

  List<Map<String, dynamic>> get _instalacionesFiltradas {
    return _instalaciones.where((i) {
      final zona = _normalizarTexto('${i['zona']}');
      final comuna = _normalizarTexto('${i['comuna']}');
      final texto = _normalizarTexto(
        '${i['nombre']} ${i['codigo']} ${i['direccion']}',
      );
      return (_filtroZona.isEmpty ||
              _filtroZona
                  .split(' · ')
                  .any((v) => zona == _normalizarTexto(v))) &&
          (_filtroComuna.isEmpty ||
              _filtroComuna
                  .split(' · ')
                  .any((v) => comuna == _normalizarTexto(v))) &&
          (_filtroClienteTipo.isEmpty ||
              texto.contains(_normalizarTexto(_filtroClienteTipo)));
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _nombreEstiloActual = 'Minimalista Uber';
    _cargarDatosGeograficos();
    _animatedMapController = AnimatedMapController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
      cancelPreviousAnimations: true,
    );
  }

  Future<void> _cargarDatosGeograficos() async {
    try {
      final host = kIsWeb || defaultTargetPlatform != TargetPlatform.android
          ? 'localhost'
          : '10.0.2.2';
      final responses = await Future.wait([
        http.get(Uri.parse('http://$host:8787/api/instalaciones')),
        http.get(Uri.parse('http://$host:8787/api/guardias')),
      ]);
      if (responses.every((r) => r.statusCode == 200)) {
        _totalInstalaciones = (jsonDecode(responses[0].body)['total'] as num?)?.toInt() ?? 0;
        _totalGuardias = (jsonDecode(responses[1].body)['total'] as num?)?.toInt() ?? 0;
        final instalaciones =
            (jsonDecode(responses[0].body)['resultados'] as List)
                .whereType<Map<String, dynamic>>()
                .map(
                  (i) => {
                    ...i,
                    'lat': i['lat'] ?? i['latitud'],
                    'lng': i['lng'] ?? i['longitud'],
                    'nombre': i['nombre'] ?? i['nombre_instalacion'],
                  },
                )
                .where((i) => i['lat'] is num && i['lng'] is num)
                .toList();
        final guardias = (jsonDecode(responses[1].body)['resultados'] as List)
            .whereType<Map<String, dynamic>>()
            .map(
              (g) => {
                ...g,
                'lat': g['lat'] ?? g['latitud'],
                'lng': g['lng'] ?? g['longitud'],
                'nombre': g['nombre'] ?? g['nombre_completo'],
              },
            )
            .where((g) => g['lat'] is num && g['lng'] is num)
            .where(
              (g) => _normalizarTexto(
                '${g['cargo'] ?? 'guardia'}',
              ).startsWith('guardia'),
            )
            .toList();
        if (instalaciones.isNotEmpty || guardias.isNotEmpty) {
          if (mounted)
            setState(() {
              _instalaciones = instalaciones;
              _guardias = guardias;
            });
          return;
        }
      }
    } catch (_) {
      // En desarrollo, conserva el conjunto local si el backend no está iniciado.
    }
    try {
      final datos =
          jsonDecode(await rootBundle.loadString('assets/geo_prueba.json'))
              as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _instalaciones = (datos['instalaciones'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        _guardias = (datos['guardias'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .where(
              (g) => _normalizarTexto('${g['cargo']}').startsWith('guardia'),
            )
            .toList();
      });
    } catch (_) {}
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
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
      cancelPreviousAnimations: true,
    );
  }

  void _alEscribirBusqueda(String texto) {
    if (_fuenteBusqueda == 'Instalaciones') {
      _filtrarInstalaciones(texto);
      return;
    }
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

  void _filtrarInstalaciones(String texto) {
    final q = _normalizarTexto(texto);
    setState(() {
      _resultadosInstalaciones = _instalaciones
          .where((i) {
            final completo = _normalizarTexto(
              '${i['nombre']} ${i['direccion']} ${i['comuna']} ${i['codigo']}',
            );
            return (q.isEmpty || completo.contains(q)) &&
                (_filtroZona.isEmpty ||
                    _normalizarTexto(
                      '${i['zona']}',
                    ).contains(_normalizarTexto(_filtroZona))) &&
                (_filtroComuna.isEmpty ||
                    _normalizarTexto(
                      '${i['comuna']}',
                    ).contains(_normalizarTexto(_filtroComuna))) &&
                (_filtroClienteTipo.isEmpty ||
                    _normalizarTexto(
                      '${i['nombre']} ${i['codigo']}',
                    ).contains(_normalizarTexto(_filtroClienteTipo)));
          })
          .take(12)
          .toList();
    });
  }

  void _cambiarRadio(double valor) {
    setState(() {
      _radioKm = valor;
      _cargandoRadio = true;
    });
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _cargandoRadio = false);
    });
    final i = _instalacionSeleccionada;
    if (i != null) {
      final zoom = valor <= 2
          ? 15.5
          : valor <= 5
          ? 14.5
          : valor <= 10
          ? 13.5
          : 12.5;
      _moverCamaraFluida(
        LatLng((i['lat'] as num).toDouble(), (i['lng'] as num).toDouble()),
        zoom,
      );
    }
  }

  void _limpiarSeleccionInstalacion() {
    setState(() {
      _instalacionSeleccionada = null;
      _resultadosInstalaciones = [];
      _radioVisualKm = _radioKm;
    });
  }

  Future<void> _abrirFiltros() async {
    final zona = TextEditingController(text: _filtroZona);
    final comuna = TextEditingController(text: _filtroComuna);
    final tipo = TextEditingController(text: _filtroClienteTipo);
    final zonas =
        _instalaciones
            .map((i) => '${i['zona'] ?? ''}')
            .where((x) => x.trim().isNotEmpty && x.toLowerCase() != 'null')
            .toSet()
            .toList()
          ..sort();
    if (zonas.isEmpty) zonas.addAll(const ['RM', 'REGIONES']);
    final comunas =
        _instalaciones
            .map((i) => '${i['comuna']}')
            .where((x) => x.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar filtros',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.white,
          elevation: 18,
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(24),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: const Color(0xFFF6F6F6),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.black, width: 1.2),
                ),
              ),
            ),
            child: SizedBox(
              width: math.min(360, MediaQuery.of(context).size.width * .82),
              height: double.infinity,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  MediaQuery.of(context).viewInsets.bottom + 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Filtrar instalaciones',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    TextField(
                      controller: zona,
                      readOnly: true,
                      onTap: () =>
                          _seleccionarFiltro('Región o zona', zona, zonas),
                      decoration: const InputDecoration(
                        labelText: 'Región o zona',
                        prefixIcon: Icon(Icons.map_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: comuna,
                      readOnly: true,
                      onTap: () => _seleccionarFiltro(
                        'Ciudad o comuna',
                        comuna,
                        comunas,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Ciudad o comuna',
                        prefixIcon: Icon(Icons.location_city_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tipo,
                      decoration: const InputDecoration(
                        labelText: 'Cliente, tipo o código',
                        prefixIcon: Icon(Icons.business_outlined),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          setState(() {
                            if (_filtroZona.isEmpty &&
                                _filtroComuna.isEmpty &&
                                _filtroClienteTipo.isEmpty) {
                              _centroAntesDeFiltro = _animatedMapController
                                  .mapController
                                  .camera
                                  .center;
                              _zoomAntesDeFiltro = _animatedMapController
                                  .mapController
                                  .camera
                                  .zoom;
                            }
                            _filtroZona = zona.text;
                            _filtroComuna = comuna.text;
                            _filtroClienteTipo = tipo.text;
                          });
                          Navigator.pop(context);
                          _resultadosInstalaciones = [];
                          _focusBusqueda.unfocus();
                          _filtrarInstalaciones(_busquedaController.text);
                          final visibles = _instalacionesFiltradas;
                          if (visibles.isNotEmpty) {
                            final lat =
                                visibles
                                    .map((i) => (i['lat'] as num).toDouble())
                                    .reduce((a, b) => a + b) /
                                visibles.length;
                            final lng =
                                visibles
                                    .map((i) => (i['lng'] as num).toDouble())
                                    .reduce((a, b) => a + b) /
                                visibles.length;
                            _moverCamaraFluida(
                              LatLng(lat, lng),
                              visibles.length == 1
                                  ? 15
                                  : visibles.length < 8
                                  ? 12.5
                                  : 11.5,
                            );
                          }
                        },
                        child: const Text('Aplicar filtros'),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () {
                        setState(() {
                          _filtroZona = '';
                          _filtroComuna = '';
                          _filtroClienteTipo = '';
                        });
                        Navigator.pop(context);
                        _resultadosInstalaciones = [];
                        _focusBusqueda.unfocus();
                        if (_centroAntesDeFiltro != null &&
                            _zoomAntesDeFiltro != null) {
                          _moverCamaraFluida(
                            _centroAntesDeFiltro!,
                            _zoomAntesDeFiltro!,
                          );
                          _centroAntesDeFiltro = null;
                          _zoomAntesDeFiltro = null;
                        }
                        _filtrarInstalaciones(_busquedaController.text);
                      },
                      child: const Text('Limpiar filtros'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    zona.dispose();
    comuna.dispose();
    tipo.dispose();
  }

  Future<void> _seleccionarFiltro(
    String titulo,
    TextEditingController controller,
    List<String> opciones,
  ) async {
    final seleccionadas = controller.text.isEmpty
        ? <String>{}
        : controller.text.split(' · ').toSet();
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            titulo,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 360,
            height: 420,
            child: ListView(
              children: opciones
                  .map(
                    (opcion) => CheckboxListTile(
                      dense: true,
                      activeColor: Colors.black,
                      checkColor: Colors.white,
                      title: Text(opcion),
                      value: seleccionadas.contains(opcion),
                      onChanged: (value) => refresh(() {
                        value == true
                            ? seleccionadas.add(opcion)
                            : seleccionadas.remove(opcion);
                      }),
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.black),
              onPressed: () => refresh(seleccionadas.clear),
              child: const Text('Limpiar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                controller.text = seleccionadas.join(' · ');
                Navigator.pop(context);
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarDetalleGuardia(Map<String, dynamic> guardia) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 12, 12, 28),
        child: AlertDialog(
          insetPadding: EdgeInsets.zero,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 10,
          titlePadding: const EdgeInsets.fromLTRB(22, 18, 12, 4),
          contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
          actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  guardia['nombre'] as String,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detalleFila(Icons.badge_outlined, 'Cargo', guardia['cargo']),
              _detalleFila(
                Icons.schedule_outlined,
                'Jornada',
                guardia['jornada'],
              ),
              _detalleFila(
                Icons.business_outlined,
                'Instalación asignada',
                guardia['instalacion'],
              ),
              _detalleFila(
                Icons.location_on_outlined,
                'Ubicación',
                '${guardia['direccion'] ?? 'Sin dirección'}, ${guardia['comuna'] ?? 'Sin comuna'}',
              ),
            ],
          ),
          actions: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.black,
                side: const BorderSide(color: Colors.black26),
              ),
              icon: const Icon(Icons.business_outlined, size: 18),
              label: const Text('Ver instalación asignada'),
              onPressed: () => _verInstalacionAsignada(guardia),
            ),
            if (guardia['celular'] != null &&
                '${guardia['celular']}'.trim().isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.phone),
                label: const Text('Llamar'),
                onPressed: () =>
                    launchUrl(Uri.parse('tel:${guardia['celular']}')),
              ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detalleFila(IconData icono, String titulo, dynamic valor) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icono, size: 20, color: Colors.black54),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
              Text(
                '${valor ?? 'Sin información'}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  void _verInstalacionAsignada(Map<String, dynamic> guardia) {
    final buscada = _normalizarTexto('${guardia['instalacion']}');
    final palabras = buscada.split(' ').where((p) => p.length > 3).toList();
    Map<String, dynamic>? instalacion;
    var mejorPuntaje = 0;
    for (final candidata in _instalaciones) {
      final texto = _normalizarTexto(
        '${candidata['nombre']} ${candidata['comuna']}',
      );
      final puntaje =
          palabras.where(texto.contains).length +
          (buscada.contains(_normalizarTexto('${candidata['comuna']}'))
              ? 3
              : 0);
      if (puntaje > mejorPuntaje) {
        mejorPuntaje = puntaje;
        instalacion = candidata;
      }
    }
    if (instalacion == null || mejorPuntaje < 3) return;
    Navigator.pop(context);
    setState(() {
      _viendoInstalacionAsignada = true;
      _instalacionVista = instalacion;
      _guardiaVista = guardia;
    });
    _moverCamaraFluida(
      LatLng(
        (instalacion['lat'] as num).toDouble(),
        (instalacion['lng'] as num).toDouble(),
      ),
      15.0,
    );
    return;
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierColor: Colors.transparent,
        builder: (context) => Align(
          alignment: Alignment.topCenter,
          child: AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.topCenter,
            insetPadding: const EdgeInsets.fromLTRB(16, 82, 16, 0),
            title: const Text(
              'Instalación asignada',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: Text(
              '${instalacion!['nombre']}\n${instalacion['direccion']}, ${instalacion['comuna']}',
              style: const TextStyle(fontSize: 13),
            ),
            actions: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.black),
                onPressed: () {
                  Navigator.pop(context);
                  setState(() => _viendoInstalacionAsignada = false);
                  final p = LatLng(
                    (guardia['lat'] as num).toDouble(),
                    (guardia['lng'] as num).toDouble(),
                  );
                  _moverCamaraFluida(p, 16.0);
                  Future.delayed(const Duration(milliseconds: 700), () {
                    if (mounted) _mostrarDetalleGuardia(guardia);
                  });
                },
                child: const Text('Cerrar y volver al guardia'),
              ),
            ],
          ),
        ),
      );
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

  void _mostrarPanelAdministracion() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Administración',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              _adminOption(
                Icons.people_outline,
                'Actualizar guardias',
                'Importar y validar colaboradores',
              ),
              _adminOption(
                Icons.business_outlined,
                'Actualizar instalaciones',
                'Gestionar ubicaciones y códigos',
              ),
              _adminOption(
                Icons.file_upload_outlined,
                'Importar Excel',
                'Carga masiva de datos',
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Cerrar sesión'),
                onTap: () {
                  Navigator.pop(context);
                  widget.onLogout?.call();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _adminOption(IconData icon, String title, String subtitle) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Colors.black54),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
  );

  Widget _buildAdminView() {
    return Container(
      color: const Color(0xFFF7F7F8),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 28),
          children: [
            const Text(
              'Administración',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Gestiona la información operativa de tu equipo.',
              style: TextStyle(color: Color(0xFF77777F), fontSize: 15),
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: _adminStat(
                    'Guardias',
                    (_totalGuardias == 0 ? _guardias.length : _totalGuardias).toString(),
                    Icons.people_outline,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _adminStat(
                    'Instalaciones',
                    (_totalInstalaciones == 0 ? _instalaciones.length : _totalInstalaciones).toString(),
                    Icons.business_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),
            const Text(
              'Herramientas',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            _adminCard(
              Icons.people_outline,
              'Guardias',
              'Importar y revisar colaboradores',
              'Disponible',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const GestionRegistrosScreen(entidad: 'guardias'),
                ),
              ),
            ),
            _adminCard(
              Icons.business_outlined,
              'Instalaciones',
              'Ubicaciones, códigos y asignaciones',
              'Disponible',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const GestionRegistrosScreen(entidad: 'instalaciones'),
                ),
              ),
            ),
            _adminCard(
              Icons.upload_file_outlined,
              'Importar datos',
              'Carga masiva desde Excel',
              'Próximamente',
            ),
            const SizedBox(height: 18),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout, color: Color(0xFF55555D)),
              title: const Text('Cerrar sesión'),
              onTap: widget.onLogout,
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarPlantilla(String tipo, List<String> campos) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Plantilla de $tipo',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tipo == 'Guardias'
                    ? 'Usa esta plantilla para agregar guardias nuevos o actualizar sus datos.'
                    : 'Usa esta plantilla para agregar instalaciones nuevas o actualizar sus datos.',
                style: const TextStyle(color: Color(0xFF77777F)),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Color(0xFF66666F)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'La plantilla ya contiene las columnas correctas. No agregues, elimines ni cambies sus nombres.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF66666F),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    final entidad = tipo.toLowerCase();
                    final uri = Uri.parse(
                      '$_localApiBase/api/plantillas/$entidad',
                    );
                    if (await canLaunchUrl(uri))
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                  },
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Descargar plantilla'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _seleccionarYPrevisualizar(tipo),
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Importar archivo'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _seleccionarYPrevisualizar(String tipo) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
      withData: true,
    );
    if (result == null || result.files.single.bytes == null) return;
    final file = result.files.single;
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(
        '$_localApiBase/api/importaciones/${tipo.toLowerCase()}/preview',
      ),
    );
    request.files.add(
      http.MultipartFile.fromBytes('archivo', file.bytes!, filename: file.name),
    );
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final response = await request.send();
      final body = await response.stream.bytesToString();
      if (!mounted) return;
      Navigator.pop(context);
      if (response.statusCode != 200)
        throw Exception('No se pudo analizar el archivo');
      final data = jsonDecode(body) as Map<String, dynamic>;
      showModalBottomSheet<void>(
        context: context,
        builder: (_) => Padding(
          padding: const EdgeInsets.all(24),
          child: Wrap(
            runSpacing: 12,
            children: [
              Text(
                'Vista previa: ${file.name}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Total: ${data['total']}   Nuevos: ${data['nuevos']}   Actualizados: ${data['actualizados']}   Duplicados: ${data['duplicados']}   Errores: ${data['errores']}',
              ),
              const Text('Confirma solo después de revisar estos resultados.'),
              FilledButton(
                onPressed: (data['errores'] ?? 0) > 0
                    ? null
                    : () async {
                        Navigator.pop(context);
                        final r = await http.post(
                          Uri.parse(
                            '$_localApiBase/api/importaciones/confirmar/${data['token']}',
                          ),
                        );
                        if (!mounted) return;
                        final result =
                            jsonDecode(r.body) as Map<String, dynamic>;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              r.statusCode == 200
                                  ? 'Importación completada: ${result['nuevos']} nuevos, ${result['actualizados']} actualizados.'
                                  : 'No se pudo confirmar la importación',
                            ),
                          ),
                        );
                      },
                child: const Text('Confirmar importación'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al analizar: $error')));
      }
    }
  }

  Widget _adminStat(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE8E8EB)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF55555D)),
        const SizedBox(height: 12),
        Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF77777F), fontSize: 12),
        ),
      ],
    ),
  );

  Widget _adminCard(
    IconData icon,
    String title,
    String subtitle,
    String status, {
    VoidCallback? onTap,
  }) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 12),
    color: const Color(0xFFF7F7F8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: Color(0xFF44444C)),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: Text(
        status,
        style: const TextStyle(fontSize: 11, color: Color(0xFF888890)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mapIdActual = _mapasDisponibles[_nombreEstiloActual]!;
    final urlTilesActual = _construirUrlTiles(mapIdActual);

    return Scaffold(
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          height: 72,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          indicatorColor: const Color(0xFFF0F0F2),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w400,
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFF25252A)
                  : const Color(0xFF77777F),
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              size: 21,
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFF25252A)
                  : const Color(0xFF77777F),
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabActual,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (index) {
            setState(() => _tabActual = index);
            if (index == 0) _cargarDatosGeograficos();
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Mapa',
            ),
            NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              selectedIcon: Icon(Icons.manage_accounts),
              label: 'Administración',
            ),
          ],
        ),
      ),
      body: _tabActual == 1
          ? _buildAdminView()
          : Stack(
              children: [
                FlutterMap(
                  mapController: _animatedMapController.mapController,
                  options: MapOptions(
                    initialCenter: _centroInicial,
                    initialZoom: 15.5,
                    maxZoom: 20,
                    onTap: (_, __) {
                      if (_toqueMarcadorGuardia) {
                        _toqueMarcadorGuardia = false;
                        return;
                      }
                      _focusBusqueda.unfocus();
                      _limpiarSeleccionInstalacion();
                      if (_resultadosBusqueda.isNotEmpty) {
                        setState(() {
                          _resultadosBusqueda = [];
                          _resultadosInstalaciones = [];
                        });
                      } else if (_resultadosInstalaciones.isNotEmpty) {
                        setState(() => _resultadosInstalaciones = []);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey(urlTilesActual),
                      urlTemplate: urlTilesActual,
                      tileSize: 256,
                      // Evita descargar el doble de teselas en teléfonos de alta densidad.
                      retinaMode: false,
                      userAgentPackageName: 'com.disponibilidad.guardias',
                    ),
                    MarkerClusterLayerWidget(
                      options: MarkerClusterLayerOptions(
                        maxClusterRadius: 55,
                        size: const Size(44, 44),
                        maxZoom: 16,
                        markers: [
                          for (final instalacion
                              in (_filtroZona.isEmpty &&
                                      _filtroComuna.isEmpty &&
                                      _filtroClienteTipo.isEmpty
                                  ? _instalaciones
                                  : _instalacionesFiltradas))
                            Marker(
                              point: LatLng(
                                (instalacion['lat'] as num).toDouble(),
                                (instalacion['lng'] as num).toDouble(),
                              ),
                              width: 150,
                              height: 58,
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _instalacionSeleccionada = instalacion;
                                    _busquedaController.text =
                                        instalacion['nombre'] as String;
                                  });
                                  _moverCamaraFluida(
                                    LatLng(
                                      (instalacion['lat'] as num).toDouble(),
                                      (instalacion['lng'] as num).toDouble(),
                                    ),
                                    15.0,
                                  );
                                },
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade700,
                                        borderRadius: BorderRadius.circular(11),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 4,
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        instalacion['nombre'] as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.blue,
                                      size: 32,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                        builder: (context, markers) => Container(
                          decoration: BoxDecoration(
                            color: Colors.blue.shade700,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 5),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${markers.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                    MarkerLayer(
                      markers: [
                        for (final guardia in _guardiasCercanos.take(45))
                          _crearMarcadorGuardia(
                            punto: LatLng(
                              (guardia['lat'] as num).toDouble(),
                              (guardia['lng'] as num).toDouble(),
                            ),
                            nombre: guardia['nombre'] as String,
                            disponible: true,
                            guardia: guardia,
                          ),
                        if (false)
                          _crearMarcadorGuardia(
                            punto: _centroInicial,
                            nombre: 'Guardia Plaza Maipú',
                            disponible: true,
                          ),
                        if (false)
                          _crearMarcadorGuardia(
                            punto: const LatLng(-33.5082, -70.7545),
                            nombre: 'Guardia Pajaritos',
                            disponible: true,
                          ),
                        if (false)
                          _crearMarcadorGuardia(
                            punto: const LatLng(-33.4535, -70.5982),
                            nombre: 'Guardia Plaza Ñuñoa',
                            disponible: true,
                          ),
                        if (_instalacionSeleccionada != null)
                          Marker(
                            point: LatLng(
                              (_instalacionSeleccionada!['lat'] as num)
                                  .toDouble(),
                              (_instalacionSeleccionada!['lng'] as num)
                                  .toDouble(),
                            ),
                            width: 190,
                            height: 70,
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade700,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black38,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    '${_instalacionSeleccionada!['nombre']} · Radio ${_radioKm.toStringAsFixed(0)} km',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.location_on,
                                  color: Colors.blue,
                                  size: 38,
                                ),
                              ],
                            ),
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
                    if (_instalacionSeleccionada != null)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: _radioVisualKm, end: _radioKm),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        onEnd: () {
                          if (mounted && _radioVisualKm != _radioKm) {
                            setState(() => _radioVisualKm = _radioKm);
                          }
                        },
                        builder: (context, radioAnimado, _) => CircleLayer(
                          circles: [
                            CircleMarker(
                              point: LatLng(
                                (_instalacionSeleccionada!['lat'] as num)
                                    .toDouble(),
                                (_instalacionSeleccionada!['lng'] as num)
                                    .toDouble(),
                              ),
                              radius: radioAnimado * 1000,
                              useRadiusInMeter: true,
                              color: Colors.blue.withValues(alpha: 0.10),
                              borderColor: Colors.blue,
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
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
                                  const Icon(
                                    Icons.search,
                                    color: Colors.black87,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _busquedaController,
                                      focusNode: _focusBusqueda,
                                      onChanged: _alEscribirBusqueda,
                                      onTap: () {
                                        if (_fuenteBusqueda ==
                                            'Instalaciones') {
                                          _filtrarInstalaciones(
                                            _busquedaController.text,
                                          );
                                        }
                                      },
                                      decoration: const InputDecoration(
                                        hintText: 'Buscar instalación...',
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
                                  IconButton(
                                    icon: Icon(
                                      Icons.tune,
                                      size: 20,
                                      color:
                                          (_filtroZona.isNotEmpty ||
                                              _filtroComuna.isNotEmpty ||
                                              _filtroClienteTipo.isNotEmpty)
                                          ? Colors.blue
                                          : Colors.black87,
                                    ),
                                    tooltip: 'Filtros',
                                    onPressed: _abrirFiltros,
                                  ),
                                ],
                              ),
                              if (false)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    0,
                                    10,
                                    4,
                                  ),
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
                                      const SizedBox(height: 18),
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
                                          if (_busquedaController.text
                                                  .trim()
                                                  .length >=
                                              2) {
                                            _alEscribirBusqueda(
                                              _busquedaController.text,
                                            );
                                          }
                                        },
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'Instalaciones',
                                            child: Text('Instalaciones'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              if (_resultadosInstalaciones.isNotEmpty) ...[
                                const Divider(height: 1),
                                SizedBox(
                                  height: 320,
                                  child: ListView.builder(
                                    keyboardDismissBehavior:
                                        ScrollViewKeyboardDismissBehavior
                                            .onDrag,
                                    itemCount: _resultadosInstalaciones.length,
                                    itemBuilder: (context, index) {
                                      final i = _resultadosInstalaciones[index];
                                      return ListTile(
                                        dense: true,
                                        leading: const Icon(
                                          Icons.business_outlined,
                                          color: Colors.blue,
                                        ),
                                        title: Text(
                                          i['nombre'] as String,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          'Código: ${('${i['codigo'] ?? ''}').trim().isEmpty ? 'S/N' : i['codigo']} · ${i['direccion']}, ${i['comuna']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onTap: () {
                                          setState(() {
                                            _instalacionSeleccionada = i;
                                            _resultadosInstalaciones = [];
                                            _busquedaController.text =
                                                i['nombre'] as String;
                                          });
                                          _moverCamaraFluida(
                                            LatLng(
                                              (i['lat'] as num).toDouble(),
                                              (i['lng'] as num).toDouble(),
                                            ),
                                            15.0,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ],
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
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    12,
                                    8,
                                  ),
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
                                    _fuenteBusqueda ==
                                            'Overture (muestra local)'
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
                if (_viendoInstalacionAsignada && _instalacionVista != null)
                  Positioned(
                    top: 76,
                    left: 18,
                    right: 18,
                    child: Material(
                      color: Colors.white,
                      elevation: 7,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
                        child: Row(
                          children: [
                            const Icon(Icons.business_outlined, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Instalación asignada',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  Text(
                                    '${_instalacionVista!['nombre']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    '${_instalacionVista!['comuna']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                final guardia = _guardiaVista;
                                setState(() {
                                  _viendoInstalacionAsignada = false;
                                  _instalacionVista = null;
                                  _guardiaVista = null;
                                });
                                if (guardia == null) return;
                                _moverCamaraFluida(
                                  LatLng(
                                    (guardia['lat'] as num).toDouble(),
                                    (guardia['lng'] as num).toDouble(),
                                  ),
                                  16.0,
                                );
                                Future.delayed(
                                  const Duration(milliseconds: 600),
                                  () {
                                    if (mounted)
                                      _mostrarDetalleGuardia(guardia);
                                  },
                                );
                              },
                              child: const Text(
                                'Volver al guardia',
                                style: TextStyle(color: Colors.black),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_instalaciones.isNotEmpty &&
                    _instalacionSeleccionada != null &&
                    !_viendoInstalacionAsignada)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      elevation: 5,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _instalacionSeleccionada!['nombre']
                                            as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        (('${_instalacionSeleccionada!['codigo'] ?? ''}')
                                                .trim()
                                                .isEmpty
                                            ? 'S/N'
                                            : '${_instalacionSeleccionada!['codigo']}'),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _instalacionSeleccionada!['comuna'] as String,
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    fontSize: 12,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.my_location, size: 19),
                                  tooltip: 'Centrar instalación',
                                  onPressed: () {
                                    final i = _instalacionSeleccionada!;
                                    _moverCamaraFluida(
                                      LatLng(
                                        (i['lat'] as num).toDouble(),
                                        (i['lng'] as num).toDouble(),
                                      ),
                                      15.0,
                                    );
                                  },
                                ),
                                IconButton(
                                  icon: Icon(
                                    _panelExpandido
                                        ? Icons.keyboard_arrow_down
                                        : Icons.keyboard_arrow_up,
                                    size: 21,
                                  ),
                                  tooltip: _panelExpandido
                                      ? 'Contraer'
                                      : 'Expandir',
                                  onPressed: () => setState(
                                    () => _panelExpandido = !_panelExpandido,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close, size: 19),
                                  tooltip: 'Quitar instalación',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  onPressed: _limpiarSeleccionInstalacion,
                                ),
                              ],
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              child: !_panelExpandido
                                  ? const SizedBox.shrink()
                                  : Column(
                                      children: [
                                        if (_panelExpandido) ...[
                                          const SizedBox(height: 2),
                                          const SizedBox(height: 5),
                                          Row(
                                            children: [
                                              for (final r in [
                                                1.0,
                                                2.0,
                                                5.0,
                                                10.0,
                                              ])
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 5,
                                                      ),
                                                  child: ChoiceChip(
                                                    label: Text(
                                                      '${r.toInt()} km',
                                                    ),
                                                    selected: _radioKm == r,
                                                    onSelected: (_) =>
                                                        _cambiarRadio(r),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                'Radio ${_radioKm.toStringAsFixed(0)} km',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Expanded(
                                                child: Slider(
                                                  value: _radioKm,
                                                  min: 1,
                                                  max: 30,
                                                  divisions: 29,
                                                  label:
                                                      '${_radioKm.toStringAsFixed(0)} km',
                                                  onChanged: (v) => setState(
                                                    () => _radioKm = v,
                                                  ),
                                                  onChangeEnd: _cambiarRadio,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: Row(
                                              children: [
                                                Text(
                                                  '${_guardiasCercanos.length} guardias dentro del radio',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.black54,
                                                  ),
                                                ),
                                                if (_cargandoRadio) ...[
                                                  const SizedBox(width: 8),
                                                  const SizedBox(
                                                    width: 12,
                                                    height: 12,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          if (_guardiasCercanos.length > 3)
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.swipe_vertical,
                                                    size: 15,
                                                    color: Colors.black45,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  const Text(
                                                    'Desliza para ver más',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.black45,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          SizedBox(
                                            height:
                                                MediaQuery.of(
                                                      context,
                                                    ).size.height <
                                                    760
                                                ? 170
                                                : 215,
                                            child: _guardiasCercanos.isEmpty
                                                ? Center(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: const [
                                                        Icon(
                                                          Icons
                                                              .person_search_outlined,
                                                          size: 28,
                                                          color: Colors.black38,
                                                        ),
                                                        SizedBox(height: 6),
                                                        Text(
                                                          'No hay guardias dentro del radio',
                                                          style: TextStyle(
                                                            color:
                                                                Colors.black54,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Prueba aumentando el radio',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color:
                                                                Colors.black38,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  )
                                                : Scrollbar(
                                                    thumbVisibility:
                                                        _guardiasCercanos
                                                            .length >
                                                        3,
                                                    child: ListView.separated(
                                                      itemCount:
                                                          _guardiasCercanos
                                                              .length,
                                                      separatorBuilder:
                                                          (_, __) =>
                                                              const Divider(
                                                                height: 1,
                                                              ),
                                                      itemBuilder: (context, index) {
                                                        final guardia =
                                                            _guardiasCercanos[index];
                                                        final instalacion =
                                                            _instalacionSeleccionada!;
                                                        final distancia =
                                                            _distanciaKm(
                                                              (instalacion['lat']
                                                                      as num)
                                                                  .toDouble(),
                                                              (instalacion['lng']
                                                                      as num)
                                                                  .toDouble(),
                                                              (guardia['lat']
                                                                      as num)
                                                                  .toDouble(),
                                                              (guardia['lng']
                                                                      as num)
                                                                  .toDouble(),
                                                            );
                                                        return ListTile(
                                                          dense: true,
                                                          contentPadding:
                                                              EdgeInsets.zero,
                                                          leading: CircleAvatar(
                                                            radius: 16,
                                                            backgroundColor:
                                                                Colors
                                                                    .green
                                                                    .shade50,
                                                            child: Icon(
                                                              Icons
                                                                  .person_outline,
                                                              size: 18,
                                                              color: Colors
                                                                  .green
                                                                  .shade700,
                                                            ),
                                                          ),
                                                          title: Text(
                                                            guardia['nombre']
                                                                as String,
                                                            maxLines: 2,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                          ),
                                                          subtitle: Text(
                                                            '${guardia['cargo']} · Jornada ${guardia['jornada']}\nAsignado: ${guardia['instalacion'] ?? 'Sin instalación'}',
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 11,
                                                                ),
                                                          ),
                                                          trailing: Text(
                                                            '${distancia.toStringAsFixed(1)} km',
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                          ),
                                                          onTap: () {
                                                            final punto = LatLng(
                                                              (guardia['lat']
                                                                      as num)
                                                                  .toDouble(),
                                                              (guardia['lng']
                                                                      as num)
                                                                  .toDouble(),
                                                            );
                                                            _moverCamaraFluida(
                                                              punto,
                                                              16.0,
                                                            );
                                                            Future.delayed(
                                                              const Duration(
                                                                milliseconds:
                                                                    220,
                                                              ),
                                                              () {
                                                                if (mounted)
                                                                  _mostrarDetalleGuardia(
                                                                    guardia,
                                                                  );
                                                              },
                                                            );
                                                          },
                                                        );
                                                      },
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
                  ),
                if (false && _instalaciones.isNotEmpty)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      elevation: 5,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.business_outlined, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButton<Map<String, dynamic>>(
                                    isExpanded: true,
                                    value: _instalacionSeleccionada,
                                    underline: const SizedBox(),
                                    items: _instalaciones
                                        .map(
                                          (i) => DropdownMenuItem(
                                            value: i,
                                            child: Text(
                                              '${i['nombre']} · ${i['comuna']}',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (i) {
                                      if (i == null) return;
                                      setState(
                                        () => _instalacionSeleccionada = i,
                                      );
                                      _moverCamaraFluida(
                                        LatLng(
                                          (i['lat'] as num).toDouble(),
                                          (i['lng'] as num).toDouble(),
                                        ),
                                        13.5,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                const Text('Radio'),
                                Expanded(
                                  child: Slider(
                                    value: _radioKm,
                                    min: 1,
                                    max: 30,
                                    divisions: 29,
                                    label: '${_radioKm.toStringAsFixed(0)} km',
                                    onChanged: (v) =>
                                        setState(() => _radioKm = v),
                                  ),
                                ),
                                Text('${_radioKm.toStringAsFixed(0)} km'),
                              ],
                            ),
                          ],
                        ),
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
    Map<String, dynamic>? guardia,
  }) {
    final colorEstado = disponible ? const Color(0xFF00C853) : Colors.grey;

    return Marker(
      point: punto,
      width: 130,
      height: 68,
      child: GestureDetector(
        onTap: () {
          _toqueMarcadorGuardia = true;
          _moverCamaraFluida(punto, 17.5);
          if (guardia != null) {
            Future.delayed(const Duration(milliseconds: 220), () {
              if (mounted) _mostrarDetalleGuardia(guardia);
            });
          }
        },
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
