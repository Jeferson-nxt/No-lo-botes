package com.nolobotes.data.local.datastore

import android.content.Context
import androidx.datastore.preferences.preferencesDataStore
import androidx.datastore.preferences.SharedPreferencesMigration

// Una sola instancia por archivo. Migración preparada para futuras versiones heredadas.
val Context.settingsDataStore by preferencesDataStore(
    name = "settings",
    produceMigrations = { context -> listOf(SharedPreferencesMigration(context, "settings_legacy")) }
)
