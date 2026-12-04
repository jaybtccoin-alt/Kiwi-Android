package com.hongguo.android

import java.io.File
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RecommendationHistoryTest {
    @get:Rule val temporary = TemporaryFolder()

    @Test fun reloadedHistoryIsBoundedAndOwnersStaySeparate() {
        val directory = temporary.newFolder()
        val history = RecommendationHistory(directory)
        history.remember("account:a", (1..550).map(Int::toString))
        history.remember("anonymous", listOf("900"))
        val restored = RecommendationHistory(directory)
        assertEquals((11..550).map(Int::toString), restored.recent("account:a"))
        assertEquals(listOf("900"), restored.recent("anonymous"))
        assertTrue(restored.recent("account:b").isEmpty())
        val stored = File(directory, "recommendations-v1.json").readText()
        assertFalse(stored.contains("account:a"))
        assertFalse(stored.contains("anonymous"))
    }

    @Test fun legacyOwnerKeyRemainsReadableAndWritable() {
        val directory = temporary.newFolder()
        val legacyKey = "3bf7945b15b786776f83fb48973349d13cb2879fc38e455be7b8788e15b66792"
        val file = File(directory, "recommendations-v1.json")
        file.writeText("""{"$legacyKey":{"ids":["42"],"updated_at":1}}""")
        val history = RecommendationHistory(directory)
        assertEquals(listOf("42"), history.recent("account:legacy-fixture"))
        assertTrue(history.recent("account:another-fixture").isEmpty())
        history.remember("account:legacy-fixture", listOf("43"))
        assertEquals(listOf("42", "43"), RecommendationHistory(directory).recent("account:legacy-fixture"))
        assertTrue(file.readText().contains(legacyKey))
    }

    @Test fun normalizedPreservesRecentOrderAndRejectsInvalidIds() {
        assertEquals(listOf("2", "1", "0003"), RecommendationHistory.normalized(
            listOf("1", "2", "1", "", "0", "000", "-3", " 4", "１２", "1".repeat(31), "0003")
        ))
        assertEquals(listOf("1".repeat(30)), RecommendationHistory.normalized(listOf("1".repeat(30))))
    }

    @Test fun unreadableHistoryIsNotOverwritten() {
        val directory = temporary.newFolder()
        val file = File(directory, "recommendations-v1.json")
        file.writeText("{damaged")
        val history = RecommendationHistory(directory)
        assertTrue(history.recent("anonymous").isEmpty())
        history.remember("anonymous", listOf("1"))
        assertEquals("{damaged", file.readText())
    }
}
