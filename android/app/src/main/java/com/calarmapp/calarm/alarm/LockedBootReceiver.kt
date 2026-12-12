package com.calarmapp.calarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.calarmapp.calarm.core.BootPlan
import java.time.Instant

/**
 * Re-arms the saved rings as soon as the phone boots, before anyone unlocks it. Runs in Direct
 * Boot, so it reads only device-protected storage; after the unlock, BOOT_COMPLETED syncs the
 * calendar and replaces these with the real plan (same data URIs, so the cancels find them).
 */
class LockedBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_LOCKED_BOOT_COMPLETED) return
        val rings = BootPlan.upcoming(DirectBootPlan.load(context), Instant.now())
        if (rings.isNotEmpty()) AlarmScheduler(context).restore(rings.map(RingInfo::fromBoot))
    }
}
