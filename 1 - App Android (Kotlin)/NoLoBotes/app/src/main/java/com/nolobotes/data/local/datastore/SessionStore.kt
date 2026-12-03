package com.nolobotes.data.local.datastore

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.nolobotes.data.remote.ServerSession
import com.nolobotes.domain.model.*
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.runBlocking
import java.io.IOException

val Context.sessionDataStore: DataStore<Preferences> by preferencesDataStore("session")

/** Sesión de la familia en DataStore: el teléfono sigue conectado al abrir la app, también sin Internet. */
class SessionStore(private val store: DataStore<Preferences>) : ServerSession {
    private object Keys {
        val token = stringPreferencesKey("token")
        val familyId = stringPreferencesKey("family_id")
        val familyName = stringPreferencesKey("family_name")
        val familyEmail = stringPreferencesKey("family_email")
        val profiles = stringPreferencesKey("profiles")
        val activeProfile = stringPreferencesKey("active_profile")
        /** Última familia de este teléfono: sobrevive a una sesión vencida para no borrar sus datos al volver. */
        val lastFamily = stringPreferencesKey("last_family")
    }

    val session: Flow<AccountSession?> = store.data
        .catch { e -> if (e is IOException) emit(emptyPreferences()) else throw e }
        .map { prefs ->
            val token = prefs[Keys.token] ?: return@map null
            val id = prefs[Keys.familyId] ?: return@map null
            AccountSession(token, FamilyAccount(id, prefs[Keys.familyName].orEmpty(), prefs[Keys.familyEmail].orEmpty()),
                decodeProfiles(prefs[Keys.profiles].orEmpty()), prefs[Keys.activeProfile])
        }

    suspend fun lastFamilyId(): String? = store.data.first()[Keys.lastFamily]

    suspend fun save(session: AccountSession) {
        store.edit {
            it[Keys.token] = session.token
            it[Keys.familyId] = session.family.id
            it[Keys.familyName] = session.family.name
            it[Keys.familyEmail] = session.family.email
            it[Keys.profiles] = encodeProfiles(session.profiles)
            it[Keys.lastFamily] = session.family.id
            it.remove(Keys.activeProfile)
        }
    }

    suspend fun saveProfiles(profiles: List<Profile>) { store.edit { it[Keys.profiles] = encodeProfiles(profiles) } }
    suspend fun setActiveProfile(id: String?) {
        store.edit { if (id == null) it.remove(Keys.activeProfile) else it[Keys.activeProfile] = id }
    }
    suspend fun clear() { store.edit { it.clear() } }

    // OkHttp llama a estas dos en su propio hilo de red: esperar a DataStore no bloquea la interfaz.
    override fun token(): String? = runBlocking { store.data.first()[Keys.token] }
    override fun expired(token: String) {
        runBlocking {
            store.edit {
                if (it[Keys.token] == token) {
                    it.remove(Keys.token); it.remove(Keys.familyId); it.remove(Keys.familyName)
                    it.remove(Keys.familyEmail); it.remove(Keys.profiles); it.remove(Keys.activeProfile)
                }
            }
        }
    }

    companion object {
        // Un perfil por línea: id, tabulador y nombre. Los nombres no llevan saltos de línea ni tabuladores.
        internal fun encodeProfiles(profiles: List<Profile>) =
            profiles.joinToString("\n") { "${it.id}\t${it.name.replace(Regex("[\\t\\n]"), " ")}" }
        internal fun decodeProfiles(text: String) = text.lineSequence().filter { it.isNotBlank() }.mapNotNull { line ->
            val parts = line.split("\t", limit = 2)
            if (parts.size == 2) Profile(parts[0], parts[1]) else null
        }.toList()
    }
}
