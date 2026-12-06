package com.morethanhuman.curitalk.conversationwidget

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.*
import androidx.glance.action.Action
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.*
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.layout.*
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.morethanhuman.curitalk.MainActivity
import com.morethanhuman.curitalk.R
import org.json.JSONObject

private val pageCommand = ActionParameters.Key<String>("conversation_page")

class ConversationWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by ConversationWidgetStore.changes.collectAsState()
            val state = remember(revision) { ConversationWidgetStore.read(context) }
            Content(context, state)
        }
    }

    @Composable private fun Content(context: Context, state: JSONObject) {
        val ko = state.optString("locale", "ko") != "en"
        val size = LocalSize.current
        val style = TextStyle(color = ColorProvider(Color(0xFF242321)), fontSize = 14.sp)
        Column(GlanceModifier.fillMaxSize().background(Color(0xFFF1EFE9)).padding(12.dp)) {
            Row(GlanceModifier.fillMaxWidth().defaultWeight(), verticalAlignment = Alignment.CenterVertically) {
                Image(ImageProvider(R.drawable.conversation_logo), contentDescription = "tomatalk",
                    modifier = GlanceModifier.width(((size.width.value - 24) * 0.3f).dp).height(90.dp))
                Spacer(GlanceModifier.width(12.dp))
                Column(GlanceModifier.defaultWeight().fillMaxHeight(), verticalAlignment = Alignment.CenterVertically) {
                    if (!state.optBoolean("loaded")) {
                        val signedIn = !state.isNull("scope")
                        Text(if (ko) { if (signedIn) "앱을 열어 대화 목록을 불러오세요" else "로그인하고 대화를 이어가세요" }
                             else { if (signedIn) "Open the app to load your conversations" else "Sign in to continue" }, style = style)
                        Button(if (ko) "앱 열기" else "Open app", link(context, state, if (signedIn) "home" else "login"))
                    } else if (ConversationState.conversations(state).isNotEmpty()) {
                        val visible = ConversationState.visibleConversations(state)
                        for (index in 0..2) {
                            val item = visible.getOrNull(index)
                            if (item != null) {
                                Row(GlanceModifier.fillMaxWidth().height(40.dp).clickable(link(context, state, "conversation", item)),
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Text(item.getString("title"), modifier = GlanceModifier.defaultWeight(), style = style, maxLines = 1)
                                    Text(" ›", style = style)
                                    if (item.optBoolean("hasUnreadReply")) {
                                        Spacer(GlanceModifier.width(6.dp))
                                        Image(ImageProvider(R.drawable.unread_reply_dot),
                                            contentDescription = if (ko) "읽지 않은 AI 답장" else "Unread AI reply",
                                            modifier = GlanceModifier.size(10.dp))
                                    }
                                }
                            } else if (index == 2) {
                                Button(if (ko) "＋ 대화 시작" else "+ New chat", link(context, state, "new"))
                            } else Spacer(GlanceModifier.height(40.dp))
                        }
                    } else {
                        val topic = ConversationState.topics(state).getOrNull(ConversationState.page(state))
                        Text(topic?.getString("text") ?: if (ko) "어떤 이야기를 나눠볼까요?" else "What would you like to talk about?",
                            style = style, maxLines = 3)
                        Spacer(GlanceModifier.height(8.dp))
                        Button(if (ko) "대화 시작 →" else "Start chatting →", link(context, state, if (topic == null) "new" else "topic", topic))
                    }
                }
            }
            if (state.optBoolean("loaded") && ConversationState.pageCount(state) > 1) {
                val page = ConversationState.page(state)
                Row(GlanceModifier.fillMaxWidth().height(40.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (page > 0) Button("‹", move(state, -1)) else Spacer(GlanceModifier.width(48.dp))
                    Spacer(GlanceModifier.defaultWeight())
                    Text("${page + 1} / ${ConversationState.pageCount(state)}", style = style)
                    Spacer(GlanceModifier.defaultWeight())
                    if (page + 1 < ConversationState.pageCount(state)) Button("›", move(state, 1)) else Spacer(GlanceModifier.width(48.dp))
                }
            }
        }
    }

    private fun link(context: Context, state: JSONObject, action: String, item: JSONObject? = null): Action {
        // 각 행의 data URI를 다르게 해 PendingIntent가 다른 행으로 덮이지 않아요.
        val uri = Uri.Builder().scheme("tomatalk").authority("app").path("/widget")
            .appendQueryParameter("action", action)
        if (!state.isNull("scope")) uri.appendQueryParameter("scope", state.getString("scope"))
        if (item != null) {
            uri.appendQueryParameter("id", item.getString("id"))
            if (action == "topic") uri.appendQueryParameter("text", item.getString("text"))
        }
        return actionStartActivity(Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW)
            .setData(uri.build()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
    }

    private fun move(state: JSONObject, direction: Int) = actionRunCallback<ConversationPageAction>(
        actionParametersOf(pageCommand to JSONObject().put("scope", state.getString("scope"))
            .put("revision", state.getString("revision")).put("page", ConversationState.page(state))
            .put("direction", direction).toString()))
}

class ConversationPageAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        try { parameters[pageCommand]?.let { ConversationWidgetStore.move(context, JSONObject(it)) } }
        finally { ConversationWidget().updateAll(context) }
    }
}

class ConversationWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ConversationWidget()
}
