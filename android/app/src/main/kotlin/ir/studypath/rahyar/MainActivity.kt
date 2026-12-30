package ir.studypath.rahyar

import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ContentValues
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.RectF
import android.graphics.pdf.PdfDocument
import androidx.core.content.FileProvider
import android.media.AudioAttributes
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.View
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val MAX_ALARM_SOUND_BYTES = 20L * 1024L * 1024L
    }

    private var soundResult: MethodChannel.Result? = null
    private var soundAlarmId: String? = null
    private var alarmPermissionResult: MethodChannel.Result? = null
    private var pendingTextSaveResult: MethodChannel.Result? = null
    private var pendingTextSaveContent: String? = null
    private var alarmNeedsFullScreen = true
    private var previewTonePlayer: MediaPlayer? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdgeFramework()
        captureBlockedPackage(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureBlockedPackage(intent)
    }

    private fun captureBlockedPackage(intent: Intent?) {
        val pkg = intent?.getStringExtra("blockedPackage")?.takeIf { it.isNotBlank() } ?: return
        FocusBlocker.recordBlockedPackage(this, pkg)
    }

    @Suppress("DEPRECATION")
    private fun enableEdgeToEdgeFramework() {
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
        } else if (Build.VERSION.SDK_INT >= 29) {
            window.decorView.systemUiVisibility =
                window.decorView.systemUiVisibility or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        }
        if (Build.VERSION.SDK_INT >= 29) {
            window.statusBarColor = Color.TRANSPARENT
            window.navigationBarColor = Color.TRANSPARENT
            window.navigationBarDividerColor = Color.TRANSPARENT
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        } else if (Build.VERSION.SDK_INT >= 24) {
            window.statusBarColor = Color.TRANSPARENT
            window.navigationBarColor = Color.parseColor("#0A0A0C")
        }
    }

    override fun onPause() {
        stopRingtonePreview()
        super.onPause()
    }

    override fun onDestroy() {
        stopRingtonePreview()
        if (!isChangingConfigurations) {
            restoreFocusModeIfNeeded()
        }
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun restoreFocusModeIfNeeded() {
        try {
            val prefs = AlarmScheduler.preferences(this)
            val timerRunning = prefs.contains(StudyTimerScheduler.CURRENT)
            if (!timerRunning) {
                FocusBlocker.setActive(this, false)
            }
            if (!prefs.contains("previousFilter") || timerRunning) return
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            if (manager.isNotificationPolicyAccessGranted) {
                manager.setInterruptionFilter(
                    prefs.getInt("previousFilter", NotificationManager.INTERRUPTION_FILTER_ALL),
                )
            }
            prefs.edit().remove("previousFilter").apply()
        } catch (_: Exception) {
            // Best-effort cleanup so focus mode does not leave DND stuck.
        }
    }

    private fun stopRingtonePreview() {
        try { previewTonePlayer?.stop() } catch (_: Exception) { }
        try { previewTonePlayer?.release() } catch (_: Exception) { }
        previewTonePlayer = null
    }

    private fun previewRingtoneUri(uriString: String): Boolean {
        stopRingtonePreview()
        return try {
            val player = MediaPlayer()
            previewTonePlayer = player
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            player.setDataSource(this, Uri.parse(uriString))
            player.setVolume(0.85f, 0.85f)
            player.setOnCompletionListener {
                if (previewTonePlayer === it) stopRingtonePreview()
            }
            player.setOnErrorListener { _, _, _ ->
                stopRingtonePreview()
                true
            }
            player.prepare()
            player.start()
            true
        } catch (_: Exception) {
            stopRingtonePreview()
            false
        }
    }

    private fun readUriDurationMs(uri: Uri): Long {
        val metadata = MediaMetadataRetriever()
        return try {
            metadata.setDataSource(this, uri)
            metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (_: Exception) {
            0L
        } finally {
            try { metadata.release() } catch (_: Exception) { }
        }
    }

    private fun readUriDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0)?.takeIf { it.isNotBlank() } else null
            }
        } catch (_: Exception) {
            null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        for ((key, _) in AlarmScheduler.preferences(this).all) {
            if (key.startsWith("soundEdit:")) AlarmScheduler.finishSoundEdit(this, key.removePrefix("soundEdit:"), false)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rahyar/platform")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "scheduleAlarm" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            result.success(
                                AlarmScheduler.save(
                                    this,
                                    id,
                                    call.argument<Int>("hour") ?: 0,
                                    call.argument<Int>("minute") ?: 0,
                                    call.argument<String>("label") ?: "راهیار",
                                    vibrate = call.argument<Boolean>("vibrate") ?: true,
                                    deleteAfterFiring = call.argument<Boolean>("deleteAfterFiring") ?: false,
                                ),
                            )
                        }
                        "cancelAlarm" -> {
                            val id = call.argument<String>("id") ?: ""
                            AlarmScheduler.cancel(this, id)
                            result.success(null)
                        }
                        "unscheduleAlarm" -> {
                            val id = call.argument<String>("id") ?: ""
                            AlarmScheduler.unschedule(this, id)
                            result.success(null)
                        }
                        "scheduleTask" -> result.success(
                            TaskScheduler.save(
                                this,
                                call.argument<String>("id") ?: error("Missing task ID"),
                                call.argument<String>("title") ?: "راهیار",
                                call.argument<String>("body") ?: "",
                                call.argument<Number>("at")?.toLong() ?: 0L,
                            ),
                        )
                        "cancelTask" -> {
                            TaskScheduler.cancel(this, call.argument<String>("id") ?: "")
                            result.success(null)
                        }
                        "scheduleStudyTimer" -> result.success(
                            StudyTimerScheduler.save(
                                this,
                                call.argument<String>("id") ?: error("Missing timer ID"),
                                call.argument<Number>("at")?.toLong() ?: 0L,
                                call.argument<String>("title") ?: "زمان مطالعه تمام شد",
                            ),
                        )
                        "cancelStudyTimer" -> {
                            StudyTimerScheduler.cancel(this, call.argument<String>("id") ?: "", call.argument<Boolean>("dismissRinging") != false)
                            result.success(null)
                        }
                        "completeStudyTimer" -> result.success(
                            StudyTimerScheduler.fire(this, call.argument<String>("id") ?: ""),
                        )
                        "pendingStudyTimerId" -> result.success(
                            AlarmScheduler.preferences(this).getString(StudyTimerScheduler.RINGING, null)
                                ?.let { org.json.JSONObject(it).optString("id") },
                        )
                        "pendingAlarmId" -> result.success(
                            AlarmScheduler.preferences(this).getString("activeAlarm", null),
                        )
                        "isPendingAlarmTest" -> result.success(
                            AlarmScheduler.preferences(this).getBoolean("activeAlarmIsTest", false),
                        )
                        "pendingAlarmError" -> result.success(
                            AlarmScheduler.preferences(this).getString("activeAlarmError", null),
                        )
                        "stopAlarm" -> {
                            val id = call.argument<String>("id")
                            val prefs = AlarmScheduler.preferences(this)
                            val activeAlarm = prefs.getString("activeAlarm", null)
                            val previewAlarm = prefs.getString("previewAlarm", null)
                            if (activeAlarm == id || previewAlarm == id) {
                                val editor = prefs.edit().remove("activeAlarmError")
                                if (activeAlarm == id) {
                                    editor.remove("activeAlarm").remove("activeAlarmIsTest")
                                }
                                if (previewAlarm == id) editor.remove("previewAlarm")
                                // Clear the sticky restart marker before stopping the service.
                                editor.commit()
                                stopService(Intent(this, AlarmRingingService::class.java))
                            }
                            result.success(null)
                        }
                        "stopAlarmPreview" -> {
                            val id = call.argument<String>("id")
                            val prefs = AlarmScheduler.preferences(this)
                            if (prefs.getString("previewAlarm", null) == id) {
                                stopService(Intent(this, AlarmRingingService::class.java))
                                prefs.edit().remove("previewAlarm").apply()
                            }
                            result.success(null)
                        }
                        "startAlarmPreview" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            stopRingtonePreview()
                            val prefs = AlarmScheduler.preferences(this)
                            if (prefs.getString("activeAlarm", null) != null) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            prefs.edit().putString("previewAlarm", id)
                                .remove("activeAlarmError").apply()
                            val intent = Intent(this, AlarmRingingService::class.java)
                                .putExtra("alarmId", id).putExtra("preview", true)
                            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent)
                            else startService(intent)
                            result.success(true)
                        }
                        "startAlarmChallenge" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            val isTest = call.argument<Boolean>("isTest") == true
                            stopRingtonePreview()
                            val prefs = AlarmScheduler.preferences(this)
                            val active = prefs.getString("activeAlarm", null)
                            if (active != null && active != id) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            // A challenge is a real, unlimited alarm, even when started
                            // with the test button. Mark test challenges so UI listeners
                            // never hijack navigation or delete one-shot alarms.
                            prefs.edit()
                                .putString("activeAlarm", id)
                                .putBoolean("activeAlarmIsTest", isTest)
                                .remove("previewAlarm")
                                .remove("activeAlarmError")
                                .commit()
                            val intent = Intent(this, AlarmRingingService::class.java)
                                .putExtra("alarmId", id).putExtra("preview", false)
                            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent)
                            else startService(intent)
                            result.success(true)
                        }
                        "requestAlarmPermissions" -> requestAlarmPermissions(
                            result,
                            fullScreen = call.argument<Boolean>("fullScreen") != false,
                        )
                        "requestTimerPermissions" -> requestAlarmPermissions(result, fullScreen = false)
                        "setFocusMode" -> {
                            val enabled = call.argument<Boolean>("enabled") == true
                            val deadlineMs = call.argument<Number>("deadlineMs")?.toLong() ?: 0L
                            FocusBlocker.setActive(this, enabled, deadlineMs)
                            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                            var dndOk = false
                            if (manager.isNotificationPolicyAccessGranted) {
                                val prefs = AlarmScheduler.preferences(this)
                                if (enabled) {
                                    if (!prefs.contains("previousFilter")) {
                                        prefs.edit().putInt("previousFilter", manager.currentInterruptionFilter).apply()
                                    }
                                    manager.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                                } else if (prefs.contains("previousFilter")) {
                                    manager.setInterruptionFilter(
                                        prefs.getInt("previousFilter", NotificationManager.INTERRUPTION_FILTER_ALL),
                                    )
                                    prefs.edit().remove("previousFilter").apply()
                                }
                                dndOk = true
                            }
                            result.success(dndOk || FocusBlocker.isAccessibilityEnabled(this))
                        }
                        "focusProtectionStatus" -> result.success(FocusBlocker.status(this))
                        "openAccessibilitySettings" -> {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                            result.success(null)
                        }
                        "openUsageAccessSettings" -> {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                            result.success(null)
                        }
                        "launchEssentialApp" -> {
                            val kind = call.argument<String>("kind") ?: ""
                            result.success(FocusBlocker.launchEssentialApp(this, kind))
                        }
                        "consumeBlockedFocusApp" -> result.success(FocusBlocker.consumeLastBlockedPackage(this))
                        "requestFocusPermission" -> {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                            result.success(null)
                        }
                        "listSystemAlarmSounds" -> {
                            ioExecutor.execute {
                                val sounds = AlarmScheduler.listSystemSounds(this)
                                runOnUiThread {
                                    if (!isFinishing && !isDestroyed) result.success(sounds)
                                }
                            }
                        }
                        "setSystemAlarmSound" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            val uriString = call.argument<String>("uri") ?: error("Missing sound URI")
                            val title = call.argument<String>("title") ?: "صدای سیستم"
                            stopRingtonePreview()
                            ioExecutor.execute {
                                val duration = readUriDurationMs(Uri.parse(uriString))
                                AlarmScheduler.setSystemSound(this, id, uriString, title, duration)
                                runOnUiThread {
                                    if (!isFinishing && !isDestroyed) result.success(duration.toInt())
                                }
                            }
                        }
                        "previewRingtoneUri" -> {
                            val uriString = call.argument<String>("uri") ?: ""
                            result.success(uriString.isNotBlank() && previewRingtoneUri(uriString))
                        }
                        "stopRingtonePreview" -> {
                            stopRingtonePreview()
                            result.success(null)
                        }
                        "pickAlarmSound" -> pickAlarmSound(call.argument<String>("id"), call.argument<Boolean>("record") == true, result)
                        "alarmSoundDuration" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            result.success(AlarmScheduler.preferences(this).getLong("soundDuration:$id", 0L).toInt())
                        }
                        "setAlarmSoundStart" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            val prefs = AlarmScheduler.preferences(this)
                            val duration = prefs.getLong("soundDuration:$id", 0L)
                            val requested = call.argument<Number>("milliseconds")?.toLong() ?: 0L
                            val maximum = (duration - 250L).coerceAtLeast(0L)
                            prefs.edit().putLong("soundStart:$id", requested.coerceIn(0L, maximum)).apply()
                            result.success(duration > 0)
                        }
                        "setAlarmSoundRange" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            val prefs = AlarmScheduler.preferences(this)
                            val duration = prefs.getLong("soundDuration:$id", 0L)
                            if (duration <= 0L) {
                                result.success(false)
                            } else {
                                val reqStart = call.argument<Number>("startMs")?.toLong() ?: 0L
                                val reqEnd = call.argument<Number>("endMs")?.toLong() ?: duration
                                val safeStart = reqStart.coerceIn(0L, (duration - 250L).coerceAtLeast(0L))
                                val safeEnd = reqEnd.coerceIn((safeStart + 250L).coerceAtMost(duration), duration)
                                prefs.edit()
                                    .putLong("soundStart:$id", safeStart)
                                    .putLong("soundEnd:$id", safeEnd)
                                    .apply()
                                result.success(true)
                            }
                        }
                        "finishAlarmSoundEdit" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            AlarmScheduler.finishSoundEdit(this, id, call.argument<Boolean>("commit") == true)
                            result.success(true)
                        }
                        "resetAlarmSound" -> {
                            val id = call.argument<String>("id") ?: error("Missing alarm ID")
                            AlarmScheduler.clearSound(this, id)
                            result.success(null)
                        }
                        "shareReportImage" -> {
                            val bytes = call.argument<ByteArray>("pngBytes") ?: error("Missing PNG bytes")
                            val fileName = (call.argument<String>("fileName") ?: "rahyar-report.png")
                                .replace(Regex("[^A-Za-z0-9._-]"), "_")
                            val title = call.argument<String>("title") ?: "گزارش‌کار راهیار"
                            ioExecutor.execute {
                                try {
                                    val dir = File(cacheDir, "reports").apply { mkdirs() }
                                    val outFile = File(dir, if (fileName.endsWith(".png")) fileName else "$fileName.png")
                                    outFile.writeBytes(bytes)
                                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", outFile)
                                    runOnUiThread {
                                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                            type = "image/png"
                                            putExtra(Intent.EXTRA_STREAM, uri)
                                            putExtra(Intent.EXTRA_TEXT, title)
                                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        }
                                        startActivity(Intent.createChooser(shareIntent, title))
                                        if (!isFinishing && !isDestroyed) result.success(true)
                                    }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        if (!isFinishing && !isDestroyed) {
                                            result.error("REPORT_SHARE", error.message ?: "Failed to share image", null)
                                        }
                                    }
                                }
                            }
                        }
                        "exportReportPdf" -> {
                            val bytes = call.argument<ByteArray>("pngBytes") ?: error("Missing PNG bytes")
                            val fileName = (call.argument<String>("fileName") ?: "rahyar-report.pdf")
                                .replace(Regex("[^A-Za-z0-9._-]"), "_")
                            val title = call.argument<String>("title") ?: "گزارش‌کار راهیار (PDF)"
                            ioExecutor.execute {
                                var bitmap: android.graphics.Bitmap? = null
                                val pdf = PdfDocument()
                                try {
                                    bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                                        ?: error("Could not decode report image")
                                    val pageW = 595 // A4 width in PostScript points (72 dpi)
                                    val margin = 24f
                                    val drawW = pageW - margin * 2
                                    val drawH = drawW * (bitmap.height.toFloat() / bitmap.width.toFloat().coerceAtLeast(1f))
                                    val pageH = (drawH + margin * 2).toInt().coerceAtLeast(420)
                                    val pageInfo = PdfDocument.PageInfo.Builder(pageW, pageH, 1).create()
                                    val page = pdf.startPage(pageInfo)
                                    page.canvas.drawColor(Color.WHITE)
                                    page.canvas.drawBitmap(bitmap, null, RectF(margin, margin, margin + drawW, margin + drawH), null)
                                    pdf.finishPage(page)

                                    val dir = File(cacheDir, "reports").apply { mkdirs() }
                                    val outFile = File(dir, if (fileName.endsWith(".pdf")) fileName else "$fileName.pdf")
                                    outFile.outputStream().use { pdf.writeTo(it) }
                                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", outFile)
                                    runOnUiThread {
                                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                            type = "application/pdf"
                                            putExtra(Intent.EXTRA_STREAM, uri)
                                            putExtra(Intent.EXTRA_TEXT, title)
                                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        }
                                        startActivity(Intent.createChooser(shareIntent, title))
                                        if (!isFinishing && !isDestroyed) result.success(outFile.absolutePath)
                                    }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        if (!isFinishing && !isDestroyed) {
                                            result.error("REPORT_PDF", error.message ?: "Failed to export PDF", null)
                                        }
                                    }
                                } finally {
                                    try { pdf.close() } catch (_: Exception) { }
                                    try { bitmap?.recycle() } catch (_: Exception) { }
                                }
                            }
                        }
                        "saveTextFile" -> {
                            val content = call.argument<String>("content") ?: error("Missing text content")
                            val rawName = (call.argument<String>("fileName") ?: "rahyar-schedule-prompt.txt")
                                .replace(Regex("[^A-Za-z0-9._-]"), "_")
                            val fileName = if (rawName.endsWith(".txt")) rawName else "$rawName.txt"
                            if (Build.VERSION.SDK_INT >= 29) {
                                ioExecutor.execute {
                                    try {
                                        val values = ContentValues().apply {
                                            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                                            put(MediaStore.Downloads.MIME_TYPE, "text/plain")
                                            put(MediaStore.Downloads.IS_PENDING, 1)
                                        }
                                        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                                            ?: error("Could not create file in Downloads")
                                        try {
                                            contentResolver.openOutputStream(uri).use { out ->
                                                requireNotNull(out) { "Could not open output stream" }
                                                out.write(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()))
                                                out.write(content.toByteArray(Charsets.UTF_8))
                                            }
                                            val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                                            contentResolver.update(uri, done, null, null)
                                        } catch (writeErr: Exception) {
                                            try { contentResolver.delete(uri, null, null) } catch (_: Exception) { }
                                            throw writeErr
                                        }
                                        runOnUiThread {
                                            if (!isFinishing && !isDestroyed) {
                                                result.success(mapOf("mode" to "downloads", "fileName" to fileName))
                                            }
                                        }
                                    } catch (error: Exception) {
                                        runOnUiThread {
                                            if (!isFinishing && !isDestroyed) {
                                                launchCreateTextDocument(content, fileName, result)
                                            }
                                        }
                                    }
                                }
                            } else {
                                launchCreateTextDocument(content, fileName, result)
                            }
                        }
                        "shareTextFile" -> {
                            val content = call.argument<String>("content") ?: error("Missing text content")
                            val rawName = (call.argument<String>("fileName") ?: "rahyar-schedule-prompt.txt")
                                .replace(Regex("[^A-Za-z0-9._-]"), "_")
                            val fileName = if (rawName.endsWith(".txt")) rawName else "$rawName.txt"
                            val title = call.argument<String>("title") ?: "پرامپت برنامه‌ریزی راهیار"
                            ioExecutor.execute {
                                try {
                                    val dir = File(cacheDir, "reports").apply { mkdirs() }
                                    val outFile = File(dir, fileName)
                                    outFile.outputStream().use { out ->
                                        out.write(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()))
                                        out.write(content.toByteArray(Charsets.UTF_8))
                                    }
                                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", outFile)
                                    runOnUiThread {
                                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                            type = "text/plain"
                                            putExtra(Intent.EXTRA_STREAM, uri)
                                            putExtra(Intent.EXTRA_TEXT, title)
                                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        }
                                        startActivity(Intent.createChooser(shareIntent, title))
                                        if (!isFinishing && !isDestroyed) result.success(true)
                                    }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        if (!isFinishing && !isDestroyed) {
                                            result.error("TEXT_SHARE", error.message ?: "Failed to share text file", null)
                                        }
                                    }
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("NATIVE_SERVICE", error.message, null)
                }
            }
    }

    private fun requestAlarmPermissions(result: MethodChannel.Result, fullScreen: Boolean = true) {
        if (alarmPermissionResult != null) {
            result.error("PERMISSION_FLOW_BUSY", "Alarm permission request already in progress", null)
            return
        }
        alarmPermissionResult = result
        alarmNeedsFullScreen = fullScreen
        continueAlarmPermissionFlow()
    }

    private fun continueAlarmPermissionFlow() {
        val result = alarmPermissionResult ?: return
        try {
            if (Build.VERSION.SDK_INT >= 33 &&
                checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
            ) {
                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 410)
                return
            }
            val alarmManager = getSystemService(ALARM_SERVICE) as AlarmManager
            if (Build.VERSION.SDK_INT >= 31 && !alarmManager.canScheduleExactAlarms()) {
                startActivityForResult(
                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")),
                    412,
                )
                return
            }
            if (alarmNeedsFullScreen && Build.VERSION.SDK_INT >= 34) {
                val notifications = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                if (!notifications.canUseFullScreenIntent()) {
                    startActivityForResult(
                        Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")),
                        413,
                    )
                    return
                }
            }
            alarmPermissionResult = null
            result.success(true)
        } catch (error: Exception) {
            alarmPermissionResult = null
            result.error("ALARM_PERMISSION", error.message, null)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 410) return
        if (grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED) {
            continueAlarmPermissionFlow()
        } else {
            alarmPermissionResult?.success(false)
            alarmPermissionResult = null
        }
    }

    private fun pickAlarmSound(id: String?, record: Boolean, result: MethodChannel.Result) {
        if (id.isNullOrBlank()) error("Missing alarm ID")
        if (soundResult != null) {
            result.error("PICKER_BUSY", "A sound picker is already open", null)
            return
        }
        val picker = if (record) {
            Intent(MediaStore.Audio.Media.RECORD_SOUND_ACTION)
                .putExtra(MediaStore.EXTRA_DURATION_LIMIT, 180)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).setType("audio/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
        }
        if (picker.resolveActivity(packageManager) == null) {
            result.error("PICKER_UNAVAILABLE", "No audio recorder or file picker is installed", null)
            return
        }
        soundResult = result
        soundAlarmId = id
        startActivityForResult(picker, 411)
    }

    private fun launchCreateTextDocument(content: String, fileName: String, result: MethodChannel.Result) {
        if (pendingTextSaveResult != null) {
            result.error("SAVE_BUSY", "A file save dialog is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "text/plain"
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        if (intent.resolveActivity(packageManager) == null) {
            result.error("SAVE_UNAVAILABLE", "No file manager is available to save text files", null)
            return
        }
        pendingTextSaveResult = result
        pendingTextSaveContent = content
        startActivityForResult(intent, 414)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 414) {
            val uri = data?.data
            val pending = pendingTextSaveResult
            val text = pendingTextSaveContent
            pendingTextSaveResult = null
            pendingTextSaveContent = null
            if (pending == null) return
            if (resultCode == Activity.RESULT_OK && uri != null && text != null) {
                ioExecutor.execute {
                    try {
                        contentResolver.openOutputStream(uri).use { out ->
                            requireNotNull(out) { "Could not open destination file" }
                            out.write(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()))
                            out.write(text.toByteArray(Charsets.UTF_8))
                        }
                        runOnUiThread {
                            if (!isFinishing && !isDestroyed) {
                                pending.success(mapOf("mode" to "picker", "uri" to uri.toString()))
                            }
                        }
                    } catch (error: Exception) {
                        runOnUiThread {
                            if (!isFinishing && !isDestroyed) {
                                pending.error("TEXT_SAVE", error.message ?: "Could not save text file", null)
                            }
                        }
                    }
                }
            } else {
                pending.success(mapOf("mode" to "cancelled"))
            }
            return
        }
        if (requestCode == 412 || requestCode == 413) {
            val granted = if (requestCode == 412) {
                Build.VERSION.SDK_INT < 31 ||
                    (getSystemService(ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
            } else {
                Build.VERSION.SDK_INT < 34 ||
                    (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).canUseFullScreenIntent()
            }
            if (!granted) {
                alarmPermissionResult?.success(false)
                alarmPermissionResult = null
                return
            }
            continueAlarmPermissionFlow()
            return
        }
        if (requestCode != 411) return
        val uri = data?.data
        val pendingResult = soundResult
        val pendingId = soundAlarmId
        soundResult = null
        soundAlarmId = null
        // After process death, the in-memory MethodChannel.Result is lost; return safely.
        if (pendingResult == null) return
        if (resultCode == Activity.RESULT_OK && uri != null && !pendingId.isNullOrBlank()) {
            try { contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            catch (_: Exception) { /* Some recorder apps return a temporary content URI. */ }
            ioExecutor.execute {
                var importedFile: File? = null
                try {
                    contentResolver.openAssetFileDescriptor(uri, "r")?.use { afd ->
                        if (afd.length > MAX_ALARM_SOUND_BYTES) {
                            error("Selected audio file exceeds 20 MB limit")
                        }
                    }
                    AlarmScheduler.finishSoundEdit(this, pendingId, false)
                    val target = File.createTempFile("alarm-sound-", ".audio", filesDir)
                    importedFile = target
                    contentResolver.openInputStream(uri).use { input ->
                        requireNotNull(input) { "Selected recording could not be opened" }
                        target.outputStream().use { output ->
                            val buffer = ByteArray(16 * 1024)
                            var total = 0L
                            while (true) {
                                val read = input.read(buffer)
                                if (read == -1) break
                                total += read
                                if (total > MAX_ALARM_SOUND_BYTES) {
                                    error("Selected audio file exceeds 20 MB limit")
                                }
                                output.write(buffer, 0, read)
                            }
                        }
                    }
                    val displayName = readUriDisplayName(uri) ?: target.name
                    val metadata = MediaMetadataRetriever()
                    val duration = try {
                        metadata.setDataSource(this, Uri.fromFile(target))
                        metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                    } finally {
                        metadata.release()
                    }
                    if (duration <= 0L) error("Selected audio has no readable duration")
                    val prefs = AlarmScheduler.preferences(this)
                    prefs.edit()
                        .putBoolean("soundEdit:$pendingId", true)
                        .putString("previousSound:$pendingId", prefs.getString("sound:$pendingId", null))
                        .putLong("previousDuration:$pendingId", prefs.getLong("soundDuration:$pendingId", 0L))
                        .putLong("previousStart:$pendingId", prefs.getLong("soundStart:$pendingId", 0L))
                        .putLong("previousEnd:$pendingId", prefs.getLong("soundEnd:$pendingId", 0L))
                        .putString("previousTitle:$pendingId", prefs.getString("soundTitle:$pendingId", null))
                        .putString("previousType:$pendingId", prefs.getString("soundType:$pendingId", null))
                        .putString("sound:$pendingId", Uri.fromFile(target).toString())
                        .putLong("soundDuration:$pendingId", duration)
                        .putLong("soundStart:$pendingId", 0L)
                        .putLong("soundEnd:$pendingId", duration)
                        .putString("soundTitle:$pendingId", displayName)
                        .putString("soundType:$pendingId", "custom")
                        .remove("activeAlarmError")
                        .commit()
                    runOnUiThread {
                        if (!isFinishing && !isDestroyed) pendingResult.success(displayName)
                    }
                } catch (error: Exception) {
                    importedFile?.delete()
                    runOnUiThread {
                        if (!isFinishing && !isDestroyed) {
                            pendingResult.error("SOUND_IMPORT", error.message ?: "Could not save selected audio", null)
                        }
                    }
                }
            }
        } else {
            pendingResult.success(null)
        }
    }
}
