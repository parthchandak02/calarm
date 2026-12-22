package com.calarmapp.calarm.alarm

import android.content.Context
import androidx.core.content.edit
import com.calarmapp.calarm.core.BootPlan
import java.time.Instant

/** The saved copy of the ring plan, in device-protected storage so it can be read while locked. */
object DirectBootPlan {
    private const val FILE = "calarm-boot"
    private const val KEY = "rings"

    private fun prefs(context: Context) =
        context.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun load(context: Context): List<BootPlan.Ring> =
        runCatching { BootPlan.decode(prefs(context).getString(KEY, null)) }.getOrDefault(emptyList())

    /** Never lets a storage failure stop the real scheduling around it. */
    fun save(context: Context, rings: List<BootPlan.Ring>) {
        runCatching { prefs(context).edit { putString(KEY, BootPlan.encode(rings)) } }
    }

    /** Once delivered, a ring is no longer ahead: not to a reboot, nor to the update's restart. */
    fun remove(context: Context, key: String) {
        val rings = load(context)
        if (rings.any { it.key == key }) save(context, rings.filter { it.key != key })
    }

    fun add(context: Context, ring: BootPlan.Ring, now: Instant = Instant.now()) {
        save(context, BootPlan.adding(ring, load(context), now))
    }
}
