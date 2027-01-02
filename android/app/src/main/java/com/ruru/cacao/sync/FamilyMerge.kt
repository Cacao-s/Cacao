package com.ruru.cacao.sync

import app.cash.sqldelight.db.QueryResult
import app.cash.sqldelight.db.SqlDriver
import com.ruru.cacao.db.CacaoDatabase
import java.io.File

/** Adds what another phone of the same family has recorded. [script] is shared/sync/merge.sql. */
class FamilyMerge(private val driver: SqlDriver, private val script: String) {

    /** False when [other] belongs to another family. Nothing changes then, or when this throws. */
    fun merge(other: File): Boolean {
        driver.execute(null, "ATTACH DATABASE '${other.path.replace("'", "''")}' AS other", 0)
        try {
            if (!sharesParent()) return false
            CacaoDatabase(driver).transaction {
                statements.forEach { driver.execute(null, it, 0) }
            }
            return true
        } finally {
            driver.execute(null, "DETACH DATABASE other", 0)
        }
    }

    private val statements: List<String>
        get() = script.lines().filterNot { it.startsWith("--") }.joinToString("\n")
            .split(";").map { it.trim() }.filter { it.isNotEmpty() }

    private fun sharesParent(): Boolean = driver.executeQuery(
        null,
        "SELECT COUNT(*) FROM main.member WHERE role = 'parent' AND id IN (SELECT id FROM other.member)",
        { cursor -> cursor.next(); QueryResult.Value((cursor.getLong(0) ?: 0) > 0) },
        0,
    ).value
}
