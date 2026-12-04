package com.hongguo.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LoadAheadTest {
    private val ready = FeedState(items = listOf(DramaCard("1", "剧", "", 1, "")), hasMore = true, loaded = true)

    @Test fun loadsOnlyWithinTheReadAheadDistance() {
        assertTrue(shouldLoadAhead(ready, LoadAheadItems))
        assertTrue(shouldLoadAhead(ready, 0))
        assertFalse(shouldLoadAhead(ready, LoadAheadItems + 1))
    }

    @Test fun preloadsOnlyTheCoversBelowTheVisiblePosition() {
        val items = (0 until 20).map { DramaCard("$it", "剧", if (it == 12) "" else "c$it", 1, "") }
        assertEquals((10 until 19).map { "c$it" }.filter { it != "c12" }, upcomingCovers(items, 10))
        assertTrue(upcomingCovers(items, 0).isEmpty())
        assertEquals("c0", upcomingCovers(items, 500).first())
    }

    @Test fun coverWindowStaysBoundedAndHandlesEmptyOrExtremeOffsets() {
        val items = (0 until 10000).map { DramaCard("$it", "剧", "c$it", 1, "") }
        assertEquals((5000 until 5009).map { "c$it" }, upcomingCovers(items, 5000))
        assertEquals(listOf("c9998", "c9999"), upcomingCovers(items, 2))
        assertTrue(upcomingCovers(items, Int.MIN_VALUE).isEmpty())
        assertTrue(upcomingCovers(emptyList(), Int.MAX_VALUE).isEmpty())
        assertEquals((0 until 9).map { "c$it" }, upcomingCovers(items, Int.MAX_VALUE))
    }

    @Test fun doesNotRequestWhileBusyFinishedEmptyOrFailed() {
        assertFalse(shouldLoadAhead(ready.copy(loadingMore = true), 0))
        assertFalse(shouldLoadAhead(ready.copy(loading = true), 0))
        assertFalse(shouldLoadAhead(ready.copy(hasMore = false), 0))
        assertFalse(shouldLoadAhead(ready.copy(items = emptyList()), 0))
        assertFalse("a failed page waits for the retry button", shouldLoadAhead(ready.copy(error = "失败"), 0))
    }
}
