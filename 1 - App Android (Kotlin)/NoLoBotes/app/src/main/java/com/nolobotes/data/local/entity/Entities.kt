package com.nolobotes.data.local.entity

import androidx.room.*

@Entity(tableName = "categorias")
data class CategoriaEntity(@PrimaryKey val categoriaId: Int, val nombre: String)
@Entity(tableName = "alimentos", foreignKeys = [ForeignKey(entity = CategoriaEntity::class,
    parentColumns = ["categoriaId"], childColumns = ["categoriaId"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("categoriaId"), Index(value = ["activo", "fechaVencimiento"])])
data class AlimentoEntity(@PrimaryKey val idAlimento: String, val categoriaId: Int,
    val nombre: String, val cantidad: Double, val unidad: String, val ubicacion: String,
    val fechaIngreso: Long, val fechaVencimiento: Long, val activo: Boolean,
    val updatedAt: Long, val syncState: String = "LOCAL",
    // v4: quién lo registró. Null en lo anterior a las cuentas familiares.
    val registradoPorId: String? = null, val registradoPor: String? = null)
// v2: el índice deja de ser único; un alimento admite varios retiros parciales.
// v3: syncState indica si el servidor ya confirmó el retiro (PENDIENTE → SINCRONIZADO).
@Entity(tableName = "movimientos", foreignKeys = [ForeignKey(entity = AlimentoEntity::class,
    parentColumns = ["idAlimento"], childColumns = ["idAlimento"], onDelete = ForeignKey.RESTRICT)],
    indices = [Index("idAlimento")])
data class MovimientoAlimentoEntity(@PrimaryKey val idMovimiento: String, val idAlimento: String,
    val nombreAlimento: String, val cantidad: Double, val unidad: String,
    val tipoResultado: String, val fechaResultado: Long,
    @ColumnInfo(defaultValue = "PENDIENTE") val syncState: String = "PENDIENTE",
    // v4: quién hizo el retiro. Null en lo anterior a las cuentas familiares.
    val perfilId: String? = null, val perfilNombre: String? = null)

// v2: caché de recetas (RecetaCache e IngredienteReceta del informe) para consultarlas sin Internet.
@Entity(tableName = "recetas")
data class RecetaEntity(@PrimaryKey val idReceta: String, val titulo: String, val imagenUrl: String?,
    val categoria: String?, val area: String?, val instrucciones: String?, val fuenteUrl: String?,
    val actualizadoEn: Long)
@Entity(tableName = "ingredientes_receta", primaryKeys = ["idReceta", "posicion"],
    foreignKeys = [ForeignKey(entity = RecetaEntity::class, parentColumns = ["idReceta"],
        childColumns = ["idReceta"], onDelete = ForeignKey.CASCADE)])
data class IngredienteRecetaEntity(val idReceta: String, val posicion: Int, val nombre: String, val medida: String)
/** Qué recetas devolvió la API para un ingrediente; permite repetir la búsqueda sin conexión. */
@Entity(tableName = "busquedas_receta", primaryKeys = ["termino", "idReceta"],
    foreignKeys = [ForeignKey(entity = RecetaEntity::class, parentColumns = ["idReceta"],
        childColumns = ["idReceta"], onDelete = ForeignKey.CASCADE)],
    indices = [Index("idReceta")])
data class BusquedaRecetaEntity(val termino: String, val idReceta: String, val posicion: Int, val fechaBusqueda: Long)
