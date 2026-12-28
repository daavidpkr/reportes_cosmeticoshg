// ignore_for_file: prefer_const_constructors

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/hg_theme.dart';
import '../services/profile_session_service.dart';

typedef AutenticarUsuario = Future<void> Function(
    String correo, String contrasena);

class LoginScreen extends StatefulWidget {
  const LoginScreen({this.autenticar, super.key});

  /// Permite sustituir Supabase Auth durante las pruebas automatizadas.
  final AutenticarUsuario? autenticar;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _burgundy = Color(0xFF7A1F3D);
  static const _burgundyDark = Color(0xFF591530);
  static const _plum = Color(0xFF3D1A4A);
  static const _gold = Color(0xFFC9A24C);
  static const _goldSoft = Color(0xFFF1E4C0);

  final _formKey = GlobalKey<FormState>();
  final _correoController = TextEditingController();
  final _contrasenaController = TextEditingController();
  bool _ocultarContrasena = true;
  bool _guardarContrasena = false;
  bool _iniciandoSesion = false;
  String? _errorAcceso;

  @override
  void dispose() {
    _correoController.dispose();
    _contrasenaController.dispose();
    super.dispose();
  }

  Future<void> _iniciarSesion() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorAcceso = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _iniciandoSesion = true);
    try {
      final correo = _correoController.text.trim();
      final contrasena = _contrasenaController.text;
      await ProfileSessionService.instance.storage
          .setRememberCurrent(_guardarContrasena);
      if (widget.autenticar != null) {
        await widget.autenticar!(correo, contrasena);
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: correo,
          password: contrasena,
        );
      }
      await ProfileSessionService.instance.rememberCurrentSession();
      TextInput.finishAutofillContext(shouldSave: _guardarContrasena);
    } on AuthException catch (error) {
      if (mounted) setState(() => _errorAcceso = _mensajeAuth(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorAcceso =
              'No se pudo conectar. Revisa tu conexión e inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _iniciandoSesion = false);
    }
  }

  String _mensajeAuth(AuthException error) {
    if (error.statusCode == '400' || error.statusCode == '401') {
      return 'Correo o contraseña incorrectos.';
    }
    return error.message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF171217),
      body: LayoutBuilder(builder: (context, constraints) {
        final mobile = constraints.maxWidth <= 760;
        final brand = Container(
          padding: EdgeInsets.fromLTRB(mobile ? 20 : 36, mobile ? 30 : 36,
              mobile ? 20 : 36, mobile ? 52 : 36),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF591530), Color(0xFF3D1A4A)],
            ),
          ),
          child: Stack(children: [
            const Positioned.fill(child: _LoginGlowBackground()),
            Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: mobile ? 118 : 190,
                height: mobile ? 118 : 190,
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: Color(0x66C9A24C),
                        blurRadius: 0,
                        spreadRadius: 3),
                    BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 24,
                        offset: Offset(0, 12)),
                  ],
                ),
                child: ClipOval(
                    child: Image.asset('web/icons/Icon-512.png',
                        fit: BoxFit.cover)),
              ),
              SizedBox(height: mobile ? 8 : 14),
              Text('COSMÉTICOS HG',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: mobile ? 22 : 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1)),
              if (!mobile) ...[
                const SizedBox(height: 14),
                Container(
                    width: 60,
                    height: 3,
                    decoration: BoxDecoration(
                        color: _gold, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 14),
                const Text('Ventas, cobros y clientes en un solo lugar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFE4D5E2), fontSize: 14)),
              ],
            ])),
          ]),
        );
        final side = Container(
          color: const Color(0xFF171217),
          padding: EdgeInsets.symmetric(
              horizontal: mobile ? 20 : 24, vertical: mobile ? 26 : 32),
          alignment: Alignment.center,
          child: SingleChildScrollView(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 370),
                  child: _buildAuthorizedForm(context, mobile: mobile))),
        );
        return SafeArea(
            child: mobile
                ? SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(children: [
                      SizedBox(width: double.infinity, child: brand),
                      Transform.translate(
                          offset: const Offset(0, -26), child: side),
                    ]),
                  )
                : Row(children: [
                    Expanded(flex: 105, child: brand),
                    Expanded(flex: 100, child: side)
                  ]));
      }),
    );
  }

  Widget _buildAuthorizedForm(BuildContext context, {bool mobile = false}) =>
      AutofillGroup(
        child: Form(
          key: _formKey,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Bienvenido',
                style: TextStyle(
                    color: Color(0xFFF5EFF4),
                    fontSize: mobile ? 22 : 26,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Inicia sesión para acceder a los reportes',
                style: TextStyle(color: Color(0xFFBBAFBA), fontSize: 13.5)),
            const SizedBox(height: 22),
            _buildEmailField(),
            const SizedBox(height: 14),
            _buildPasswordField(),
            const SizedBox(height: 6),
            Material(
                color: Colors.transparent,
                child: CheckboxListTile(
                    key: const Key('recordarPerfil'),
                    value: _guardarContrasena,
                    onChanged: _iniciandoSesion
                        ? null
                        : (value) =>
                            setState(() => _guardarContrasena = value ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text('Guardar contraseña',
                        style: TextStyle(
                            color: Color(0xFFF5EFF4), fontSize: 13.5)),
                    subtitle: Text(
                        mobile
                            ? 'Usar el administrador de contraseñas del dispositivo'
                            : 'Con el administrador de contraseñas del navegador',
                        style: TextStyle(
                            color: Color(0xFFBBAFBA), fontSize: 11.5)))),
            if (_errorAcceso != null) ...[
              const SizedBox(height: 8),
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                      color: const Color(0xFF4B2632),
                      border: Border.all(color: const Color(0xFFE17A91)),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(_errorAcceso!,
                      style: const TextStyle(
                          color: Color(0xFFFFD5DD), fontSize: 13)))
            ],
            const SizedBox(height: 14),
            _buildLoginButton(),
          ]),
        ),
      );

  // ignore: unused_element
  Widget _buildCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.hg.panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0x99000000)
                : const Color(0x243D1A4A),
            blurRadius: 60,
            spreadRadius: -20,
            offset: const Offset(0, 28),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: -72,
            child: Container(
              width: 260,
              height: 130,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.elliptical(130, 65),
                  bottomRight: Radius.elliptical(130, 65),
                ),
                gradient: LinearGradient(colors: [_burgundyDark, _plum]),
              ),
              foregroundDecoration: const BoxDecoration(
                color: Color(0xEFFFFFFF),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 36, 32, 36),
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildLockIcon(),
                    const SizedBox(height: 18),
                    Text(
                      'COSMÉTICOS HG',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.hg.plum,
                        fontSize: 21,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Inicia sesión para acceder a los reportes',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.hg.mutedText,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 26),
                    _buildEmailField(),
                    const SizedBox(height: 14),
                    _buildPasswordField(),
                    const SizedBox(height: 6),
                    CheckboxListTile(
                      key: const Key('recordarPerfil'),
                      value: _guardarContrasena,
                      onChanged: _iniciandoSesion
                          ? null
                          : (value) => setState(
                                () => _guardarContrasena = value ?? false,
                              ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      title: const Text(
                        'Guardar contraseña',
                        style: TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        'Usar el administrador de contraseñas del navegador',
                        style: TextStyle(
                          color: context.hg.mutedText,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    if (_errorAcceso != null) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _errorAcceso!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFB3261E),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    _buildLoginButton(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ignore: unused_element
  Widget _buildLockIcon() {
    return Container(
      width: 64,
      height: 64,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: Alignment(-.36, -.44),
          colors: [_goldSoft, _gold],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x66C9A24C),
            blurRadius: 18,
            spreadRadius: -4,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(
        Icons.lock_outline_rounded,
        color: _burgundyDark,
        size: 28,
      ),
    );
  }

  Widget _buildEmailField() {
    return _labeledField(
        'Correo electrónico',
        TextFormField(
          key: const Key('campoUsuario'),
          controller: _correoController,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          style: const TextStyle(
            color: Color(0xFFF5EFF4),
            fontSize: 13.5,
          ),
          decoration: _fieldDecoration(
            hintText: 'Correo electrónico',
            prefixIcon: Icons.email_outlined,
          ),
          validator: (valor) {
            if (valor == null || valor.trim().isEmpty) {
              return 'Ingresa tu correo electrónico.';
            }
            if (!valor.contains('@')) return 'Ingresa un correo válido.';
            return null;
          },
        ));
  }

  Widget _buildPasswordField() {
    return _labeledField(
        'Contraseña',
        TextFormField(
          key: const Key('campoContrasena'),
          controller: _contrasenaController,
          obscureText: _ocultarContrasena,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onFieldSubmitted: (_) => _iniciarSesion(),
          style: const TextStyle(
            color: Color(0xFFF5EFF4),
            fontSize: 13.5,
          ),
          decoration: _fieldDecoration(
            hintText: 'Contraseña',
            prefixIcon: Icons.key_outlined,
            suffix: IconButton(
              tooltip: _ocultarContrasena
                  ? 'Mostrar contraseña'
                  : 'Ocultar contraseña',
              onPressed: () =>
                  setState(() => _ocultarContrasena = !_ocultarContrasena),
              icon: Icon(
                _ocultarContrasena
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 19,
                color: context.hg.mutedText,
              ),
            ),
          ),
          validator: (valor) =>
              valor == null || valor.isEmpty ? 'Ingresa tu contraseña.' : null,
        ));
  }

  Widget _labeledField(String label, Widget field) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                color: Color(0xFFBBAFBA),
                fontSize: 12.5,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 7),
        field,
      ]);

  InputDecoration _fieldDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF81747F), fontSize: 13.5),
      prefixIcon: Icon(prefixIcon, color: const Color(0xFFC9A8D4), size: 19),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFF2D232E),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: border(const Color(0xFF493A49)),
      enabledBorder: border(const Color(0xFF493A49)),
      focusedBorder: border(const Color(0xFFC9A8D4), 1.5),
      errorBorder: border(const Color(0xFFB3261E)),
      focusedErrorBorder: border(const Color(0xFFB3261E), 1.5),
      errorStyle: const TextStyle(fontSize: 11.5),
    );
  }

  Widget _buildLoginButton() {
    return Container(
      width: double.infinity,
      height: MediaQuery.sizeOf(context).width <= 760 ? 52 : 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
            MediaQuery.sizeOf(context).width <= 760 ? 14 : 999),
        gradient: const LinearGradient(colors: [_burgundy, _plum]),
        boxShadow: const [
          BoxShadow(
            color: Color(0x667A1F3D),
            blurRadius: 22,
            spreadRadius: -6,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(
            MediaQuery.sizeOf(context).width <= 760 ? 14 : 999),
        child: InkWell(
          key: const Key('botonIniciarSesion'),
          onTap: _iniciandoSesion ? null : _iniciarSesion,
          borderRadius: BorderRadius.circular(999),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_iniciandoSesion)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(
                    Icons.login_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                const SizedBox(width: 9),
                Text(
                  _iniciandoSesion ? 'Iniciando…' : 'Iniciar sesión',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withAlpha(0)]),
        ),
      );
}

class _LoginGlowBackground extends StatelessWidget {
  const _LoginGlowBackground();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-.7, -.8),
            radius: 1.1,
            colors: [Color(0x33C9A8D4), Colors.transparent],
          ),
        ),
      );
}
