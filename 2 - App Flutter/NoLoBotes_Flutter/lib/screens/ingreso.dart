import 'package:flutter/material.dart';

import '../servicios/api_nolobotes.dart';
import '../servicios/autenticacion_firebase.dart';
import '../servicios/controlador_sesion.dart';
import '../widgets/proveedor_sesion.dart';

/// Iniciar sesión con la cuenta de la familia o crear una nueva.
class PantallaIngreso extends StatefulWidget {
  const PantallaIngreso({super.key});

  @override
  State<PantallaIngreso> createState() => _PantallaIngresoState();
}

class _PantallaIngresoState extends State<PantallaIngreso> {
  final formulario = GlobalKey<FormState>();
  final familia = TextEditingController();
  final correo = TextEditingController();
  final clave = TextEditingController();
  final perfil = TextEditingController();
  bool creando = false;
  bool enviando = false;
  bool claveVisible = false;
  String? error;

  @override
  void dispose() {
    familia.dispose();
    correo.dispose();
    clave.dispose();
    perfil.dispose();
    super.dispose();
  }

  static String? _obligatorio(String? valor, String mensaje) =>
      (valor ?? '').trim().isEmpty ? mensaje : null;

  String? _validarCorreo(String? valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) return 'Escribe el correo de la familia.';
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(texto)
        ? null
        : 'Escribe un correo válido.';
  }

  String? _validarClave(String? valor) {
    final texto = valor ?? '';
    if (texto.isEmpty) return 'Escribe la contraseña.';
    return creando && texto.length < 8 ? 'Usa al menos 8 caracteres.' : null;
  }

  /// Valida, bloquea el formulario y traduce el fallo a un mensaje en pantalla.
  /// No reinicia `enviando` al tener éxito: la puerta de sesión reemplaza esta pantalla.
  Future<void> _ejecutar(Future<void> Function(ControladorSesion) accion) async {
    if (!formulario.currentState!.validate()) return;
    setState(() {
      enviando = true;
      error = null;
    });
    try {
      await accion(ProveedorSesion.de(context));
    } on ApiException catch (e) {
      _fallo(e.mensaje);
    } on ErrorAutenticacion catch (e) {
      _fallo(e.mensaje);
    }
  }

  void _fallo(String mensaje) {
    if (mounted) {
      setState(() {
        enviando = false;
        error = mensaje;
      });
    }
  }

  /// Ingreso propio del servidor: contraseña con scrypt y token de sesión.
  Future<void> enviar() => _ejecutar(
    (c) => creando
        ? c.registrar(
            nombreFamilia: familia.text.trim(),
            correo: correo.text.trim(),
            clave: clave.text,
            nombrePerfil: perfil.text.trim(),
          )
        : c.ingresar(correo.text.trim(), clave.text),
  );

  /// Firebase Authentication: comprueba la contraseña y el servidor verifica su token.
  /// Usa el mismo formulario: la familia escribe una vez y elige con qué entrar.
  Future<void> enviarConFirebase() => _ejecutar(
    (c) => creando
        ? c.crearCuentaConFirebase(
            correo: correo.text.trim(),
            clave: clave.text,
            nombreFamilia: familia.text.trim(),
            nombrePerfil: perfil.text.trim(),
          )
        : c.entrarConFirebase(correo.text.trim(), clave.text),
  );

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: formulario,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    'NoLoBotes',
                    style: texto.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    creando
                        ? 'Crea la cuenta de tu familia'
                        : 'Inicia sesión con la cuenta de tu familia',
                    style: texto.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (creando) ...[
                    TextFormField(
                      controller: familia,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la familia',
                      ),
                      textCapitalization: TextCapitalization.words,
                      maxLength: 60,
                      validator: (v) =>
                          _obligatorio(v, 'Escribe el nombre de la familia.'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextFormField(
                    controller: correo,
                    decoration: const InputDecoration(labelText: 'Correo'),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    validator: _validarCorreo,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: clave,
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      suffixIcon: IconButton(
                        tooltip: claveVisible
                            ? 'Ocultar contraseña'
                            : 'Mostrar contraseña',
                        icon: Icon(
                          claveVisible
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () =>
                            setState(() => claveVisible = !claveVisible),
                      ),
                    ),
                    obscureText: !claveVisible,
                    validator: _validarClave,
                  ),
                  if (creando) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: perfil,
                      decoration: const InputDecoration(
                        labelText: 'Tu nombre',
                        helperText:
                            'Será el primer perfil. Luego agregas a los demás.',
                      ),
                      textCapitalization: TextCapitalization.words,
                      maxLength: 30,
                      validator: (v) => _obligatorio(v, 'Escribe tu nombre.'),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: enviando ? null : enviar,
                    child: Text(
                      enviando
                          ? 'Un momento…'
                          : creando
                          ? 'Crear cuenta'
                          : 'Iniciar sesión',
                    ),
                  ),
                  // La segunda vía de RF-23. Solo aparece si la app se compiló con los
                  // datos del proyecto de Firebase; si no, no se promete lo que no hay.
                  if (ProveedorSesion.de(context).firebaseDisponible) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('o', style: texto.bodySmall),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: enviando ? null : enviarConFirebase,
                      icon: const Icon(Icons.local_fire_department_outlined),
                      label: Text(
                        creando
                            ? 'Crear cuenta con Firebase'
                            : 'Entrar con Firebase',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Con Firebase Authentication, la contraseña la comprueba Google '
                      'y el servidor NoLoBotes verifica su credencial.',
                      style: texto.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: enviando
                        ? null
                        : () => setState(() {
                            creando = !creando;
                            error = null;
                          }),
                    child: Text(
                      creando
                          ? 'Ya tengo una cuenta'
                          : 'Crear una cuenta nueva',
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
}
