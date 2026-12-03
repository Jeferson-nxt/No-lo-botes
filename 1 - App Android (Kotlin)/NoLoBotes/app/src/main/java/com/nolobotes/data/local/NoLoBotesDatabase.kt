package com.nolobotes.data.local

import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.nolobotes.data.local.dao.AlimentoDao
import com.nolobotes.data.local.dao.RecetaDao
import com.nolobotes.data.local.dao.SyncDao
import com.nolobotes.data.local.entity.*
import com.nolobotes.domain.model.Catalog

@Database(entities = [CategoriaEntity::class, AlimentoEntity::class, MovimientoAlimentoEntity::class,
    RecetaEntity::class, IngredienteRecetaEntity::class, BusquedaRecetaEntity::class],
    version = 4, exportSchema = true)
abstract class NoLoBotesDatabase : RoomDatabase() {
    abstract fun alimentoDao(): AlimentoDao
    abstract fun recetaDao(): RecetaDao
    abstract fun syncDao(): SyncDao
    companion object {
        val seedCallback = object : Callback() {
            override fun onCreate(db: SupportSQLiteDatabase) {
                super.onCreate(db)
                Catalog.categories.forEach {
                    db.execSQL("INSERT INTO categorias(categoriaId, nombre) VALUES (?, ?)", arrayOf<Any>(it.id, it.name))
                }
            }
        }
        /**
         * v1 → v2 sin perder datos: permite varios movimientos por alimento (retiro parcial)
         * y crea la caché de recetas. El SQL coincide con app/schemas/.../2.json.
         */
        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("DROP INDEX IF EXISTS `index_movimientos_idAlimento`")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_movimientos_idAlimento` ON `movimientos` (`idAlimento`)")
                db.execSQL("CREATE TABLE IF NOT EXISTS `recetas` (`idReceta` TEXT NOT NULL, `titulo` TEXT NOT NULL, " +
                    "`imagenUrl` TEXT, `categoria` TEXT, `area` TEXT, `instrucciones` TEXT, `fuenteUrl` TEXT, " +
                    "`actualizadoEn` INTEGER NOT NULL, PRIMARY KEY(`idReceta`))")
                db.execSQL("CREATE TABLE IF NOT EXISTS `ingredientes_receta` (`idReceta` TEXT NOT NULL, " +
                    "`posicion` INTEGER NOT NULL, `nombre` TEXT NOT NULL, `medida` TEXT NOT NULL, " +
                    "PRIMARY KEY(`idReceta`, `posicion`), FOREIGN KEY(`idReceta`) REFERENCES `recetas`(`idReceta`) " +
                    "ON UPDATE NO ACTION ON DELETE CASCADE )")
                db.execSQL("CREATE TABLE IF NOT EXISTS `busquedas_receta` (`termino` TEXT NOT NULL, " +
                    "`idReceta` TEXT NOT NULL, `posicion` INTEGER NOT NULL, `fechaBusqueda` INTEGER NOT NULL, " +
                    "PRIMARY KEY(`termino`, `idReceta`), FOREIGN KEY(`idReceta`) REFERENCES `recetas`(`idReceta`) " +
                    "ON UPDATE NO ACTION ON DELETE CASCADE )")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_busquedas_receta_idReceta` ON `busquedas_receta` (`idReceta`)")
            }
        }
        /**
         * v2 → v3 (app 0.3.0, respaldo en el servidor): los retiros guardan si el servidor ya los confirmó.
         * Los de antes quedan PENDIENTE y se suben en la primera sincronización. alimentos.syncState ya existía
         * ('LOCAL' = nunca subido), así que no cambia.
         */
        val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `movimientos` ADD COLUMN `syncState` TEXT NOT NULL DEFAULT 'PENDIENTE'")
            }
        }
        /** v3 → v4 (cuentas familiares): quién registró cada alimento y quién hizo cada retiro. Lo anterior queda sin autor. */
        val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `alimentos` ADD COLUMN `registradoPorId` TEXT")
                db.execSQL("ALTER TABLE `alimentos` ADD COLUMN `registradoPor` TEXT")
                db.execSQL("ALTER TABLE `movimientos` ADD COLUMN `perfilId` TEXT")
                db.execSQL("ALTER TABLE `movimientos` ADD COLUMN `perfilNombre` TEXT")
            }
        }
    }
}
