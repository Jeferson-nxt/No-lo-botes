package com.nolobotes.data.remote.server

import retrofit2.Response
import retrofit2.http.*

/**
 * API REST propia (NoLoBotes_Servidor: Node.js + Express + PostgreSQL). Cada función es suspend: Retrofit hace
 * la llamada fuera del hilo principal y la corrutina continúa cuando llega la respuesta. Response<T> deja leer
 * el código HTTP y el cuerpo de error {"error": "..."}.
 */
interface NoLoBotesApiService {
    /** GET estado → servicio, versión y si la base de datos responde (503 si no). */
    @GET("estado")
    suspend fun estado(): Response<EstadoDto>

    /** POST auth/ingreso → 200 con token, familia y perfiles; 401 si el correo o la contraseña no coinciden. */
    @POST("auth/ingreso")
    suspend fun ingresar(@Body datos: IngresoRequest): Response<SesionDto>

    /** POST auth/firebase → cambia el ID token de Firebase por la misma sesión (200, o 201 la primera vez). */
    @POST("auth/firebase")
    suspend fun ingresarConFirebase(@Body datos: FirebaseRequest): Response<SesionDto>

    /** POST auth/registro → 201 con la familia nueva; 409 si el correo ya existe. */
    @POST("auth/registro")
    suspend fun registrar(@Body datos: RegistroRequest): Response<SesionDto>

    /** GET auth/sesion → la familia y sus perfiles. */
    @GET("auth/sesion")
    suspend fun sesionActual(): Response<SesionDto>

    /** POST auth/salir → invalida el token de este teléfono. */
    @POST("auth/salir")
    suspend fun salir(): Response<MensajeDto>

    /** POST perfiles → 201 con el integrante nuevo; 409 si el nombre ya existe. */
    @POST("perfiles")
    suspend fun crearPerfil(@Body datos: PerfilRequest): Response<PerfilDto>

    /** GET alimentos?estado=todos → inventario del servidor; demora (ms) solo para probar el tiempo de espera. */
    @GET("alimentos")
    suspend fun listarAlimentos(@Query("estado") estado: String, @Query("demora") demoraMs: Long?): Response<List<AlimentoDto>>

    /** GET alimentos/{id} → un alimento; 404 si no existe. */
    @GET("alimentos/{id}")
    suspend fun obtenerAlimento(@Path("id") id: String): Response<AlimentoDto>

    /** POST alimentos → 201 con el alimento creado; 400 si los datos no son válidos; 409 si el id ya existe. */
    @POST("alimentos")
    suspend fun crearAlimento(@Body alimento: AlimentoRequest): Response<AlimentoDto>

    /** PUT alimentos/{id} → 200 con el estado nuevo; 404 si el servidor no lo tiene. */
    @PUT("alimentos/{id}")
    suspend fun actualizarAlimento(@Path("id") id: String, @Body alimento: AlimentoRequest): Response<AlimentoDto>

    /** DELETE alimentos/{id} → 200; 404 si no existe; 409 si tiene retiros registrados. */
    @DELETE("alimentos/{id}")
    suspend fun eliminarAlimento(@Path("id") id: String): Response<MensajeDto>

    /** GET movimientos → los retiros guardados en el servidor. */
    @GET("movimientos")
    suspend fun listarMovimientos(): Response<List<MovimientoDto>>

    /** POST movimientos → 201; 404 si el alimento no existe; 409 si el retiro ya estaba. */
    @POST("movimientos")
    suspend fun registrarMovimiento(@Body movimiento: MovimientoRequest): Response<MovimientoDto>
}
