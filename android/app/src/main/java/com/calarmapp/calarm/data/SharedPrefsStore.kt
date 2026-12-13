package com.calarmapp.calarm.data

import android.content.Context
import androidx.core.content.edit
import androidx.core.os.UserManagerCompat
import com.calarmapp.calarm.core.EventAlarmPreferences
import com.calarmapp.calarm.core.InMemoryStore
import com.calarmapp.calarm.core.KeyValueStore

class SharedPrefsStore(context: Context) : KeyValueStore {
    private val prefs = context.applicationContext.getSharedPreferences("calarm", Context.MODE_PRIVATE)

    override fun getString(key: String): String? = prefs.getString(key, null)
    override fun putString(key: String, value: String?) = prefs.edit { if (value == null) remove(key) else putString(key, value) }
    override fun getBoolean(key: String, default: Boolean) = prefs.getBoolean(key, default)
    override fun putBoolean(key: String, value: Boolean) = prefs.edit { putBoolean(key, value) }

    companion object {
        fun preferences(context: Context) = EventAlarmPreferences(SharedPrefsStore(context))

        /**
         * These preferences live in credential-protected storage, which throws until the first
         * unlock after a reboot. The alarm path runs before then (Direct Boot), so it asks here.
         */
        fun isUnlocked(context: Context): Boolean = UserManagerCompat.isUserUnlocked(context)

        /** The store, or null before the first unlock: journal and log writes are skipped then. */
        fun storeIfUnlocked(context: Context): KeyValueStore? = if (isUnlocked(context)) SharedPrefsStore(context) else null

        /** The user's settings, or the defaults (ring with sound, five-minute snooze) before the first unlock. */
        fun preferencesOrDefaults(context: Context) = EventAlarmPreferences(storeIfUnlocked(context) ?: InMemoryStore())
    }
}
