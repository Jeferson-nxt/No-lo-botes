package com.nolobotes.data.remote

import okhttp3.Interceptor
import okhttp3.Response

/** Lo que el cliente HTTP necesita saber de la sesión. */
interface ServerSession {
    fun token(): String?
    /** El servidor rechazó [token]: la app debe volver a pedir el ingreso. */
    fun expired(token: String)
}

/**
 * Agrega "Authorization: Bearer" a cada solicitud al servidor NoLoBotes. Un 401 sin token es una contraseña
 * equivocada en el ingreso y no cierra nada; un 401 con token significa que la sesión ya no vale.
 */
class SessionInterceptor(private val session: ServerSession) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val token = session.token() ?: return chain.proceed(chain.request())
        val response = chain.proceed(chain.request().newBuilder().header("Authorization", "Bearer $token").build())
        if (response.code == 401) session.expired(token)
        return response
    }
}
