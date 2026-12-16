package com.minipocket.minipocket

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Persists captured bank notifications until the Flutter side picks them up. */
object NotifStore {
    private const val PREFS = "minipocket_notif"
    private const val KEY = "queue"
    private const val MAX = 300

    /** Apps whose notifications are captured (BCA mobile banking apps). */
    val packages = setOf(
        "com.bca.mybca.omni.android", // myBCA
        "com.bca", // BCA mobile
        "id.co.bca.klikbca",
        "com.bca.bcaid",
    )

    @Synchronized
    fun add(ctx: Context, item: JSONObject) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = try { JSONArray(p.getString(KEY, "[]")) } catch (e: Exception) { JSONArray() }
        for (i in 0 until arr.length()) {
            if (arr.getJSONObject(i).optString("id") == item.optString("id")) return
        }
        arr.put(item)
        val trimmed = JSONArray()
        val start = maxOf(0, arr.length() - MAX)
        for (i in start until arr.length()) trimmed.put(arr.get(i))
        p.edit().putString(KEY, trimmed.toString()).apply()
    }

    @Synchronized
    fun drain(ctx: Context): String {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val s = p.getString(KEY, "[]") ?: "[]"
        p.edit().putString(KEY, "[]").apply()
        return s
    }
}
