package com.morethanhuman.curitalk.conversationwidget

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import org.json.JSONObject

object ConversationWidgetStore {
    val changes = MutableStateFlow(0L)
    private fun preferences(context: Context) = context.getSharedPreferences("conversation_widget_v1", Context.MODE_PRIVATE)

    @Synchronized fun read(context: Context): JSONObject = try {
        preferences(context).getString("snapshot", null)?.let(::JSONObject) ?: ConversationState.empty()
    } catch (_: Exception) { ConversationState.empty() }

    @Synchronized fun activate(context: Context, scope: String?) = save(context, ConversationState.activate(read(context), scope))
    @Synchronized fun write(context: Context, raw: String) = save(context, ConversationState.write(read(context), JSONObject(raw)))
    @Synchronized fun move(context: Context, command: JSONObject) = save(context, ConversationState.move(
        read(context), command.getString("scope"), command.getString("revision"),
        command.getInt("page"), command.getInt("direction")))

    private fun save(context: Context, state: JSONObject) {
        check(preferences(context).edit().putString("snapshot", state.toString()).commit()) { "Widget storage unavailable" }
        changes.value += 1
    }
}
