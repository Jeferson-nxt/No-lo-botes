import 'package:flutter/material.dart';

/// Estado de carga reutilizable, con texto accesible para TalkBack.
class CargaApp extends StatelessWidget {
  final String mensaje;
  const CargaApp({super.key, required this.mensaje});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: CargaEnLinea(mensaje: mensaje)),
  );
}

class CargaEnLinea extends StatelessWidget {
  final String mensaje;
  const CargaEnLinea({super.key, required this.mensaje});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(semanticsLabel: mensaje),
        const SizedBox(height: 20),
        Text(mensaje, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// Error recuperable: pantalla completa durante el inicio.
class ErrorApp extends StatelessWidget {
  final String titulo;
  final String mensaje;
  final VoidCallback onReintentar;
  const ErrorApp({
    super.key,
    required this.titulo,
    required this.mensaje,
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ErrorEnLinea(
        titulo: titulo,
        mensaje: mensaje,
        onReintentar: onReintentar,
      ),
    ),
  );
}

/// El mismo error dentro de una pantalla que ya tiene barra superior.
class ErrorEnLinea extends StatelessWidget {
  final String titulo;
  final String mensaje;
  final VoidCallback onReintentar;
  const ErrorEnLinea({
    super.key,
    required this.titulo,
    required this.mensaje,
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              titulo,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(mensaje, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    ),
  );
}
