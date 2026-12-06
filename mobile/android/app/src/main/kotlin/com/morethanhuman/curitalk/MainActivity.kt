package com.morethanhuman.curitalk

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.morethanhuman.curitalk.snackwidget.SnackWidgetStore
import com.morethanhuman.curitalk.snackwidget.SnackWidget
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import org.json.JSONObject
import com.morethanhuman.curitalk.conversationwidget.ConversationWidget
import com.morethanhuman.curitalk.conversationwidget.ConversationWidgetStore

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.morethanhuman.curitalk/conversation_widget")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "activate" -> ConversationWidgetStore.activate(this, call.arguments as? String)
                        "write" -> ConversationWidgetStore.write(this, call.arguments as String)
                        else -> { result.notImplemented(); return@setMethodCallHandler }
                    }
                    result.success(null)
                    refreshConversations()
                } catch (_: Exception) { result.error("CONVERSATION_STORAGE", "Conversation state could not be saved", null) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.morethanhuman.curitalk/snack_widget")
            .setMethodCallHandler { call, result ->
                try {
                    val snapshot = when (call.method) {
                        "read" -> SnackWidgetStore.read(this)
                        "command" -> SnackWidgetStore.command(this, call.arguments as String)
                        "clear" -> {
                            ConversationWidgetStore.activate(this, null)
                            refreshConversations()
                            SnackWidgetStore.command(this, JSONObject().put("type", "clear").toString())
                        }
                        else -> { result.notImplemented(); return@setMethodCallHandler }
                    }
                    result.success(if (call.method == "clear") null else snapshot)
                    MainScope().launch { try { SnackWidget().updateAll(applicationContext) } catch (_: Exception) { /* 다음 갱신에서 복구해요. */ } }
                } catch (_: Exception) { result.error("SNACK_STORAGE", "Snack state could not be saved", null) }
            }
    }

    private fun refreshConversations() {
        MainScope().launch {
            try { ConversationWidget().updateAll(applicationContext) }
            catch (_: Exception) { /* 다음 앱 복귀·위젯 갱신에서 복구해요. */ }
        }
    }
}
