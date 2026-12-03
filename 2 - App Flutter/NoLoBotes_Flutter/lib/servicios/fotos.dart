import 'package:image_picker/image_picker.dart';

import 'api_nolobotes.dart';

/// Una foto ya elegida y reducida, lista para subir.
class FotoElegida {
  final List<int> bytes;
  final String tipo;
  const FotoElegida(this.bytes, this.tipo);
}

/// De dónde sale una foto: la cámara o la galería del teléfono.
/// Se declara aparte de la implementación real para que las pruebas no
/// necesiten cámara ni permisos.
abstract class SelectorDeFotos {
  bool get disponible;
  Future<FotoElegida?> tomarConCamara();
  Future<FotoElegida?> elegirDeGaleria();
}

/// En un entorno sin cámara ni galería (las pruebas, o un escritorio):
/// la app sigue funcionando y simplemente no ofrece poner fotos.
class SelectorNulo implements SelectorDeFotos {
  const SelectorNulo();

  @override
  bool get disponible => false;

  @override
  Future<FotoElegida?> tomarConCamara() async => null;

  @override
  Future<FotoElegida?> elegirDeGaleria() async => null;
}

/// Selector real, con `image_picker`.
///
/// La imagen se reduce **en el teléfono** antes de subirla: una foto de cámara
/// pesa varios MB y para una miniatura de inventario sobra con 1024 px. Así la
/// subida es rápida con datos móviles y nunca se acerca al límite del servidor.
class SelectorImagePicker implements SelectorDeFotos {
  static const anchoMaximo = 1024.0;
  static const altoMaximo = 1024.0;
  static const calidad = 80;

  final ImagePicker _selector;
  SelectorImagePicker({ImagePicker? selector})
    : _selector = selector ?? ImagePicker();

  @override
  bool get disponible => true;

  @override
  Future<FotoElegida?> tomarConCamara() => _pedir(ImageSource.camera);

  @override
  Future<FotoElegida?> elegirDeGaleria() => _pedir(ImageSource.gallery);

  Future<FotoElegida?> _pedir(ImageSource origen) async {
    final XFile? archivo = await _selector.pickImage(
      source: origen,
      maxWidth: anchoMaximo,
      maxHeight: altoMaximo,
      imageQuality: calidad,
    );
    // Null significa que la persona canceló: no es un error.
    if (archivo == null) return null;
    final bytes = await archivo.readAsBytes();
    return FotoElegida(bytes, _tipoDe(archivo));
  }

  /// `image_picker` recomprime a JPEG al aplicar imageQuality, pero el tipo que
  /// declara el archivo manda; PNG y WebP también los acepta el servidor.
  static String _tipoDe(XFile archivo) {
    final declarado = archivo.mimeType?.toLowerCase();
    if (declarado != null && AlmacenFotos.tiposAceptados.contains(declarado)) {
      return declarado;
    }
    final nombre = archivo.name.toLowerCase();
    if (nombre.endsWith('.png')) return 'image/png';
    if (nombre.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}

/// Dónde viven las fotos.
///
/// Hoy las guarda el propio servidor NoLoBotes, junto al resto de los datos de
/// la familia. Si algún día se usa Firebase Storage, basta otra implementación
/// de esta clase: ni las pantallas ni el repositorio cambian.
abstract class AlmacenFotos {
  static const tiposAceptados = {'image/jpeg', 'image/png', 'image/webp'};

  Future<void> guardar(String idAlimento, FotoElegida foto);
  Future<void> borrar(String idAlimento);

  /// Dirección para mostrar la foto, o null si ese alimento no tiene.
  Uri? direccion(String idAlimento, {DateTime? version});

  /// Encabezados que hacen falta para descargarla.
  Map<String, String> get encabezados;
}

/// Las fotos las guarda el servidor NoLoBotes en PostgreSQL, con la misma
/// sesión y el mismo aislamiento por familia que el resto del inventario.
class AlmacenFotosServidor implements AlmacenFotos {
  final ApiNoLoBotes api;
  const AlmacenFotosServidor(this.api);

  @override
  Future<void> guardar(String idAlimento, FotoElegida foto) =>
      api.subirFoto(idAlimento, foto.bytes, foto.tipo);

  @override
  Future<void> borrar(String idAlimento) => api.borrarFoto(idAlimento);

  @override
  Uri? direccion(String idAlimento, {DateTime? version}) =>
      api.urlFoto(idAlimento, version: version);

  @override
  Map<String, String> get encabezados => api.encabezadosDeFoto;
}
