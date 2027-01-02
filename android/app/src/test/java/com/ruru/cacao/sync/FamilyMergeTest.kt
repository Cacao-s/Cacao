package com.ruru.cacao.sync

import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import com.ruru.cacao.data.AllowanceRepository
import com.ruru.cacao.data.GoalRepository
import com.ruru.cacao.data.LedgerRepository
import com.ruru.cacao.data.LedgerResult
import com.ruru.cacao.data.MemberRepository
import com.ruru.cacao.data.ScheduleInput
import com.ruru.cacao.data.TaskRepository
import com.ruru.cacao.data.TaskResult
import com.ruru.cacao.db.CacaoDatabase
import com.ruru.cacao.domain.Period
import java.io.File
import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

private val sharedDir = File(System.getProperty("cacao.sharedDir") ?: error("cacao.sharedDir is not set"))
private val script = File(sharedDir, "sync/merge.sql").readText()

private fun JdbcSqliteDriver.rows(sql: String): List<List<String?>> =
    getConnection().createStatement().use { statement ->
        val result = statement.executeQuery(sql)
        generateSequence { if (result.next()) (1..result.metaData.columnCount).map(result::getString) else null }.toList()
    }

private fun JdbcSqliteDriver.everything(): Map<String, List<List<String?>>> =
    rows("SELECT name FROM sqlite_master WHERE type = 'table'").map { it.single()!! }
        .associateWith { rows("SELECT * FROM $it ORDER BY 1") }

private fun newPhone(): JdbcSqliteDriver = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY).also {
    it.execute(null, "PRAGMA foreign_keys = ON", 0)
    CacaoDatabase.Schema.create(it)
}

class FamilyMergeTest {

    @get:Rule
    val folder = TemporaryFolder()

    @Serializable
    private data class CaseFile(val family: List<String>, val cases: List<Case>)

    @Serializable
    private data class Case(val name: String, val mine: List<String>, val theirs: List<String>, val expect: List<Expected>)

    @Serializable
    private data class Expected(val sql: String, val rows: List<List<JsonPrimitive>>)

    private val file = Json { ignoreUnknownKeys = true }
        .decodeFromString<CaseFile>(File(sharedDir, "test-cases/merge.json").readText())

    private fun phone(steps: List<String>) = newPhone().also { driver ->
        (file.family + steps).forEach { driver.execute(null, it, 0) }
    }

    private fun JdbcSqliteDriver.copy(): File = File(folder.root, "${System.nanoTime()}.db").also {
        execute(null, "VACUUM INTO '${it.path}'", 0)
    }

    private fun JdbcSqliteDriver.merge(other: File) = assertTrue(FamilyMerge(this, script).merge(other))

    @Test
    fun bothPhonesEndUpTheSame() = file.cases.forEach { case ->
        val mine = phone(case.mine)
        val theirs = phone(case.theirs)
        val before = mine.copy()
        mine.merge(theirs.copy())
        theirs.merge(before)
        val merged = mine.everything()
        assertEquals(case.name, merged, theirs.everything())
        mine.merge(theirs.copy())
        assertEquals("${case.name}: a second merge changes nothing", merged, mine.everything())
        case.expect.forEach { expected ->
            assertEquals(
                "${case.name}: ${expected.sql}",
                expected.rows.map { row -> row.map { if (it is JsonNull) null else it.content.asNumberOrText() } },
                mine.rows(expected.sql).map { row -> row.map { it?.asNumberOrText() } },
            )
        }
    }

    private fun String.asNumberOrText(): Any = toDoubleOrNull() ?: this

    @Test
    fun everyTableIsMerged() = newPhone().everything().keys.forEach {
        assertTrue(it, script.contains("FROM other.$it WHERE"))
    }

    @Test
    fun anotherFamilyIsRefused() {
        val mine = phone(emptyList())
        val stranger = newPhone()
        MemberRepository(CacaoDatabase(stranger)).createParent("別人", "1234")
        val before = mine.everything()
        assertFalse(FamilyMerge(mine, script).merge(stranger.copy()))
        assertEquals(before, mine.everything())
    }

