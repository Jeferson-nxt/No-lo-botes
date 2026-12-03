package com.nolobotes.data.mapper

import com.nolobotes.data.local.entity.*
import com.nolobotes.domain.model.*
import java.time.LocalDate

// Fechas civiles: epochDay, no milisegundos. updatedAt/fechaResultado sí son epochMillis.
fun AlimentoEntity.toDomain() = Food(idAlimento, categoriaId, nombre, cantidad, unidad, ubicacion,
    LocalDate.ofEpochDay(fechaIngreso), LocalDate.ofEpochDay(fechaVencimiento), activo,
    SyncState.entries.firstOrNull { it.name == syncState } ?: SyncState.LOCAL, registradoPorId, registradoPor)
fun Food.toEntity(syncState: SyncState = SyncState.LOCAL) = AlimentoEntity(id, categoryId, name.trim(), quantity, unit,
    location, entryDate.toEpochDay(), expirationDate.toEpochDay(), active, System.currentTimeMillis(), syncState.name,
    registeredById, registeredBy)
fun MovimientoAlimentoEntity.toDomain() = Movement(idMovimiento, idAlimento, nombreAlimento,
    cantidad, unidad, Outcome.valueOf(tipoResultado), fechaResultado, perfilNombre)
