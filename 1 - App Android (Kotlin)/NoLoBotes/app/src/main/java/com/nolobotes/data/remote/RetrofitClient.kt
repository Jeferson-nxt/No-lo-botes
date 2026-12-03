package com.nolobotes.data.remote

import com.nolobotes.BuildConfig
import com.nolobotes.data.remote.server.NoLoBotesApiService
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import java.util.concurrent.TimeUnit

/**
 * Configuración centralizada de Retrofit para los dos servicios web de la app: TheMealDB (recetas) y el
 * servidor NoLoBotes (respaldo del inventario). Un solo OkHttpClient: reutiliza conexiones y aplica los
 * mismos tiempos máximos. En debug registra cada solicitud en Logcat (método, URL, código y ms; sin cuerpos).
 */
object RetrofitClient {
    private val http: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .callTimeout(20, TimeUnit.SECONDS)
            .apply { if (BuildConfig.DEBUG) addInterceptor(HttpLoggingInterceptor().setLevel(HttpLoggingInterceptor.Level.BASIC)) }
            .build()
    }

    // Las URL llegan desde BuildConfig (app/build.gradle.kts); no se escriben en las pantallas.
    fun mealDb(baseUrl: String): MealDbApi {
        require(baseUrl.startsWith("https://") && baseUrl.endsWith("/")) { "Usa una URL HTTPS válida terminada en /." }
        return retrofit(baseUrl).create(MealDbApi::class.java)
    }

    /** HTTP sin cifrar solo llega al servidor de la propia PC: lo limita res/xml/network_security_config.xml. */
    fun server(baseUrl: String, session: ServerSession): NoLoBotesApiService {
        require(baseUrl.startsWith("http") && baseUrl.endsWith("/")) { "Usa la URL del servidor terminada en /." }
        // El token solo viaja al servidor NoLoBotes, nunca a TheMealDB.
        val client = http.newBuilder().addInterceptor(SessionInterceptor(session)).build()
        return retrofit(baseUrl, client).create(NoLoBotesApiService::class.java)
    }

    private fun retrofit(baseUrl: String, client: OkHttpClient = http): Retrofit = Retrofit.Builder()
        .baseUrl(baseUrl)
        .client(client)
        .addConverterFactory(GsonConverterFactory.create())
        .build()
}