    /** Two phones of one family, both started from the same backup. */
    private class Phone(val driver: JdbcSqliteDriver) {
        var date: LocalDate = LocalDate.parse("2026-11-02")
        private val clock = object : Clock() {
            override fun getZone(): ZoneId = ZoneOffset.UTC
            override fun withZone(zone: ZoneId?): Clock = this
            override fun instant(): Instant = date.atTime(9, 0).toInstant(ZoneOffset.UTC)
        }
        private val db = CacaoDatabase(driver)
        val members = MemberRepository(db, clock)
        val goals = GoalRepository(db, clock)
        val ledger = LedgerRepository(db, clock) { goals.states(it) }.also { goals.ledger = it }
        val tasks = TaskRepository(db, ledger, clock)
        val allowance = AllowanceRepository(db, clock)
    }

    private lateinit var mom: String
    private lateinit var ann: String

    private fun twoPhones(): Pair<Phone, Phone> {
        val mine = Phone(newPhone())
        mom = mine.members.createParent("媽媽", "1234").first
        ann = mine.members.createChild("小安", "2017-03-12")
        assertTrue(mine.allowance.create(ann, ScheduleInput(mom, 100, Period.WEEKLY, 1, null, LocalDate.parse("2026-11-09"))))
        mine.tasks.create("洗碗", 50, mom, listOf(ann), mom)
        mine.tasks.propose(ann, "洗車")
        mine.ledger.addIncome(ann, 1000, mom, mom)
        val theirs = JdbcSqliteDriver(JdbcSqliteDriver.IN_MEMORY)
        theirs.getConnection().createStatement().use { it.executeUpdate("restore from '${mine.driver.copy().path}'") }
        return mine to Phone(theirs)
    }

    private fun sync(mine: Phone, theirs: Phone) {
        val before = mine.driver.copy()
        mine.driver.merge(theirs.driver.copy())
        theirs.driver.merge(before)
        assertEquals(mine.driver.everything(), theirs.driver.everything())
    }

    @Test
    fun theSameThingDoneOnBothCountsOnce() {
        val (mine, theirs) = twoPhones()
        listOf(mine, theirs).forEach { phone ->
            phone.date = LocalDate.parse("2026-11-10")
            assertEquals(1, phone.allowance.backfillAll())
            assertEquals(TaskResult.Ok, phone.tasks.complete(phone.tasks.pending(ann).single().id, mom))
            assertEquals(TaskResult.Ok, phone.tasks.price(phone.tasks.proposals(ann).single().id, 80, mom))
            val gift = phone.ledger.entries(ann).first { it.kind == "income_onetime" }
            assertEquals(LedgerResult.Ok, phone.ledger.voidGroup(gift.group_id, mom))
        }
        sync(mine, theirs)
        assertEquals(150, mine.ledger.balances(ann).savings)
        assertEquals(1, mine.tasks.completed(ann).size)
        assertEquals(listOf("洗車"), mine.tasks.pending(ann).map { it.title })
    }

    @Test
    fun bothPhonesFillGoalsInTheSameOrder() {
        val (mine, theirs) = twoPhones()
        mine.date = LocalDate.parse("2026-11-03")
        mine.goals.create(ann, "樂高", 800, ann)
        theirs.goals.create(ann, "腳踏車", 900, ann)
        sync(mine, theirs)
        listOf(mine, theirs).forEach { phone ->
            assertEquals(listOf("腳踏車" to 900L, "樂高" to 100L), phone.goals.views(ann).map { it.goal.name to it.saved })
        }
    }

    @Test
    fun aPayoutOnEachPhoneCanBeVoidedAfterwards() {
        val (mine, theirs) = twoPhones()
        mine.ledger.payout(ann, 1000, mom)
        theirs.ledger.payout(ann, 900, mom)
        theirs.ledger.payout(ann, 100, mom)
        sync(mine, theirs)
        assertEquals(-1000, mine.ledger.balances(ann).savings)
        val small = mine.ledger.entries(ann).first { it.amount == -100L }
        assertEquals(LedgerResult.Ok, mine.ledger.voidGroup(small.group_id, mom))
        assertEquals(-900, mine.ledger.balances(ann).savings)
    }
}
