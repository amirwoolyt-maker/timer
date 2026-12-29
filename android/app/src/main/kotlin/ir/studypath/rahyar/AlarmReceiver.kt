package ir.studypath.rahyar

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("alarmId") ?: return
        val record = AlarmScheduler.preferences(context).getString("alarm:$id", null) ?: return
        AlarmScheduler.preferences(context).edit()
            .putString("activeAlarm", id)
            .putBoolean("activeAlarmIsTest", false)
            .commit()
        val parsed = JSONObject(record)
        val service = Intent(context, AlarmRingingService::class.java).putExtra("alarmId", id)
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(service) else context.startService(service)
        if (!parsed.optBoolean("deleteAfterFiring", false)) {
            AlarmScheduler.schedule(context, parsed, forceNextDay = true)
        }
    }
}

class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action in listOf(
                Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            )) {
            AlarmScheduler.restore(context)
            TaskScheduler.restore(context)
            StudyTimerScheduler.restore(context)
        }
    }
}
