package com.minipocket.minipocket

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray

/** Saves detected bank transactions straight into the app database, even when the app is closed. */
object AutoAdd {
    private val amountRe = Regex("(?:Rp|IDR)\\.?\\s*([0-9][0-9.,]*)", RegexOption.IGNORE_CASE)
    private val incomeRe = Regex(
        "pemasukan|dana masuk|uang masuk|transfer masuk|menerima|diterima|terima dana|kredit|credit|received|incoming|setoran|\\bmasuk\\b|\\bcr\\b",
        RegexOption.IGNORE_CASE)
    private val expenseRe = Regex(
        "pengeluaran|keluar|pembayaran|bayar|debit|belanja|pembelian|transaksi|tarik tunai|top.?up|payment|purchase|transfer berhasil|berhasil dikirim|kirim|qris|\\bdb\\b",
        RegexOption.IGNORE_CASE)
    private val otpRe = Regex("\\botp\\b", RegexOption.IGNORE_CASE)
    private val ignoreRe = Regex("\\botp\\b|kode (verifikasi|rahasia)|password|promo|cashback|diskon", RegexOption.IGNORE_CASE)

    class Parsed(val type: Int, val amount: Double, val note: String)

    private fun amount(raw: String): Double? {
        var s = raw.trim().trimEnd('.', ',')
        if (s.isEmpty()) return null
        s = when {
            Regex("^\\d{1,3}(\\.\\d{3})+(,\\d{1,2})?$").matches(s) -> s.replace(".", "").replace(",", ".")
            Regex("^\\d{1,3}(,\\d{3})+(\\.\\d{1,2})?$").matches(s) -> s.replace(",", "")
            Regex("^\\d+,\\d{1,2}$").matches(s) -> s.replace(",", ".")
            Regex("^\\d+(\\.\\d{1,2})?$").matches(s) -> s
            else -> return null
        }
        val v = s.toDoubleOrNull() ?: return null
        return if (v <= 0) null else v
    }

    /** type: 0 = expense, 1 = income (matches the app's TxType order). */
    fun parse(title: String, text: String): Parsed? {
        val body = "$title\n$text"
        val inc = incomeRe.containsMatchIn(body)
        val exp = expenseRe.containsMatchIn(body)
        if (ignoreRe.containsMatchIn(body) && !inc && !exp) return null
        if (otpRe.containsMatchIn(body)) return null
        val m = amountRe.find(body) ?: return null
        val amt = amount(m.groupValues[1]) ?: return null
        val type = when {
            inc -> 1
            exp -> 0
            else -> return null
        }
        var note = (if (text.isBlank()) title else text).trim().replace(Regex("\\s+"), " ")
        note = note.replace(Regex("^Financial Diary:\\s*", RegexOption.IGNORE_CASE), "")
        if (note.length > 90) note = note.substring(0, 90) + "..."
        return Parsed(type, amt, note)
    }

    private const val DONE = "done"

    @Synchronized
    fun tryAdd(ctx: Context, id: String, title: String, text: String, time: Long): Boolean {
        return try {
            val fp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            if (!fp.getBoolean("flutter.notif_auto", false)) return false
            val parsed = parse(title, text) ?: return false
            val store = ctx.getSharedPreferences("minipocket_notif", Context.MODE_PRIVATE)
            val done = try { JSONArray(store.getString(DONE, "[]")) } catch (e: Exception) { JSONArray() }
            for (i in 0 until done.length()) if (done.optString(i) == id) return true
            val dbFile = ctx.getDatabasePath("minipocket.db")
            if (!dbFile.exists()) return false
            val db = SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READWRITE)
            try {
                val wanted = try { fp.getLong("flutter.notif_account", -1) } catch (e: Exception) { -1L }
                if (wanted < 0) return false
                db.rawQuery("SELECT 1 FROM accounts WHERE id = ?", arrayOf(wanted.toString())).use {
                    if (!it.moveToFirst()) return false
                }
                val v = ContentValues().apply {
                    put("type", parsed.type)
                    put("amount", parsed.amount)
                    put("account_id", wanted)
                    put("note", parsed.note)
                    put("date", time)
                }
                if (db.insert("transactions", null, v) < 0) return false
            } finally {
                db.close()
            }
            done.put(id)
            val kept = JSONArray()
            for (i in maxOf(0, done.length() - 200) until done.length()) kept.put(done.get(i))
            store.edit().putString(DONE, kept.toString()).putInt("added", store.getInt("added", 0) + 1).apply()
            true
        } catch (e: Exception) {
            false
        }
    }

    @Synchronized
    fun takeAdded(ctx: Context): Int {
        val store = ctx.getSharedPreferences("minipocket_notif", Context.MODE_PRIVATE)
        val n = store.getInt("added", 0)
        if (n != 0) store.edit().putInt("added", 0).apply()
        return n
    }
}
