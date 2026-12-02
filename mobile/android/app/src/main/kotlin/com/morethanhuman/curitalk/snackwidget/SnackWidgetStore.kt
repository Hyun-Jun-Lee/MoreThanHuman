package com.morethanhuman.curitalk.snackwidget

import android.content.Context
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.flow.MutableStateFlow

object SnackWidgetStore {
    val changes = MutableStateFlow(0L)
    private fun day() = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    private fun preferences(context: Context) = context.getSharedPreferences("snack_widget_v1", Context.MODE_PRIVATE)
    @Synchronized fun read(context: Context): String {
        val prefs = preferences(context)
        val raw = prefs.getString("snapshot", null)
        val state = try { if (raw == null) SnackState.empty() else JSONObject(raw) } catch (_: Exception) { SnackState.empty() }
        val next = try { SnackState.today(state, day()) } catch (_: Exception) { SnackState.empty() }
        val encoded = next.toString()
        if (raw != encoded) save(context, encoded)
        return encoded
    }
    @Synchronized fun command(context: Context, raw: String): String {
        val next = SnackState.apply(JSONObject(read(context)), JSONObject(raw), day()).toString()
        save(context, next)
        return next
    }
    private fun save(context: Context, value: String) {
        check(preferences(context).edit().putString("snapshot", value).commit()) { "Widget storage unavailable" }
        changes.value += 1
    }
}
