package com.morethanhuman.curitalk.snackwidget

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.*
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.appwidget.*
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.layout.*
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.util.UUID
import com.morethanhuman.curitalk.MainActivity
import com.morethanhuman.curitalk.R

val commandKey = ActionParameters.Key<String>("command")

class SnackWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by SnackWidgetStore.changes.collectAsState()
            // 동일 프로세스의 여러 Glance 세션도 같은 영속 상태를 관찰해요.
            val snapshot = androidx.compose.runtime.remember(revision) { JSONObject(SnackWidgetStore.read(context)) }
            Content(context, snapshot)
        }
    }
    @Composable private fun Content(context: Context, state: JSONObject) {
        val size = LocalSize.current
        val ko = state.optString("language", "en") == "en"
        val textStyle = TextStyle(color = ColorProvider(Color(0xFF242321)), fontSize = 16.sp)
        Column(GlanceModifier.fillMaxSize().background(Color(0xFFFFF8E9)).padding(16.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalAlignment = Alignment.CenterHorizontally) {
            if (!state.has("basket")) {
                Text("tomatalk", style = textStyle)
                Spacer(GlanceModifier.height(12.dp))
                Button("앱 열기 · Open app", actionStartActivity(Intent(context, MainActivity::class.java)))
            } else if (state.optBoolean("showing_content")) {
                val basket = state.getJSONObject("basket")
                val snack = basket.getJSONArray("snacks").getJSONObject((basket.getInt("consumed") - 1).coerceAtLeast(0))
                val pages = pages(context, snackText(snack), (size.width.value - 32).coerceAtLeast(80f), (size.height.value - 100).coerceAtLeast(24f))
                val page = state.optInt("page").coerceIn(0, pages.lastIndex)
                Text(pages[page], modifier = GlanceModifier.defaultWeight().fillMaxWidth(), style = textStyle)
                Row(GlanceModifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    if (page > 0) Button("‹", action(state, "page", page - 1))
                    if (page < pages.lastIndex) Button("›", action(state, "page", page + 1))
                    Button(if (ko) "닫기" else "Close", action(state, "close"))
                }
            } else {
                val consumed = state.getJSONObject("basket").getInt("consumed")
                val opened = consumed < 12 && (state.optBoolean("showing_tomato") || consumed % 4 != 0)
                val resource = if (opened) listOf(R.drawable.snack_tomato_0, R.drawable.snack_tomato_1,
                    R.drawable.snack_tomato_2, R.drawable.snack_tomato_3)[consumed % 4]
                    else listOf(R.drawable.snack_basket_3, R.drawable.snack_basket_2,
                        R.drawable.snack_basket_1, R.drawable.snack_basket_0)[consumed / 4]
                val bitmap = androidx.compose.runtime.remember(resource) {
                    BitmapFactory.decodeResource(context.resources, resource, BitmapFactory.Options().apply { inSampleSize = 2 })
                }
                val imageSize = minOf(200f, size.width.value - 32f, size.height.value - 104f).coerceAtLeast(48f)
                Image(ImageProvider(bitmap), contentDescription = if (ko) "오늘의 토마토" else "Daily tomato", modifier = GlanceModifier.size(imageSize.dp))
                Spacer(GlanceModifier.height(8.dp))
                if (consumed == 12) {
                    Text(if (ko) "오늘도 잘했어요!" else "Well done today!", style = textStyle)
                } else {
                    Button(if (ko) { if (opened) "한 입 먹기" else "토마토 꺼내기" }
                           else { if (opened) "Take a bite" else "Pick a tomato" },
                        action(state, if (opened) "bite" else "open"))
                }
            }
        }
    }
    private fun action(state: JSONObject, type: String, page: Int = 0) = actionRunCallback<SnackAction>(
        actionParametersOf(commandKey to JSONObject().put("type", type).put("page", page)
            .put("generation", state.getString("generation")).put("revision", state.getLong("revision"))
            .put("command_id", UUID.randomUUID().toString()).toString()))
}

class SnackAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        try { parameters[commandKey]?.let { SnackWidgetStore.command(context, it) } }
        finally { SnackWidget().updateAll(context) }
    }
}

class SnackWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = SnackWidget()
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action in listOf(Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_BOOT_COMPLETED)) {
            val pending = goAsync()
            MainScope().launch {
                try { SnackWidgetStore.read(context); SnackWidget().updateAll(context) }
                finally { pending.finish() }
            }
        }
    }
}

internal fun snackText(snack: JSONObject): String {
    val payload = snack.getJSONObject("payload")
    val values = mutableListOf<String>()
    for (key in listOf("meaning", "situation", "headword", "literal_meaning")) {
        payload.optString(key).takeIf { it.isNotBlank() }?.let(values::add)
    }
    val items = payload.optJSONArray("items")
    val expressions = if (items == null) listOf(payload) else (0 until items.length()).map { items.getJSONObject(it) }
    for (item in expressions) {
        values += listOf("label", "expression", "meaning", "usage", "example", "example_translation")
            .filterNot { items == null && it == "meaning" }
            .mapNotNull { key -> item.optString(key).takeIf { it.isNotBlank() } }.joinToString("\n")
    }
    return values.joinToString("\n\n")
}

private fun pages(context: Context, text: String, widthDp: Float, heightDp: Float): List<String> {
    val metrics = context.resources.displayMetrics
    val paint = TextPaint().apply { textSize = 16 * metrics.scaledDensity }
    val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, (widthDp * metrics.density).toInt())
        .setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(true).build()
    val result = mutableListOf<String>()
    var startLine = 0
    while (startLine < layout.lineCount) {
        var endLine = startLine + 1
        while (endLine < layout.lineCount && layout.getLineBottom(endLine) - layout.getLineTop(startLine) <= heightDp * metrics.density) endLine++
        val start = layout.getLineStart(startLine)
        val end = if (endLine == layout.lineCount) text.length else layout.getLineStart(endLine)
        result += text.substring(start, end)
        startLine = endLine
    }
    return result.ifEmpty { listOf(text) }
}
