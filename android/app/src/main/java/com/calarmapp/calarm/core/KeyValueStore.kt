package com.calarmapp.calarm.core

/** The slice of SharedPreferences the core needs, so the rules test on the plain JVM. */
interface KeyValueStore {
    fun getString(key: String): String?
    fun putString(key: String, value: String?)
    fun getBoolean(key: String, default: Boolean): Boolean
    fun putBoolean(key: String, value: Boolean)
}
