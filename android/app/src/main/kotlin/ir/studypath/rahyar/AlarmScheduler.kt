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

    fun save(context: Context, id: String, hour: Int, minute: Int, label: String): Boolean {
        require(id.isNotBlank() && hour in 0..23 && minute in 0..59)
        val prefs = preferences(context)
        val key = "alarm:$id"
        val previous = prefs.getString(key, null)
        val record = JSONObject().put("id", id).put("hour", hour).put("minute", minute).put("label", label)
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
            if (activeAlarm == id) editor.remove("activeAlarm")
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
            .apply()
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
                editor.remove("sound:$id").remove("soundDuration:$id").remove("soundStart:$id")
            } else {
                editor.putString("sound:$id", previous)
                editor.putLong("soundDuration:$id", prefs.getLong("previousDuration:$id", 30_000L))
                editor.putLong("soundStart:$id", prefs.getLong("previousStart:$id", 0L))
            }
        }
        editor.remove("soundEdit:$id").remove("previousSound:$id")
            .remove("previousDuration:$id").remove("previousStart:$id").apply()
    }

    fun restore(context: Context) {
        for ((key, value) in preferences(context).all) {
            if (key.startsWith("alarm:") && value is String) {
                try { schedule(context, JSONObject(value)) } catch (_: Exception) { }
            }
        }
    }
}
