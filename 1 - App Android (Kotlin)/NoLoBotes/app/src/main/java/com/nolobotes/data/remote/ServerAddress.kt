package com.nolobotes.data.remote

import android.os.Build

/**
 * Dirección real del servidor según dónde corre la app.
 * En el emulador, "localhost" es el propio emulador: la PC se ve como 10.0.2.2, sin necesidad de "adb reverse".
 * En un celular por USB se deja "localhost" (requiere "adb reverse tcp:3000 tcp:3000").
 */
object ServerAddress {
    private const val EMULATOR_HOST = "10.0.2.2"
    private val localHost = Regex("^(https?://)(localhost|127\\.0\\.0\\.1)(?=[:/])")

    fun resolve(configured: String, emulator: Boolean = isEmulator()): String =
        if (emulator) configured.replaceFirst(localHost, "$1$EMULATOR_HOST") else configured

    private fun isEmulator(): Boolean =
        Build.HARDWARE in setOf("ranchu", "goldfish") || Build.FINGERPRINT.startsWith("generic") ||
            Build.PRODUCT.startsWith("sdk_gphone") || Build.PRODUCT.contains("emulator")
}
