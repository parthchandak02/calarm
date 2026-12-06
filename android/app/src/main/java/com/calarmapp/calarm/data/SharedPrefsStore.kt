package com.calarmapp.calarm.data

import android.content.Context
import androidx.core.content.edit
import com.calarmapp.calarm.core.EventAlarmPreferences
import com.calarmapp.calarm.core.KeyValueStore

class SharedPrefsStore(context: Context) : KeyValueStore {
    private val prefs = context.applicationContext.getSharedPreferences("calarm", Context.MODE_PRIVATE)

    override fun getString(key: String): String? = prefs.getString(key, null)
    override fun putString(key: String, value: String?) = prefs.edit { if (value == null) remove(key) else putString(key, value) }
    override fun getBoolean(key: String, default: Boolean) = prefs.getBoolean(key, default)
    override fun putBoolean(key: String, value: Boolean) = prefs.edit { putBoolean(key, value) }

    companion object {
        fun preferences(context: Context) = EventAlarmPreferences(SharedPrefsStore(context))
    }
}
