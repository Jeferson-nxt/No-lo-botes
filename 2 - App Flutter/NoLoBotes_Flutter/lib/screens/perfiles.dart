import 'package:flutter/material.dart';

import '../servicios/api_nolobotes.dart';
import '../widgets/proveedor_sesion.dart';
import 'comunes.dart';

/// «¿Quién eres?»: cada integrante elige su perfil al entrar.
class PantallaPerfiles extends StatelessWidget {
  const PantallaPerfiles({super.key});

  Future<void> agregar(BuildContext context) async {
    final controlador = ProveedorSesion.de(context);
    final nombre = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogoPerfil(),
    );
    if (nombre == null || nombre.isEmpty) return;
    try {
      await controlador.agregarPerfil(nombre);
    } on ApiException catch (e) {
      if (context.mounted) mostrarMensaje(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controlador = ProveedorSesion.de(context);
    final sesion = controlador.sesion;
    if (sesion == null) return const SizedBox.shrink();
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(sesion.familia.nombre),
        actions: [
          TextButton(
            onPressed: controlador.cerrarSesion,
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('¿Quién eres?', style: texto.headlineSmall),
          const SizedBox(height: 4),
          const Text('Así la familia sabe quién registró o usó cada alimento.'),
          const SizedBox(height: 16),
          for (final perfil in sesion.perfiles)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(perfil.inicial)),
                title: Text(perfil.nombre),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => controlador.elegirPerfil(perfil),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => agregar(context),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Agregar integrante'),
          ),
        ],
      ),
    );
  }
}

class _DialogoPerfil extends StatefulWidget {
  const _DialogoPerfil();

  @override
  State<_DialogoPerfil> createState() => _DialogoPerfilState();
}

class _DialogoPerfilState extends State<_DialogoPerfil> {
  final nombre = TextEditingController();

  @override
  void dispose() {
    nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nuevo integrante'),
    content: TextField(
      controller: nombre,
      autofocus: true,
      maxLength: 30,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(labelText: 'Nombre'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, nombre.text.trim()),
        child: const Text('Agregar'),
      ),
    ],
  );
}
