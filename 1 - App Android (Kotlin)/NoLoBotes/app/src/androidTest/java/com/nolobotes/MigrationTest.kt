package com.nolobotes

import androidx.room.testing.MigrationTestHelper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.nolobotes.data.local.NoLoBotesDatabase
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Una instalación con datos de la versión 0.1.0 (BD v1) se actualiza sin perder inventario ni historial. */
@RunWith(AndroidJUnit4::class)
class MigrationTest {
    private val dbName = "migration-test.db"
    @get:Rule val helper = MigrationTestHelper(InstrumentationRegistry.getInstrumentation(), NoLoBotesDatabase::class.java)

    @Test fun migrate1To2KeepsDataAndAllowsPartialRetires() {
        helper.createDatabase(dbName, 1).apply {
            execSQL("INSERT INTO categorias(categoriaId, nombre) VALUES (3, 'Lácteos')")
            execSQL("INSERT INTO alimentos VALUES ('a1', 3, 'Leche', 2.0, 'L', 'Refrigerador', 20000, 20003, 1, 0, 'LOCAL')")
            execSQL("INSERT INTO movimientos VALUES ('m1', 'a1', 'Leche', 1.0, 'L', 'CONSUMIDO', 1000)")
            close()
        }
        val db = helper.runMigrationsAndValidate(dbName, 2, true, NoLoBotesDatabase.MIGRATION_1_2)
        db.query("SELECT nombre, cantidad FROM alimentos WHERE idAlimento = 'a1'").use {
            assertTrue(it.moveToFirst()); assertEquals("Leche", it.getString(0)); assertEquals(2.0, it.getDouble(1), 0.0)
        }
        // En v1 el índice único lo impedía: ahora un alimento admite varios movimientos.
        db.execSQL("INSERT INTO movimientos VALUES ('m2', 'a1', 'Leche', 0.5, 'L', 'USADO', 2000)")
        db.query("SELECT COUNT(*) FROM movimientos WHERE idAlimento = 'a1'").use {
            assertTrue(it.moveToFirst()); assertEquals(2, it.getInt(0))
        }
        db.query("SELECT COUNT(*) FROM recetas").use { assertTrue(it.moveToFirst()); assertEquals(0, it.getInt(0)) }
    }

    /** 0.2.0 → 0.3.0: los retiros que ya existían quedan pendientes de subir al servidor; nada se pierde. */
    @Test fun migrate2To3KeepsDataAndMarksOldRetiresForUpload() {
        val name = "migration-2-3-test.db"
        helper.createDatabase(name, 2).apply {
            execSQL("INSERT INTO categorias(categoriaId, nombre) VALUES (3, 'Lácteos')")
            execSQL("INSERT INTO alimentos VALUES ('a1', 3, 'Leche', 1.5, 'L', 'Refrigerador', 20000, 20003, 1, 0, 'LOCAL')")
            execSQL("INSERT INTO movimientos VALUES ('m1', 'a1', 'Leche', 0.5, 'L', 'CONSUMIDO', 1000)")
            close()
        }
        val db = helper.runMigrationsAndValidate(name, 3, true, NoLoBotesDatabase.MIGRATION_2_3)
        db.query("SELECT syncState FROM movimientos WHERE idMovimiento = 'm1'").use {
            assertTrue(it.moveToFirst()); assertEquals("PENDIENTE", it.getString(0))
        }
        db.query("SELECT cantidad, syncState FROM alimentos WHERE idAlimento = 'a1'").use {
            assertTrue(it.moveToFirst()); assertEquals(1.5, it.getDouble(0), 0.0); assertEquals("LOCAL", it.getString(1))
        }
    }

    /** 0.4.0 → 0.6.0 (cuentas familiares): inventario e historial intactos; lo anterior queda sin autor. */
    @Test fun migrate3To4KeepsDataAndLeavesOldRowsWithoutAuthor() {
        val name = "migration-3-4-test.db"
        helper.createDatabase(name, 3).apply {
            execSQL("INSERT INTO categorias(categoriaId, nombre) VALUES (3, 'Lácteos')")
            execSQL("INSERT INTO alimentos VALUES ('a1', 3, 'Leche', 1.5, 'L', 'Refrigerador', 20000, 20003, 1, 0, 'SINCRONIZADO')")
            execSQL("INSERT INTO movimientos VALUES ('m1', 'a1', 'Leche', 0.5, 'L', 'CONSUMIDO', 1000, 'SINCRONIZADO')")
            close()
        }
        val db = helper.runMigrationsAndValidate(name, 4, true, NoLoBotesDatabase.MIGRATION_3_4)
        db.query("SELECT cantidad, syncState, registradoPorId, registradoPor FROM alimentos WHERE idAlimento = 'a1'").use {
            assertTrue(it.moveToFirst()); assertEquals(1.5, it.getDouble(0), 0.0); assertEquals("SINCRONIZADO", it.getString(1))
            assertTrue(it.isNull(2)); assertTrue(it.isNull(3))
        }
        db.query("SELECT cantidad, perfilId, perfilNombre FROM movimientos WHERE idMovimiento = 'm1'").use {
            assertTrue(it.moveToFirst()); assertEquals(0.5, it.getDouble(0), 0.0)
            assertTrue(it.isNull(1)); assertTrue(it.isNull(2))
        }
    }
}
