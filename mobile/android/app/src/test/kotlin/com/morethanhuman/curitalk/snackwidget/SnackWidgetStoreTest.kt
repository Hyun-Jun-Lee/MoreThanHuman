package com.morethanhuman.curitalk.snackwidget

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.util.UUID

class SnackWidgetStoreTest {
    private val day = "2026-12-02"
    private fun seed(user: String = "member") = JSONObject().put("user_id", user).put("language", "en").put("basket",
        JSONObject().put("day", day).put("consumed", 0).put("snacks", JSONArray((0 until 12).map { snack(it) }))
            .put("candidates", JSONArray((0 until 30).map { snack(it) })))
    private fun snack(i: Int) = JSONObject().put("id", "s$i").put("content_type", SnackState.categories[i % 6])
        .put("schema_version", 1).put("content_language", "en")
    private fun command(state: JSONObject, type: String) = JSONObject().put("type", type)
        .put("generation", state.getString("generation")).put("revision", state.getLong("revision"))
        .put("command_id", UUID.randomUUID().toString())
    private fun active(): JSONObject {
        val empty = SnackState.empty()
        return SnackState.apply(empty, command(empty, "seed").put("snapshot", seed()), day)
    }
    @Test fun openingDoesNotConsumeAndDuplicatesDoNotConsumeTwice() {
        var state = active()
        state = SnackState.apply(state, command(state, "open"), day)
        assertEquals(0, state.getJSONObject("basket").getInt("consumed"))
        val bite = command(state, "bite")
        state = SnackState.apply(state, bite, day)
        state = SnackState.apply(state, bite, day)
        assertEquals(1, state.getJSONObject("basket").getInt("consumed"))
        assertTrue(state.getBoolean("showing_content"))
    }
    @Test fun staleWidgetAndSeedCannotRollbackNewProgress() {
        var state = active()
        val old = command(state, "bite")
        state = SnackState.apply(state, old, day)
        state = SnackState.apply(state, command(state, "close"), day)
        state = SnackState.apply(state, old, day)
        state = SnackState.apply(state, command(state, "seed").put("snapshot", seed()), day)
        assertEquals(1, state.getJSONObject("basket").getInt("consumed"))
    }
    @Test fun logoutAndAccountSwitchInvalidateDelayedCommands() {
        var state = active()
        val delayed = command(state, "seed").put("snapshot", seed())
        state = SnackState.apply(state, JSONObject().put("type", "clear"), day)
        state = SnackState.apply(state, delayed, day)
        assertFalse(state.has("basket"))
        state = SnackState.apply(state, command(state, "seed").put("snapshot", seed("other")), day)
        state = SnackState.apply(state, delayed, day)
        assertEquals("other", state.getString("user_id"))
    }
    @Test fun midnightRedrawAndResetHaveNewGeneration() {
        val state = active()
        val old = command(state, "bite")
        val tomorrow = SnackState.apply(state, old, "2026-12-03")
        assertNotEquals(state.getString("generation"), tomorrow.getString("generation"))
        assertEquals(0, tomorrow.getJSONObject("basket").getInt("consumed"))
        val reset = SnackState.apply(state, command(state, "reset").put("reset_id", "operator-reset"), day)
        assertNotEquals(state.getString("generation"), reset.getString("generation"))
        assertEquals("operator-reset", reset.getJSONObject("basket").getString("reset_id"))
    }
    @Test fun unlimitedRestartsOnlyAfterLastCardCloses() {
        for (unlimited in listOf(false, true)) {
            var state = active()
            state = SnackState.apply(state, command(state, "permissions").put("enabled", unlimited), day)
            val generation = state.getString("generation")
            repeat(12) {
                state = SnackState.apply(state, command(state, "bite"), day)
                assertEquals(it + 1, state.getJSONObject("basket").getInt("consumed"))
                state = SnackState.apply(state, command(state, "close"), day)
            }
            assertEquals(if (unlimited) 0 else 12, state.getJSONObject("basket").getInt("consumed"))
            assertEquals(!unlimited, generation == state.getString("generation"))
            val snacks = state.getJSONObject("basket").getJSONArray("snacks")
            repeat(12) { assertEquals(SnackState.categories[it % 6], snacks.getJSONObject(it).getString("content_type")) }
        }
    }
}
