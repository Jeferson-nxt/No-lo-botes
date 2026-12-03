package com.nolobotes.data.local.preferences

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Ejemplo académico acotado de SharedPreferences. No guarda credenciales ni inventario. */
class LegacyTipPreferences(context: Context) {
    private val prefs = context.getSharedPreferences("nolobotes_ui_legacy", Context.MODE_PRIVATE)
    fun isTipVisible(): Boolean = prefs.getBoolean("welcome_tip_visible", true)
    suspend fun setTipVisible(visible: Boolean) = withContext(Dispatchers.IO) {
        check(prefs.edit().putBoolean("welcome_tip_visible", visible).commit()) {
            "No se pudo guardar la preferencia."
        }
    }
}
