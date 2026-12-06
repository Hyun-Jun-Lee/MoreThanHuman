package com.morethanhuman.curitalk.conversationwidget

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** 네트워크 없이 저장된 목록을 페이지로 나눠요. scope와 revision은 지연 동작을 거절해요. */
object ConversationState {
    fun empty(scope: String? = null): JSONObject = JSONObject()
        .put("scope", scope ?: JSONObject.NULL)
        .put("revision", UUID.randomUUID().toString())
        .put("loaded", false)
        .put("page", 0)

    fun activate(state: JSONObject, scope: String?): JSONObject =
        if (scope != null && scope == state.optString("scope")) state else empty(scope)

    fun conversations(state: JSONObject): List<JSONObject> = items(state.optJSONArray("conversations"))
    fun topics(state: JSONObject): List<JSONObject> = items(state.optJSONArray("topics"))
    private fun items(array: JSONArray?): List<JSONObject> =
        if (array == null) emptyList() else (0 until array.length()).map { array.getJSONObject(it) }

    fun pageCount(state: JSONObject): Int = maxOf(1,
        if (conversations(state).isEmpty()) topics(state).size else (conversations(state).size + 2) / 3)
    fun page(state: JSONObject): Int = state.optInt("page").coerceIn(0, pageCount(state) - 1)
    fun visibleConversations(state: JSONObject): List<JSONObject> = conversations(state).drop(page(state) * 3).take(3)
    private fun ids(state: JSONObject): List<String> =
        (if (conversations(state).isEmpty()) topics(state) else conversations(state)).map { it.getString("id") }

    fun write(state: JSONObject, snapshot: JSONObject): JSONObject {
        if (state.isNull("scope") || snapshot.optString("scope") != state.getString("scope")) return state
        require(snapshot.getBoolean("loaded"))
        val next = JSONObject(snapshot.toString())
        next.getJSONArray("conversations")
        if (!next.optBoolean("topicsLoaded") && conversations(next).isEmpty()) {
            next.put("topics", state.optJSONArray("topics") ?: JSONArray())
        }
        for (item in conversations(next) + topics(next)) {
            require(Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$").matches(item.getString("id")))
        }
        conversations(next).forEach { require(it.getString("title").isNotBlank()) }
        topics(next).forEach { require(it.getString("text").isNotBlank() && it.getString("text").length <= 1000) }
        val sameList = conversations(state).isEmpty() == conversations(next).isEmpty() && ids(state) == ids(next)
        return next.put("page", if (sameList) page(state) else 0)
            .put("revision", UUID.randomUUID().toString())
    }

    fun move(state: JSONObject, scope: String, revision: String, fromPage: Int, direction: Int): JSONObject {
        if (state.optString("scope") != scope || state.optString("revision") != revision ||
            page(state) != fromPage || direction !in listOf(-1, 1)) return state
        val target = fromPage + direction
        if (target !in 0 until pageCount(state)) return state
        return JSONObject(state.toString()).put("page", target).put("revision", UUID.randomUUID().toString())
    }
}
