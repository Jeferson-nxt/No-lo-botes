package com.nolobotes.data.remote.server

// DTO: la forma exacta del JSON del servidor (ver NoLoBotes_Servidor/CONTRATO_API.md). Los de respuesta tienen
// todos los campos anulables porque Gson no valida; ServerMappers los revisa antes de llegar a Room o al dominio.

data class AlimentoDto(
    val id: String?, val categoriaId: Int?, val categoria: String?, val nombre: String?, val cantidad: Double?,
    val unidad: String?, val ubicacion: String?, val fechaIngreso: String?, val fechaVencimiento: String?,
    val activo: Boolean?, val creadoEn: String?, val actualizadoEn: String?,
    val registradoPorId: String? = null, val registradoPor: String? = null
)

/** Cuerpo de POST y PUT. En PUT el id va en la ruta, así que se envía null (Gson omite los null). */
data class AlimentoRequest(
    val id: String?, val categoriaId: Int, val nombre: String, val cantidad: Double, val unidad: String,
    val ubicacion: String, val fechaIngreso: String, val fechaVencimiento: String, val activo: Boolean,
    val perfilId: String? = null
)

data class MovimientoDto(
    val id: String?, val alimentoId: String?, val nombreAlimento: String?, val cantidad: Double?,
    val unidad: String?, val destino: String?, val fecha: String?,
    val perfilId: String? = null, val perfil: String? = null
)

data class MovimientoRequest(
    val id: String, val alimentoId: String, val nombreAlimento: String, val cantidad: Double,
    val unidad: String, val destino: String, val fecha: String, val perfilId: String? = null
)

data class IngresoRequest(val correo: String, val clave: String)
data class FirebaseRequest(val idToken: String)
data class RegistroRequest(val nombreFamilia: String, val correo: String, val clave: String, val nombrePerfil: String)
data class PerfilRequest(val nombre: String)
data class FamiliaDto(val id: String?, val nombre: String?, val correo: String?)
data class PerfilDto(val id: String?, val nombre: String?)
/** Respuesta de ingreso y registro; GET auth/sesion la entrega sin token. */
data class SesionDto(val token: String?, val familia: FamiliaDto?, val perfiles: List<PerfilDto>?)

data class EstadoDto(
    val servicio: String?, val version: String?, val estado: String?, val baseDeDatos: String?, val alimentosActivos: Int?
)

data class MensajeDto(val mensaje: String?, val id: String?)

/** Forma de todos los errores del servidor: {"error": "...", "detalles": ["..."]}. */
data class ErrorDto(val error: String?, val detalles: List<String>?)
