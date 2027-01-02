package com.ruru.cacao.backup

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import app.cash.sqldelight.db.QueryResult
import app.cash.sqldelight.driver.android.AndroidSqliteDriver
import com.ruru.cacao.data.LedgerRepository
import com.ruru.cacao.data.MemberRepository
import com.ruru.cacao.db.CacaoDatabase
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = android.app.Application::class)
class BackupMergeTest {

    private val context: Context = RuntimeEnvironment.getApplication()

    private inner class Phone(name: String) {
        val driver = AndroidSqliteDriver(CacaoDatabase.Schema, context, name)
        val backup = BackupManager(context, driver)
        val members = MemberRepository(CacaoDatabase(driver))
        val ledger = LedgerRepository(CacaoDatabase(driver))
    }

    /** android-v3.cacao was written before the ids were fixed, so it has to be upgraded on the way in. */
    @Test
    fun anOlderBackupOfTheSameFamilyIsUpgradedAndMerged() {
        val old = File(System.getProperty("cacao.sharedDir"), "test-cases/android-v3.cacao").readBytes()
        val phone = Phone("phone.db")
        phone.members.createParent("別人", "1234")
        assertEquals(ImportResult.OtherFamily, phone.backup.merge(old, null))
        assertEquals(1, phone.members.members().size)

        phone.driver.execute(null, "UPDATE member SET id = 'm1'", 0)
        assertEquals(ImportResult.Ok, phone.backup.merge(old, null))
        assertEquals(ImportResult.Ok, phone.backup.merge(old, null))
        assertEquals(1500, phone.ledger.balances("c1").savings)
        assertEquals(emptyList<String>(), context.cacheDir.list().orEmpty().filter { it.startsWith("import-candidate") })
    }

    /** Android 8 to 10 carry SQLite 3.18 to 3.22, where VACUUM INTO is a syntax error. */
    @Test
    fun aBackupHoldsWhatIsStillInTheWriteAheadLog() {
        val phone = Phone(BackupManager.DB_NAME)
        phone.driver.executeQuery(null, "PRAGMA journal_mode = WAL", { it.next(); QueryResult.Value(assertEquals("wal", it.getString(0))) }, 0)
        phone.members.createParent("媽媽", "1234")
        val log = File(context.getDatabasePath(BackupManager.DB_NAME).path + "-wal")
        assertTrue("the new parent is only in the log", log.length() > 0)

        val backup = phone.backup.snapshot()
        phone.members.createParent("爸爸", "4321")
        phone.driver.execute(null, "DELETE FROM member WHERE name = '媽媽'", 0)

        val unpacked = File(context.cacheDir, "check.db").apply { writeBytes((BackupCodec.unpack(backup, null, CacaoDatabase.Schema.version) as UnpackResult.Ok).database) }
        SQLiteDatabase.openDatabase(unpacked.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("SELECT name FROM member", null).use { rows ->
                assertEquals(1, rows.count)
                rows.moveToFirst()
                assertEquals("媽媽", rows.getString(0))
            }
        }
        assertEquals(emptyList<String>(), context.cacheDir.list().orEmpty().filter { it.startsWith("snapshot-") })
    }
}
