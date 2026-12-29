package ir.studypath.rahyar

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

object AlarmScheduler {
    fun preferences(context: Context) = context.getSharedPreferences("rahyar_alarms", Context.MODE_PRIVATE)

    private fun pending(context: Context, id: String) = PendingIntent.getBroadcast(context, 0,
        Intent(context, AlarmReceiver::class.java).setData(Uri.parse("rahyar://alarm/$id")).putExtra("alarmId", id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun save(
        context: Context,
        id: String,
        hour: Int,
        minute: Int,
        label: String,
        vibrate: Boolean = true,
        deleteAfterFiring: Boolean = false,
    ): Boolean {
        require(id.isNotBlank() && hour in 0..23 && minute in 0..59)
        val prefs = preferences(context)
        val key = "alarm:$id"
        val previous = prefs.getString(key, null)
        val record = JSONObject()
            .put("id", id)
            .put("hour", hour)
            .put("minute", minute)
            .put("label", label)
            .put("vibrate", vibrate)
            .put("deleteAfterFiring", deleteAfterFiring)
        prefs.edit().putString(key, record.toString()).apply()
        val scheduled = try { schedule(context, record) } catch (_: Exception) { false }
        if (scheduled) return true
        val rollback = prefs.edit()
        if (previous == null) rollback.remove(key) else rollback.putString(key, previous)
        rollback.apply()
        return false
    }

    fun schedule(context: Context, record: JSONObject, forceNextDay: Boolean = false): Boolean {
        val id = record.getString("id")
        val now = System.currentTimeMillis()
        val threshold = if (forceNextDay) now + 120_000L else now
        val whenToRing = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, record.getInt("hour")); set(Calendar.MINUTE, record.getInt("minute"))
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= threshold) add(Calendar.DATE, 1)
        }.timeInMillis
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val operation = pending(context, id)
        val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
        if (!exact) return false
        val show = PendingIntent.getActivity(
            context,
            id.hashCode(),
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(whenToRing, show), operation)
        return true
    }

    fun cancel(context: Context, id: String) {
        stopIfActive(context, id)
        unschedule(context, id)
        clearSound(context, id)
    }

    fun stopIfActive(context: Context, id: String) {
        val prefs = preferences(context)
        val activeAlarm = prefs.getString("activeAlarm", null)
        val previewAlarm = prefs.getString("previewAlarm", null)
        if (activeAlarm == id || previewAlarm == id) {
            val editor = prefs.edit().remove("activeAlarmError")
            if (activeAlarm == id) {
                editor.remove("activeAlarm").remove("activeAlarmIsTest")
            }
            if (previewAlarm == id) editor.remove("previewAlarm")
            editor.commit()
            context.stopService(Intent(context, AlarmRingingService::class.java))
        }
    }

    fun unschedule(context: Context, id: String) {
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending(context, id))
        preferences(context).edit().remove("alarm:$id").apply()
    }

    fun clearSound(context: Context, id: String) {
        finishSoundEdit(context, id, false)
        val prefs = preferences(context)
        val soundName = prefs.getString("sound:$id", null)
        deleteSoundFile(context, soundName)
        prefs.edit()
            .remove("sound:$id")
            .remove("soundDuration:$id")
            .remove("soundStart:$id")
            .remove("soundEnd:$id")
            .remove("soundTitle:$id")
            .remove("soundType:$id")
            .apply()
    }

    fun setSystemSound(
        context: Context,
        id: String,
        uriString: String,
        title: String,
        durationMs: Long,
    ) {
        finishSoundEdit(context, id, false)
        val prefs = preferences(context)
        val previous = prefs.getString("sound:$id", null)
        if (previous != uriString) deleteSoundFile(context, previous)
        val safeDuration = durationMs.coerceAtLeast(0L)
        prefs.edit()
            .putString("sound:$id", uriString)
            .putLong("soundDuration:$id", safeDuration)
            .putLong("soundStart:$id", 0L)
            .putLong("soundEnd:$id", safeDuration)
            .putString("soundTitle:$id", title)
            .putString("soundType:$id", "system")
            .remove("activeAlarmError")
            .apply()
    }

    fun listSystemSounds(context: Context): List<Map<String, Any>> {
        val results = LinkedHashMap<String, Map<String, Any>>()
        val types = listOf(
            android.media.RingtoneManager.TYPE_ALARM to "alarm",
            android.media.RingtoneManager.TYPE_RINGTONE to "ringtone",
            android.media.RingtoneManager.TYPE_NOTIFICATION to "notification",
        )
        for ((type, category) in types) {
            if (results.size >= 60) break
            var cursor: android.database.Cursor? = null
            try {
                val manager = android.media.RingtoneManager(context)
                manager.setType(type)
                cursor = manager.cursor ?: continue
                while (cursor.moveToNext() && results.size < 60) {
                    val uri = try {
                        manager.getRingtoneUri(cursor.position)
                    } catch (_: Exception) {
                        null
                    } ?: continue
                    val uriStr = uri.toString()
                    if (results.containsKey(uriStr)) continue
                    val title = try {
                        cursor.getString(android.media.RingtoneManager.TITLE_COLUMN_INDEX)
                            ?.takeIf { it.isNotBlank() }
                            ?: android.media.RingtoneManager.getRingtone(context, uri)?.getTitle(context)
                    } catch (_: Exception) {
                        null
                    }?.ifBlank { category } ?: category
                    results[uriStr] = mapOf(
                        "uri" to uriStr,
                        "title" to title,
                        "category" to category,
                    )
                }
            } catch (_: Exception) {
                // Some OEM ROMs throw SecurityException on certain ringtone cursors.
            } finally {
                try { cursor?.close() } catch (_: Exception) { }
            }
        }
        if (results.isEmpty()) {
            listOf(
                android.media.RingtoneManager.TYPE_ALARM to "alarm",
                android.media.RingtoneManager.TYPE_NOTIFICATION to "notification",
                android.media.RingtoneManager.TYPE_RINGTONE to "ringtone",
            ).forEach { (type, category) ->
                val uri = android.media.RingtoneManager.getDefaultUri(type) ?: return@forEach
                val uriStr = uri.toString()
                if (!results.containsKey(uriStr)) {
                    val title = try {
                        android.media.RingtoneManager.getRingtone(context, uri)?.getTitle(context)
                    } catch (_: Exception) {
                        null
                    }?.ifBlank { "صدای پیش‌فرض" } ?: "صدای پیش‌فرض"
                    results[uriStr] = mapOf(
                        "uri" to uriStr,
                        "title" to title,
                        "category" to category,
                    )
                }
            }
        }
        return results.values.toList()
    }

    private fun deleteSoundFile(context: Context, soundName: String?) {
        if (!soundName.isNullOrBlank()) {
            val uri = Uri.parse(soundName)
            val file = if (uri.scheme == "file") {
                uri.path?.let { java.io.File(it) }
            } else if (!soundName.contains('/') && !soundName.contains('\\')) {
                context.getFileStreamPath(soundName)
            } else null
            if (file != null && file.canonicalFile.parentFile == context.filesDir.canonicalFile) {
                file.delete()
            }
        }
    }

    fun finishSoundEdit(context: Context, id: String, commit: Boolean) {
        val prefs = preferences(context)
        if (!prefs.getBoolean("soundEdit:$id", false)) return
        val current = prefs.getString("sound:$id", null)
        val previous = prefs.getString("previousSound:$id", null)
        val editor = prefs.edit()
        if (commit) {
            if (previous != current) deleteSoundFile(context, previous)
        } else {
            if (current != previous) deleteSoundFile(context, current)
            if (previous == null) {
                editor.remove("sound:$id")
                    .remove("soundDuration:$id")
                    .remove("soundStart:$id")
                    .remove("soundEnd:$id")
                    .remove("soundTitle:$id")
                    .remove("soundType:$id")
            } else {
                editor.putString("sound:$id", previous)
                editor.putLong("soundDuration:$id", prefs.getLong("previousDuration:$id", 0L))
                editor.putLong("soundStart:$id", prefs.getLong("previousStart:$id", 0L))
                editor.putLong("soundEnd:$id", prefs.getLong("previousEnd:$id", 0L))
                val prevTitle = prefs.getString("previousTitle:$id", null)
                val prevType = prefs.getString("previousType:$id", null)
                if (prevTitle != null) editor.putString("soundTitle:$id", prevTitle) else editor.remove("soundTitle:$id")
                if (prevType != null) editor.putString("soundType:$id", prevType) else editor.remove("soundType:$id")
            }
        }
        editor.remove("soundEdit:$id")
            .remove("previousSound:$id")
            .remove("previousDuration:$id")
            .remove("previousStart:$id")
            .remove("previousEnd:$id")
            .remove("previousTitle:$id")
            .remove("previousType:$id")
            .apply()
    }

    fun restore(context: Context) {
        for ((key, value) in preferences(context).all) {
            if (key.startsWith("alarm:") && value is String) {
                try { schedule(context, JSONObject(value)) } catch (_: Exception) { }
            }
        }
    }
}
