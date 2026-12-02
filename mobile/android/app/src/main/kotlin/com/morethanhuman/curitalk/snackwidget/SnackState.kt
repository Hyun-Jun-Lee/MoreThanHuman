package com.morethanhuman.curitalk.snackwidget

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** 순수 상태 전이예요. 호출자는 읽기·전이·영속 저장 전체를 한 잠금으로 감싸요. */
object SnackState {
    val categories = listOf("regional_variant", "usage_contrast", "homonym", "register_contrast", "collocation", "idiomatic_expression")
    fun empty() = JSONObject().put("generation", UUID.randomUUID().toString()).put("revision", 0)
    private fun newGeneration(state: JSONObject) {
        state.put("generation", UUID.randomUUID().toString()).put("revision", 0)
        state.remove("last_command")
        state.remove("last_snack")
    }
    private fun redraw(state: JSONObject, day: String) {
        val basket = state.getJSONObject("basket")
        val candidates = basket.optJSONArray("candidates") ?: basket.getJSONArray("snacks")
        val unique = (0 until candidates.length()).map { candidates.getJSONObject(it) }.distinctBy { it.getString("id") }.shuffled()
        val groups = categories.map { kind -> unique.filter { it.getString("content_type") == kind }.take(5) }.filter { it.isNotEmpty() }
        require(groups.isNotEmpty())
        basket.put("snacks", JSONArray((0 until 12).map { i -> groups[i % groups.size].let { it[(i / groups.size) % it.size] } }))
        basket.put("day", day).put("consumed", 0)
        state.put("showing_content", false).put("showing_tomato", false).put("page", 0)
        newGeneration(state)
    }
    fun today(state: JSONObject, day: String): JSONObject {
        if (state.has("basket") && state.getJSONObject("basket").getString("day") != day) redraw(state, day)
        return state
    }
    fun validSeed(seed: JSONObject, day: String) {
        require(seed.getString("user_id").isNotBlank())
        val language = seed.getString("language")
        require(language in listOf("en", "ko"))
        val basket = seed.getJSONObject("basket")
        require(basket.getString("day") == day && basket.getInt("consumed") in 0..12)
        require(basket.getJSONArray("snacks").length() == 12)
        val candidates = basket.optJSONArray("candidates") ?: basket.getJSONArray("snacks")
        require(candidates.length() in 1..30)
        for (items in listOf(basket.getJSONArray("snacks"), candidates)) {
            for (i in 0 until items.length()) {
                val snack = items.getJSONObject(i)
                require(snack.getString("content_language") == language && snack.getString("content_type") in categories)
                require(snack.getInt("schema_version") == 1)
            }
        }
    }
    fun apply(current: JSONObject, command: JSONObject, day: String): JSONObject {
        val state = today(JSONObject(current.toString()), day)
        val kind = command.getString("type")
        if (kind == "clear") return empty()
        if (command.optString("generation") != state.getString("generation") ||
            command.optLong("revision", -1) != state.getLong("revision")) return state
        val id = command.getString("command_id")
        if (id == state.optString("last_command")) return state
        if (kind == "seed") {
            val seed = command.getJSONObject("snapshot")
            validSeed(seed, day)
            if (!state.has("basket") || state.optString("user_id") != seed.getString("user_id") ||
                state.optString("language") != seed.getString("language")) {
                val next = JSONObject(seed.toString())
                newGeneration(next)
                return next.put("last_command", id).put("showing_content", false).put("showing_tomato", false).put("page", 0)
            }
            // 동일 scope seed는 진행·후보·권한을 덮지 않아요.
        } else {
            if (!state.has("basket")) return state
            val basket = state.getJSONObject("basket")
            when (kind) {
                "permissions" -> state.put("unlimited_replay_enabled", command.optBoolean("enabled", false))
                "reset" -> {
                    val reset = command.getString("reset_id")
                    if (basket.optString("reset_id") != reset) {
                        basket.put("reset_id", reset)
                        redraw(state, day)
                    }
                }
                "restart" -> if (basket.getInt("consumed") == 12 && state.optBoolean("unlimited_replay_enabled")) redraw(state, day)
                "open" -> state.put("showing_tomato", true)
                "resume" -> {
                    if (!state.optBoolean("showing_content") || basket.getInt("consumed") < 1) return state
                    state.put("last_snack", basket.getJSONArray("snacks").getJSONObject(basket.getInt("consumed") - 1))
                }
                "bite" -> {
                    val consumed = basket.getInt("consumed")
                    if (consumed >= 12 || state.optBoolean("showing_content")) return state
                    state.put("last_snack", basket.getJSONArray("snacks").getJSONObject(consumed))
                    basket.put("consumed", consumed + 1)
                    state.put("showing_content", true).put("page", 0)
                }
                "page" -> state.put("page", command.getInt("page").coerceAtLeast(0))
                "close" -> {
                    state.put("showing_content", false).put("page", 0)
                    if (basket.getInt("consumed") % 4 == 0) state.put("showing_tomato", false)
                    if (basket.getInt("consumed") == 12 && state.optBoolean("unlimited_replay_enabled")) redraw(state, day)
                }
                else -> throw IllegalArgumentException("Unknown snack command")
            }
        }
        return state.put("revision", state.getLong("revision") + 1).put("last_command", id)
    }
}
