package com.nolobotes.data.remote.server

import com.nolobotes.data.local.entity.*
import com.nolobotes.data.mapper.toEntity
import com.nolobotes.domain.model.*
import com.nolobotes.domain.validation.FoodValidator
import java.time.Instant
import java.time.LocalDate

// Room ↔ JSON del servidor. Fechas del alimento como "AAAA-MM-DD" y momentos como ISO 8601 (RN-18 en el teléfono).

fun AlimentoEntity.toRequest() = AlimentoRequest(idAlimento, categoriaId, nombre, cantidad, unidad, ubicacion,
    LocalDate.ofEpochDay(fechaIngreso).toString(), LocalDate.ofEpochDay(fechaVencimiento).toString(), activo, registradoPorId)

fun MovimientoAlimentoEntity.toRequest() = MovimientoRequest(idMovimiento, idAlimento, nombreAlimento, cantidad,
    unidad, tipoResultado, Instant.ofEpochMilli(fechaResultado).toString(), perfilId)

fun PerfilDto.toProfileOrNull(): Profile? =
    if (id.isNullOrBlank() || nombre.isNullOrBlank()) null else Profile(id, nombre)
fun SesionDto.toProfiles(): List<Profile> = perfiles.orEmpty().mapNotNull { it.toProfileOrNull() }

/** Null si falta algo: sin token o sin familia no se puede abrir una sesión. */
fun SesionDto.toSessionOrNull(): AccountSession? {
    val family = familia ?: return null
    if (token.isNullOrBlank() || family.id.isNullOrBlank()) return null
    return AccountSession(token, FamilyAccount(family.id, family.nombre.orEmpty(), family.correo.orEmpty()), toProfiles())
}

/** Alimento del servidor como fila de Room. Null si no cumple las reglas de la app: ese dato se ignora. */
fun AlimentoDto.toEntityOrNull(): AlimentoEntity? = runCatching {
    val food = Food(id!!, categoriaId!!, nombre!!, cantidad!!, unidad!!, ubicacion!!,
        LocalDate.parse(fechaIngreso), LocalDate.parse(fechaVencimiento), activo ?: true, SyncState.SINCRONIZADO,
        registradoPorId, registradoPor)
    FoodValidator.requireValid(food)
    food.toEntity(SyncState.SINCRONIZADO)
}.getOrNull()

fun MovimientoDto.toEntityOrNull(): MovimientoAlimentoEntity? = runCatching {
    MovimientoAlimentoEntity(id!!, alimentoId!!, nombreAlimento!!, cantidad!!, unidad!!,
        Outcome.valueOf(destino!!).name, Instant.parse(fecha).toEpochMilli(), SyncState.SINCRONIZADO.name,
        perfilId, perfil)
}.getOrNull()
