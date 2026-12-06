package com.morethanhuman.curitalk.conversationwidget

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ConversationStateTest {
    private val scope = "member|ko|en"
    private fun id(i: Int) = "550e8400-e29b-41d4-a716-${i.toString().padStart(12, '0')}"
    private fun snapshot(count: Int = 7, unread: Boolean = false) = JSONObject()
        .put("scope", scope).put("loaded", true).put("locale", "ko").put("topicsLoaded", false)
        .put("conversations", JSONArray((0 until count).map {
            JSONObject().put("id", id(it)).put("title", "대화 $it").put("hasUnreadReply", unread)
        }))
    private fun active(count: Int = 7) = ConversationState.write(ConversationState.empty(scope), snapshot(count))
    private fun next(state: JSONObject) = ConversationState.move(state, scope,
        state.getString("revision"), ConversationState.page(state), 1)

    @Test fun listsThreeAtATimeAndBoundsTheLastPage() {
        val first = active()
        assertEquals(3, ConversationState.pageCount(first))
        assertEquals(listOf(id(0), id(1), id(2)), ConversationState.visibleConversations(first).map { it.getString("id") })
        val last = next(next(first))
        assertEquals(listOf(id(6)), ConversationState.visibleConversations(last).map { it.getString("id") })
        assertEquals(last.toString(), next(last).toString())
    }

    @Test fun staleAndDuplicateCommandsNeverMoveNewState() {
        val first = active()
        val second = next(first)
        val duplicate = ConversationState.move(second, scope, first.getString("revision"), 0, 1)
        assertEquals(second.toString(), duplicate.toString())
        val refreshed = ConversationState.write(second, snapshot(unread = true))
        assertEquals(1, ConversationState.page(refreshed))
        assertEquals(refreshed.toString(), ConversationState.move(refreshed, scope, second.getString("revision"), 1, 1).toString())
    }

    @Test fun readStatePreservesPageButReorderedListResetsIt() {
        val second = next(active())
        val unread = ConversationState.write(second, snapshot(unread = true))
        assertTrue(ConversationState.visibleConversations(unread).first().getBoolean("hasUnreadReply"))
        val read = ConversationState.write(unread, snapshot())
        assertEquals(1, ConversationState.page(read))
        assertFalse(ConversationState.visibleConversations(read).first().getBoolean("hasUnreadReply"))
        val reordered = snapshot()
        val items = reordered.getJSONArray("conversations")
        val first = items.getJSONObject(0)
        items.put(0, items.getJSONObject(1)).put(1, first)
        assertEquals(0, ConversationState.page(ConversationState.write(read, reordered)))
    }

    @Test fun oldSnapshotWithoutUnreadFieldHasNoDot() {
        val value = snapshot(1)
        value.getJSONArray("conversations").getJSONObject(0).remove("hasUnreadReply")
        val state = ConversationState.write(ConversationState.empty(scope), value)
        assertFalse(ConversationState.visibleConversations(state).first().optBoolean("hasUnreadReply"))
    }

    @Test fun logoutAndScopeChangeDiscardDataAndLateWrites() {
        val first = active()
        for (newScope in listOf(null, "other|ko|en", "member|en|ko")) {
            val cleared = ConversationState.activate(first, newScope)
            assertFalse(cleared.getBoolean("loaded"))
            assertTrue(ConversationState.conversations(cleared).isEmpty())
            assertEquals(cleared.toString(), ConversationState.write(cleared, snapshot()).toString())
            assertEquals(cleared.toString(), next(cleared).toString())
        }
    }

    @Test fun topicsPageOneAtATimeAndFailedFetchKeepsSameScopeCache() {
        val value = snapshot(0).put("topicsLoaded", true).put("topics", JSONArray((0..2).map {
            JSONObject().put("id", id(it)).put("text", "추천 $it")
        }))
        val second = next(ConversationState.write(ConversationState.empty(scope), value))
        val failedFetch = ConversationState.write(second, snapshot(0))
        assertEquals(3, ConversationState.pageCount(failedFetch))
        assertEquals(1, ConversationState.page(failedFetch))
        assertEquals("추천 1", ConversationState.topics(failedFetch)[1].getString("text"))
        val empty = ConversationState.write(failedFetch, snapshot(0).put("topicsLoaded", true).put("topics", JSONArray()))
        assertEquals(1, ConversationState.pageCount(empty))
        assertTrue(ConversationState.topics(empty).isEmpty())
    }

    @Test fun changingBetweenTopicAndConversationResetsPageEvenForSameIDs() {
        val topic = snapshot(0).put("topicsLoaded", true).put("topics", JSONArray((0..6).map {
            JSONObject().put("id", id(it)).put("text", "추천 $it")
        }))
        val state = next(ConversationState.write(ConversationState.empty(scope), topic))
        assertEquals(0, ConversationState.page(ConversationState.write(state, snapshot())))
    }

    @Test(expected = IllegalArgumentException::class) fun malformedIDsAreRejected() {
        val value = snapshot(1)
        value.getJSONArray("conversations").getJSONObject(0).put("id", "../private")
        ConversationState.write(ConversationState.empty(scope), value)
    }
}
