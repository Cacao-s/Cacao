package com.ruru.cacao.db

import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Before
import org.junit.Test

class SchemaTest {

    private lateinit var db: CacaoDatabase
    private val now = "2026-11-02T00:00:00Z"

    @Before
    fun setUp() {
        val driver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY)
        driver.execute(null, "PRAGMA foreign_keys = ON", 0)
        CacaoDatabase.Schema.create(driver)
        db = CacaoDatabase(driver)
        db.ledgerQueries.insertMember("p1", "parent", "媽媽", null, "brown", "\$argon2id\$x", now, now)
        db.ledgerQueries.insertMember("c1", "child", "小安", "2017-03-12", "peach", null, now, now)
    }

    @Test
    fun balanceSkipsVoidedGroups() {
        val q = db.ledgerQueries
        q.insertEntry("e1", "e1", "c1", "savings", "income_onetime", 500, "2026-11-01", "p1", null, null, null, "p1", now)
        q.insertEntry("e2", "e2", "c1", "savings", "income_onetime", 5000, "2026-11-01", "p1", null, null, null, "p1", now)
        q.voidGroup("v1", "e2", "p1", now)

        assertEquals(500L, q.balance("c1", "savings").executeAsOne())
        assertEquals(0L, q.balance("c1", "wallet").executeAsOne())
    }

    @Test
    fun childNeedsBirthday() {
        assertThrows(Exception::class.java) {
            db.ledgerQueries.insertMember("c2", "child", "小明", null, "mint", null, now, now)
        }
    }

    @Test
    fun amountCannotBeZero() {
        assertThrows(Exception::class.java) {
            db.ledgerQueries.insertEntry("e3", "e3", "c1", "wallet", "wallet_expense", 0, "2026-11-01", null, null, null, null, "c1", now)
        }
    }

    private fun v1Driver(): JdbcSqliteDriver {
        val driver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY)
        java.io.File("../../shared/db/001_init.sql").readText()
            .split(";").map { it.lines().filterNot { l -> l.trimStart().startsWith("--") }.joinToString(" ").trim() }
            .filter { it.isNotEmpty() }
            .forEach { driver.execute(null, it, 0) }
        return driver
    }

    @Test
    fun migrationAssignsOldEldersWhenOnlyOneParent() {
        val driver = v1Driver()
        CacaoDatabase(driver).ledgerQueries.insertMember("p1", "parent", "媽媽", null, "brown", "h", now, now)
        CacaoDatabase(driver).ledgerQueries.insertMember("e1", "elder", "外婆", null, "mint", null, now, now)
        CacaoDatabase.Schema.migrate(driver, 1, CacaoDatabase.Schema.version)
        assertEquals("p1", CacaoDatabase(driver).memberQueries.elderSides().executeAsList().single().parent_id)
    }

    @Test
    fun migrationLeavesOldEldersUnassignedWithTwoParents() {
        val driver = v1Driver()
        val q = CacaoDatabase(driver).ledgerQueries
        q.insertMember("p1", "parent", "媽媽", null, "brown", "h", now, now)
        q.insertMember("p2", "parent", "爸爸", null, "sky", "h", now, now)
        q.insertMember("e1", "elder", "外婆", null, "mint", null, now, now)
        CacaoDatabase.Schema.migrate(driver, 1, CacaoDatabase.Schema.version)
        assertEquals(0, CacaoDatabase(driver).memberQueries.elderSides().executeAsList().size)
    }

    @Test
    fun oldRecordsGetTheIdsNewOnesUse() {
        val driver = v1Driver()
        val old = CacaoDatabase(driver)
        old.ledgerQueries.insertMember("mom", "parent", "媽媽", null, "brown", "h", now, now)
        old.ledgerQueries.insertMember("ann", "child", "小安", "2017-03-12", "peach", null, now, now)
        old.allowanceQueries.insert("s", "ann", "mom", 10, "daily", null, null, "2026-11-01", now, now)
        old.ledgerQueries.insertAllowanceEntry("r1", "r1", "ann", 10, "2026-11-01", "mom", "s", "2026-11-01", now)
        old.ledgerQueries.insertAllowanceEntry("r2", "r2", "ann", 10, "2026-11-02", "mom", "s", "2026-11-02", now)
        old.taskQueries.insert("t1", "b", "ann", "洗碗", 50, "mom", "mom", now, now)
        old.ledgerQueries.insertEntry("r3", "g3", "ann", "savings", "income_task", 50, "2026-11-02", "mom", null, null, null, "mom", now)
        old.taskQueries.insertCompletion("c1", "t1", "mom", "g3", now)
        old.ledgerQueries.voidGroup("v1", "r2", "mom", now)
        CacaoDatabase.Schema.migrate(driver, 3, CacaoDatabase.Schema.version)

        val entries = CacaoDatabase(driver).ledgerQueries.entriesForChild("ann", listOf("savings")).executeAsList()
        assertEquals(setOf("s:2026-11-01", "s:2026-11-02", "t1"), entries.map { it.id }.toSet())
        assertEquals(entries.map { it.id }, entries.map { it.group_id })
        assertEquals("the same record is void", 60L, CacaoDatabase(driver).ledgerQueries.balance("ann", "savings").executeAsOne())
    }

    @Test
    fun migratesV1ToCurrent() {
        val driver = v1Driver()
        CacaoDatabase.Schema.migrate(driver, 1, CacaoDatabase.Schema.version)
        val migrated = CacaoDatabase(driver)
        migrated.ledgerQueries.insertMember("c1", "child", "小安", "2017-03-12", "peach", null, now, now)
        migrated.taskQueries.insertProposal("tp1", "c1", "洗碗", now, now)
        assertEquals(1, migrated.taskQueries.proposalsAll().executeAsList().size)
        assertEquals(4L, CacaoDatabase.Schema.version)
    }
}
