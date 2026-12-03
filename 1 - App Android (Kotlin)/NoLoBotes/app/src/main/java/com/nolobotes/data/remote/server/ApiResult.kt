package com.nolobotes.data.remote.server

import com.google.gson.Gson
import com.google.gson.stream.MalformedJsonException
import com.nolobotes.domain.model.SyncProblemKind
import kotlinx.coroutines.CancellationException
import retrofit2.Response
import java.io.IOException
import java.io.InterruptedIOException

/** Resultado de una llamada al servidor ya clasificado: las capas de arriba no ven excepciones de red. */
sealed interface ApiResult<out T> {
    data class Success<T>(val data: T, val code: Int) : ApiResult<T>
    /** El servidor respondió con un código de error (4xx o 5xx). [message] sale de su JSON {"error": "..."}. */
    data class HttpError(val code: Int, val message: String) : ApiResult<Nothing>
    /** No hubo una respuesta utilizable: servidor apagado, tiempo agotado o JSON roto. */
    data class Failure(val kind: SyncProblemKind, val message: String) : ApiResult<Nothing>
}

/**
 * Ejecuta una función suspend de Retrofit y traduce la respuesta o la excepción a [ApiResult].
 * El orden de los catch importa: un JSON mal formado (MalformedJsonException) y el tiempo agotado
 * (InterruptedIOException) también son IOException, pero no significan "sin servidor".
 */
suspend fun <T : Any> apiCall(call: suspend () -> Response<T>): ApiResult<T> = try {
    val response = call()
    val body = response.body()
    when {
        !response.isSuccessful ->
            ApiResult.HttpError(response.code(), ServerErrors.message(response.code(), response.errorBody()?.string()))
        body == null -> ApiResult.Failure(SyncProblemKind.INESPERADO, "El servidor respondió sin datos (${response.code()}).")
        else -> ApiResult.Success(body, response.code())
    }
} catch (e: CancellationException) {
    throw e
} catch (_: MalformedJsonException) {
    ApiResult.Failure(SyncProblemKind.INESPERADO, "El servidor devolvió datos no válidos.")
} catch (_: InterruptedIOException) {
    ApiResult.Failure(SyncProblemKind.TIEMPO_AGOTADO, "El servidor tardó demasiado en responder.")
} catch (_: IOException) {
    ApiResult.Failure(SyncProblemKind.SIN_SERVIDOR, "No se pudo conectar con el servidor NoLoBotes.")
} catch (_: RuntimeException) {
    // Por ejemplo, JsonSyntaxException: el servidor respondió algo que no es el JSON esperado.
    ApiResult.Failure(SyncProblemKind.INESPERADO, "El servidor devolvió datos no válidos.")
}

/** Mensaje para el usuario según el código HTTP. Usa el {"error": "..."} del servidor cuando viene. */
object ServerErrors {
    private val gson = Gson()

    fun message(code: Int, body: String?): String {
        val fromServer = runCatching { gson.fromJson(body, ErrorDto::class.java)?.error }.getOrNull()?.takeIf { it.isNotBlank() }
        val text = fromServer ?: when (code) {
            400 -> "Los datos no son válidos"
            401, 403 -> "El servidor rechazó el acceso"
            404 -> "No existe en el servidor"
            408 -> "El servidor tardó demasiado"
            409 -> "Choca con un dato que ya está en el servidor"
            503 -> "El servidor no puede acceder a su base de datos"
            in 500..599 -> "Error interno del servidor"
            else -> "La solicitud no pudo completarse"
        }
        return "${text.trimEnd('.')} ($code)."
    }
}
